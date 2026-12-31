-- sensing.lua
-- What the libraries that sensing.c opens share: calling the app, checking
-- arguments, listeners (watching readings, and triggers) and live graphs.
--
-- This file is compiled into the runtime (sensing_script.h, made by
-- Scripts/embed-lua.py) and runs once for each of the libraries, with:
--   service    the library's name, which is also the app's service
--   request    calls the app; returns true and its answer's value, or false,
--              a reason and its code (nil when the script is to blame)
--   decode     decodes JSON
--   graphics   the 'graphics' library, or nil when it is not open
--   name_arguments(methods, kind)   has the methods of a kind of object take
--              their arguments by name
--   fail(reason, code)   what a function returns when it cannot do its work
--              and the script is not to blame: nil, the reason and the code
--   clock(elapsed)   the time since 1970 and the seconds since the script
--              began, of now or of the moment with that many elapsed
-- It returns a table of functions for the library's own file. Only the base
-- library may be relied on: scripts can run without the others.

local service, request, decode, graphics, name_arguments, fail, clock = ...

local type, pairs, ipairs, error, pcall, tostring, setmetatable =
      type, pairs, ipairs, error, pcall, tostring, setmetatable

local core = {request = request, name_arguments = name_arguments, fail = fail, clock = clock}

-- The functions to call, by listener id, and the ids by listener.
local callbacks = {}
local ids = setmetatable({}, {__mode = "k"})
local next_id = 0


-- {======================================================
-- Helpers
-- =======================================================

-- Calls the app: returns its answer's value, or nil, a reason and a code when
-- it could not do it. What the script does wrong is an error at the line of
-- the script that called the library: 'level' counts from the caller of this
-- function. A tail call has no level of its own, so a library's function that
-- ends with 'return core.app(1, ...)' passes on just what there is, and says
-- 1. 'payload' is for bytes, such as those of a picture.
function core.app(level, call, fields, payload)
  local ok, value, code = request(call, fields, payload)
  if ok then return value end
  if code == nil then error(value, level + 1) end
  return fail(value, code)
end

-- The same for what has no other result than having been done: true.
function core.act(level, call, fields, payload)
  local _, reason, code = core.app(level + 1, call, fields, payload)
  if code then return nil, reason, code end
  return true
end

-- The same for questions: true or false.
function core.test(level, call, fields)
  local value, reason, code = core.app(level + 1, call, fields)
  if code then return nil, reason, code end
  return value == true
end

-- Gives a reading or an event from the app its two times: 'timestamp', since
-- 1970, and 'elapsed', since the script began. The app says just the latter,
-- as 'time'. Returns it.
function core.timed(event)
  if type(event) == "table" and event.time then
    event.timestamp, event.elapsed = clock(event.time)
    event.time = nil
  end
  return event
end

-- core.app for functions that return one of those.
function core.reading(level, call, fields)
  local value, reason, code = core.app(level + 1, call, fields)
  if code then return nil, reason, code end
  return core.timed(value)
end

-- The file to make: the path given, or for nil a new name after the time, as
-- the app gives for this 'kind'. Returns the path, and in full; or nil, a
-- reason and a code.
function core.output(level, resolve, path, kind)
  if path == nil then
    local folder, reason, code = resolve(".", false)
    if not folder then return nil, reason, code end
    path, reason, code = core.app(level + 1, "new_name", {folder = folder, kind = kind})
    if not path then return nil, reason, code end
  end
  local full, reason, code = resolve(path, true)
  if not full then return nil, reason, code end
  return path, full
end

-- Checks that of a function's many arguments only those were given that go
-- with the trigger called 'name': 'allowed' has their names.
function core.check_only(level, options, allowed, name)
  for key in pairs(options) do
    if not allowed[key] then
      error("'" .. key .. "' does not go with \"" .. name .. "\"", level + 1)
    end
  end
end

-- Checks that a number is in a range.
function core.check_range(level, value, low, high, what)
  if value ~= nil and not (value >= low and value <= high) then
    error("'" .. what .. "' must be from " .. low .. " to " .. high .. ", not " .. value, level + 1)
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
function core.check_area(level, area)
  if area == nil then return nil end
  for key, value in pairs(area) do
    if key ~= "x" and key ~= "y" and key ~= "width" and key ~= "height" or type(value) ~= "number" then
      error("'area' must be a table with x, y, width or height, such as {y = 0.5}", level + 1)
    end
  end
  local whole = {}
  for i = 1, 4 do
    local side = sides[i]
    whole[side] = area[side] or i > 2 and 1 - whole[sides[i - 2]] or 0
    core.check_range(level + 1, whole[side], 0, 1, side .. "' of 'area")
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
-- the listener, or nil, a reason and a code.
function core.listen(level, call, fields, fn)
  next_id = next_id + 1
  local id = next_id
  fields.id = id
  local _, reason, code = core.app(level + 1, call, fields)
  if code then return nil, reason, code end
  callbacks[id] = fn
  local listener = setmetatable({}, meta)
  ids[listener] = id
  return listener
end

-- Called by the runtime with each event's JSON text.
function core.dispatch(text)
  local event = decode(text)
  local fn = callbacks[event.id]  -- nil when stopped in the meantime
  if fn then return fn(core.timed(event.value)) end
end

-- Called by the runtime at the end of every execution.
function core.idle() end

-- }======================================================


