-- sensing.lua
-- What the libraries that sensing.c opens share: calling the app, checking
-- arguments, listeners (watching readings, and triggers) and live graphs.
--
-- This file is compiled into the runtime (sensing_script.h, made by
-- Scripts/embed-lua.py) and runs once for each of the libraries, with:
--   service    the library's name, which is also the app's service
--   request    calls the app; returns true and its answer's value, or false
--              and an error
--   decode     decodes JSON
--   graphics   the 'graphics' library, or nil when it is not open
-- It returns a table of functions for the library's own file. Only the base
-- library may be relied on: scripts can run without the others.

local service, request, decode, graphics = ...

local type, pairs, ipairs, error, pcall, tostring, setmetatable =
      type, pairs, ipairs, error, pcall, tostring, setmetatable

local core = {request = request}

-- The functions to call, by listener id, and the ids by listener.
local callbacks = {}
local ids = setmetatable({}, {__mode = "k"})
local next_id = 0


-- {======================================================
-- Helpers
-- =======================================================

-- Calls the app, raising its errors at the line of the script that called
-- the library ('level' counts from the caller of this function). 'payload'
-- is for bytes, such as those of a picture.
function core.app(level, call, fields, payload)
  local ok, value = request(call, fields, payload)
  if not ok then error(value, level + 1) end
  return value
end

function core.check(level, value, expected, index, name, optional)
  if optional and value == nil then return end
  if type(value) ~= expected then
    error("bad argument #" .. index .. " to '" .. name .. "' (" .. expected ..
          " expected, got " .. (value == nil and "no value" or type(value)) .. ")", level + 1)
  end
end

-- Checks a table of options against 'allowed' (a type for each name).
function core.check_options(level, options, allowed, name)
  for key, value in pairs(options) do
    local expected = allowed[key]
    if expected == nil then
      error(service .. "." .. name .. " has no option '" .. tostring(key) .. "'", level + 1)
    end
    if type(value) ~= expected then
      error("option '" .. tostring(key) .. "' must be a " .. expected .. ", not " .. type(value), level + 1)
    end
  end
end

-- Checks that a number is in a range.
function core.check_range(level, value, low, high, what)
  if value ~= nil and not (value >= low and value <= high) then
    error(what .. " must be from " .. low .. " to " .. high .. ", not " .. value, level + 1)
  end
end

-- Checks that a name is one of a list.
function core.check_name(level, name, list, what)
  local text = ""
  for i, known in ipairs(list) do
    if name == known then return end
    text = text .. (i > 1 and ", " or "") .. known
  end
  error("there is no " .. what .. " '" .. name .. "' (use " .. text .. ")", level + 1)
end

local sides = {"x", "y", "width", "height"}

-- Checks a part of the camera's picture; returns it with all its sides.
function core.check_area(level, area, name)
  if area == nil then return nil end
  core.check_options(level + 1, area, {x = "number", y = "number", width = "number", height = "number"}, name)
  local whole = {}
  for i = 1, 4 do
    local side = sides[i]
    whole[side] = area[side] or i > 2 and 1 - whole[sides[i - 2]] or 0
    core.check_range(level + 1, whole[side], 0, 1, "'" .. side .. "' of the area")
  end
  if whole.width == 0 or whole.height == 0 then error("the area is empty", level + 1) end
  return whole
end

-- }======================================================


-- {======================================================
-- Listeners
-- =======================================================

local methods = {}
local meta = {__index = methods, __name = service .. ".listener"}

-- listener:stop(): stopping twice is fine.
function methods:stop()
  local id = ids[self]
  if id == nil then
    error("bad self to 'stop' (a listener expected; call it with a colon, as in listener:stop())", 2)
  end
  if callbacks[id] then
    callbacks[id] = nil
    core.app(2, "stop", {id = id})
  end
end

-- Asks the app to send events to 'fn' until the listener is stopped. Returns
-- the listener and the app's answer.
function core.listen(level, call, fields, fn)
  next_id = next_id + 1
  local id = next_id
  fields.id = id
  local answer = core.app(level + 1, call, fields)
  callbacks[id] = fn
  local listener = setmetatable({}, meta)
  ids[listener] = id
  return listener, answer
end

-- Called by the runtime with each event's JSON text.
function core.dispatch(text)
  local event = decode(text)
  local fn = callbacks[event.id]  -- nil when stopped in the meantime
  if fn then return fn(event.value) end
end

-- Called by the runtime at the end of every execution.
function core.idle() end

-- }======================================================