-- {======================================================
-- Live graphs
-- =======================================================

local surface, ink, faint_ink, grid = "#FFFFFF", "#191919", "#666666", "#E7E7E7"
local colors = {"#257DE0", "#F47230", "#00B894"}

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
-- Returns true, or nil, a reason and a code.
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
    graphics.set_text_align({horizontal = "left", vertical = "top"})
    for i, name in ipairs(series) do
      local x = 16 + (i - 1) * column
      if #series > 1 then
        graphics.line({from = {x, 23}, to = {x + 14, 23}, color = colors[i], line_width = 3})
      end
      graphics.set_font({size = 14})
      graphics.text({name, at = {x + (#series > 1 and 20 or 0), 14}, color = faint_ink})
      graphics.set_font({"system", size = 26, style = "bold"})
      local value = newest and rounded(newest[name], options.digits == 2 and 0.01 or 0.1) or "-"
      graphics.text({value, at = {x, 34}, color = ink})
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

    graphics.set_font({size = 12})
    graphics.set_text_align({horizontal = "right", vertical = "middle"})
    for i = 0, ((top_value - bottom_value) / step + 0.001) // 1 do
      local value = bottom_value + i * step
      local y = y_of(value)
      graphics.line({from = {left, y}, to = {right, y}, color = grid, line_width = 1})
      graphics.text({rounded(value, step), at = {left - 8, y}, color = faint_ink})
    end
    graphics.set_text_align({horizontal = "left", vertical = "top"})
    graphics.text({options.unit, at = {left, bottom + 10}, color = faint_ink})
    graphics.set_text_align({horizontal = "right", vertical = "top"})
    graphics.text({"last " .. rounded(seconds, 1) .. " seconds", at = {right, bottom + 10}, color = faint_ink})

    if newest == nil then
      graphics.set_text_align({horizontal = "center", vertical = "middle"})
      graphics.set_font({size = 15})
      graphics.text({"Waiting for readings", at = {(left + right) / 2, (top + bottom) / 2}, color = faint_ink})
      return
    end
    graphics.set_line_join("round")
    for i, name in ipairs(series) do
      local points = {}
      for j = first, last do
        local reading = readings[j]
        points[#points + 1] = {right - (newest.elapsed - reading.elapsed) / seconds * (right - left),
                               y_of(reading[name])}
      end
      if #points > 1 then graphics.polyline({points = points, color = colors[i], line_width = 2}) end
    end
  end

  local listener, reason, code = options.subscribe(function(reading)
    last = last + 1
    readings[last] = reading
    while first < last and readings[first].elapsed < reading.elapsed - seconds do
      readings[first] = nil
      first = first + 1
    end
  end)
  if not listener then return nil, reason, code end
  local ok, shown
  ok, shown, reason, code = pcall(graphics.show, {
    title = options.title, background = surface, frame_rate = 30, on_draw = draw,
  })
  if ok and shown then return true end
  listener:stop()
  if not ok then error(shown, level + 1) end
  return nil, reason, code
end

-- }======================================================

return core