-- {======================================================
-- Live graphs
-- =======================================================

local surface, ink, faint_ink, grid = "#FFFFFF", "#191919", "#666666", "#E7E7E7"
local colours = {"#257DE0", "#F47230", "#00B894"}

-- Graph steps are 1, 2 or 5 times a power of ten.
local function nice_step(range, count)
  local rough = range / count
  local power = 1
  while power * 10 <= rough do power = power * 10 end
  while power > rough do power = power / 10 end
  for _, multiple in ipairs{1, 2, 5} do
    if power * multiple >= rough then return power * multiple end
  end
  return power * 10
end

local function rounded(value, step)
  local places = step >= 1 and 1 or step >= 0.1 and 10 or 100
  local scaled = (value * places + 0.5) // 1
  local result = scaled / places
  if result == result // 1 then return tostring(result // 1 | 0) end
  return tostring(result)
end

-- Fills the screen with a graph of the last seconds.
--   series      names of the fields of a reading to draw
--   smallest    the least range of values the graph shows
--   low, high   a fixed range instead, with lines every 'step' if given
--   around      the range is around the readings, far from zero
--   digits      of the current values, after the point (by default 1)
--   subscribe   starts the readings, given the function to call with each
function core.graph(level, options)
  if graphics == nil then
    error(service .. ".graph needs the 'graphics' library", level + 1)
  end
  local series, seconds = options.series, options.seconds
  local readings, first, last = {}, 1, 0
  local low, high = options.low, options.high

  local function draw()
    local w, h = graphics.width(), graphics.height()
    graphics.clear(surface)
    local left, right, top, bottom = 52, w - 16, 84, h - 36

    -- The key, with the current values.
    local newest = readings[last]
    local column = (w - 32) / #series
    graphics.set_text_align("left", "top")
    for i, name in ipairs(series) do
      local x = 16 + (i - 1) * column
      if #series > 1 then
        graphics.line(x, 23, x + 14, 23, colours[i], 3)
      end
      graphics.set_font(14)
      graphics.text(name, x + (#series > 1 and 20 or 0), 14, faint_ink)
      graphics.set_font(26, "system", "bold")
      graphics.text(newest and rounded(newest[name], options.digits == 2 and 0.01 or 0.1) or "-", x, 34, ink)
    end

    -- The range: fixed, or what the readings need.
    local bottom_value, top_value = low, high
    if bottom_value == nil then
      local middle = options.around and newest and newest[series[1]] or 0
      bottom_value, top_value = middle, middle
      for i = first, last do
        for _, name in ipairs(series) do
          local value = readings[i][name]
          if value < bottom_value then bottom_value = value end
          if value > top_value then top_value = value end
        end
      end
      local spare = options.smallest - (top_value - bottom_value)
      if spare > 0 then
        -- Both sides of zero, unless the values are never negative.
        if bottom_value < 0 or not options.positive then
          bottom_value, top_value = bottom_value - spare / 2, top_value + spare / 2
        else
          top_value = top_value + spare
        end
      end
    end
    local step = options.step or nice_step(top_value - bottom_value, 6)
    if low == nil then
      bottom_value = bottom_value // step * step
      top_value = -(-top_value // step) * step
    end
    local function y_of(value)
      return bottom - (value - bottom_value) / (top_value - bottom_value) * (bottom - top)
    end

    graphics.set_font(12)
    graphics.set_text_align("right", "middle")
    for i = 0, ((top_value - bottom_value) / step + 0.001) // 1 do
      local value = bottom_value + i * step
      local y = y_of(value)
      graphics.line(left, y, right, y, grid, 1)
      graphics.text(rounded(value, step), left - 8, y, faint_ink)
    end
    graphics.set_text_align("left", "top")
    graphics.text(options.unit, left, bottom + 10, faint_ink)
    graphics.set_text_align("right", "top")
    graphics.text("last " .. rounded(seconds, 1) .. " seconds", right, bottom + 10, faint_ink)

    if newest == nil then
      graphics.set_text_align("center", "middle")
      graphics.set_font(15)
      graphics.text("Waiting for readings", (left + right) / 2, (top + bottom) / 2, faint_ink)
      return
    end
    graphics.set_line_join("round")
    for i, name in ipairs(series) do
      local points = {}
      for j = first, last do
        local reading = readings[j]
        points[#points + 1] = {right - (newest.time - reading.time) / seconds * (right - left),
                               y_of(reading[name])}
      end
      if #points > 1 then graphics.polyline(points, colours[i], 2) end
    end
  end

  local listener = options.subscribe(function(reading)
    last = last + 1
    readings[last] = reading
    while first < last and readings[first].time < reading.time - seconds do
      readings[first] = nil
      first = first + 1
    end
  end)
  local ok, message = pcall(graphics.show, {
    title = options.title, background = surface, frame_rate = 30, on_draw = draw,
  })
  if not ok then
    listener:stop()
    error(message, level + 1)
  end
end

-- }======================================================

return core
