-- camera.lua
-- The 'camera' library: photos, videos, and triggers for what the camera
-- sees (movement, barcodes such as QR codes, light), how bright it is, and
-- the shape of surfaces.
--
-- This file is compiled into the runtime (camera_script.h, made by
-- Scripts/embed-lua.py) and runs once per Lua state, with the same
-- arguments and results as sensors.lua, and then:
--   ui        the 'ui' library, or nil when it is not open
-- and, after the others of sensing.c:
--   exchange  calls the app as 'request' does, and also returns the bytes of
--             its answer
--   surfaces  makes surfaces (surface.c)

local core, resolve, _, ui, _, _, _, _, _, exchange, surfaces = ...

local type, pairs, ipairs, error, pcall = type, pairs, ipairs, error, pcall

-- What cannot be done is returned as nil, a reason and a code; see core.app
-- for the levels of errors.
local camera = {}

local triggers = {"movement", "barcode", "bright", "dark"}


-- {======================================================
-- Checks
-- =======================================================

-- The options that go with each trigger.
local light = {area = true, level = true}
local allowed = {
  movement = {gap = true, area = true, sensitivity = true},
  barcode = {gap = true, area = true, text = true},
  bright = light, dark = light,
}

-- Checks the options of a trigger; returns the fields of the request.
local function check_trigger(name, options)
  core.check_name(3, name, triggers, "camera trigger")
  core.check_only(3, options, allowed[name], name)
  core.check_range(3, options.sensitivity, 0, 1, "sensitivity")
  core.check_range(3, options.gap, 0.5, 3600, "gap")
  core.check_range(3, options.level, 0.01, 100000, "level")
  local area = core.check_area(3, options.area)
  return {trigger = name, sensitivity = options.sensitivity, text = options.text, gap = options.gap,
          level = options.level, area = area}
end

-- }======================================================


-- camera.authorize()
function camera.authorize()
  return core.test(1, "authorize")
end

function camera.take_photo(path, delay)
  core.check_range(2, delay, 0, 86400, "delay")
  local name, full, code = core.output(2, resolve, path, "photo")
  if not name then return nil, full, code end
  return core.app(1, "take_photo", {path = full, name = name, delay = delay})
end

function camera.record(path, seconds, sound, overwrite)
  core.check_range(2, seconds, 0.5, 3600, "seconds")
  local name, full, code = core.output(2, resolve, path, "video")
  if not name then return nil, full, code end
  return core.app(1, "record", {path = full, name = name, seconds = seconds or 10, sound = sound ~= false,
                                overwrite = overwrite})
end

function camera.start_recording(path, sound, overwrite)
  local name, full, code = core.output(2, resolve, path, "video")
  if not name then return nil, full, code end
  return core.app(1, "start_recording", {path = full, name = name, sound = sound ~= false, overwrite = overwrite})
end

-- camera.recording(): {path = , elapsed = } while there is one, or nil.
function camera.recording()
  return core.app(1, "recording")
end

-- camera.stop_recording()
function camera.stop_recording()
  return core.app(1, "stop_recording")
end

function camera.save_to_photos(path)
  local full, reason, code = resolve(path, false)
  if not full then return nil, reason, code end
  return core.act(1, "save_to_photos", {path = full, name = path})
end

function camera.on(trigger, on_event, options)
  return core.listen(1, "on", check_trigger(trigger, options), on_event)
end

function camera.wait_for(trigger, timeout, options)
  local fields = check_trigger(trigger, options)
  fields.timeout = timeout
  return core.reading(1, "wait", fields)
end

function camera.brightness(area)
  return core.app(1, "brightness", {area = core.check_area(2, area)})
end

function camera.watch_brightness(on_event, rate, area)
  core.check_range(2, rate, 0.1, 10, "rate")
  return core.listen(1, "watch_brightness", {rate = rate or 5, area = core.check_area(2, area)}, on_event)
end

function camera.graph_brightness(seconds, area)
  core.check_range(2, seconds, 1, 60, "seconds")
  area = core.check_area(2, area)
  return core.graph(1, {
    title = "Brightness", unit = "lux", smallest = 10, positive = true,
    series = {"brightness"}, seconds = seconds or 10,
    subscribe = function(fn) return core.listen(2, "watch_brightness", {rate = 10, area = area}, fn) end,
  })
end

-- core.app for answers with bytes: returns the value and these.
local function fetch(level, call, fields)
  local ok, value, bytes = exchange(call, fields)
  if ok then return value, bytes end
  if bytes == nil then error(value, level + 1) end
  return core.fail(value, bytes)
end

function camera.depth(camera, frames, delay, area)
  if camera then core.check_name(2, camera, {"back", "front"}, "camera") end
  core.check_range(2, frames, 1, 300, "frames")
  core.check_range(2, delay, 0, 86400, "delay")
  area = core.check_area(2, area)
  local size, bytes, code = fetch(2, "depth", {camera = camera, frames = frames or 30, delay = delay, area = area})
  if not size then return nil, bytes, code end
  return surfaces.depth(size, bytes)
end

function camera.relief(photos, lights, size, width, area, even_light)
  if #photos < 3 or #photos > 16 then error("'photos' must be from 3 to 16 photos, not " .. #photos, 2) end
  if #lights ~= #photos then
    error("'lights' must say for each of the " .. #photos .. " photos where the light was, not for " .. #lights, 2)
  end
  for i, light in ipairs(lights) do
    if type(light) ~= "table" or type(light.angle) ~= "number" or type(light.height) ~= "number" then
      error("light " .. i .. " must be a table such as {angle = 90, height = 45}", 2)
    end
    core.check_range(2, light.angle, -360, 360, "angle' of light '" .. i)
    core.check_range(2, light.height, 5, 90, "height' of light '" .. i)
  end
  for i, photo in ipairs(photos) do
    if type(photo) ~= "string" then error("photo " .. i .. " must be a path, not a " .. type(photo), 2) end
  end
  core.check_range(2, size, 64, 2048, "size")
  core.check_range(2, width, 0.0001, 1000, "width")
  area = core.check_area(2, area)
  local first
  local contents = {}
  for i, photo in ipairs(photos) do
    local full, reason, code = resolve(photo, false)
    if not full then return nil, reason, code end
    local shape
    shape, reason, code = fetch(2, "read_photo", {path = full, name = photo, size = size or 1024, area = area})
    if not shape then return nil, reason, code end
    first = first or shape
    if shape.width ~= first.width or shape.height ~= first.height then
      return core.fail(photo .. ": not the same shape as " .. photos[1], "invalid_data")
    end
    contents[i] = reason
  end
  return surfaces.relief(first, contents, lights, width, even_light ~= false)
end

-- What each setting may be: names, a range of numbers, or both.
local settings = {
  camera = {names = {"back", "front"}},
  zoom = {low = 0.1, high = 200},
  flash = {names = {"auto", "on", "off"}},
  torch = {low = 0, high = 1},
  exposure = {low = -8, high = 8},
  focus = {names = {"auto"}, low = 0, high = 1},
  shutter = {names = {"auto"}, low = 0.00001, high = 1},
  iso = {names = {"auto"}, low = 1, high = 100000},
  white_balance = {names = {"auto"}, low = 2000, high = 10000},
}

function camera.set(options)
  local fields = {}
  for name, value in pairs(options) do
    local setting = settings[name]
    if name == "torch" and type(value) == "boolean" then value = value and 1 or 0 end
    if name == "focus" and type(value) == "table" then
      -- A place in the picture, such as one that was touched.
      local x, y = value.x or value[1], value.y or value[2]
      if type(x) ~= "number" or type(y) ~= "number" then
        error("a place to focus on must be a point such as {0.5, 0.2}, as fractions from the top left", 2)
      end
      core.check_range(2, x, 0, 1, "x' of 'focus")
      core.check_range(2, y, 0, 1, "y' of 'focus")
      value = {x = x, y = y}
    elseif type(value) == "string" and setting.names then
      core.check_name(2, value, setting.names, "value for '" .. name .. "':")
    elseif type(value) == "number" and setting.low then
      core.check_range(2, value, setting.low, setting.high, name)
    else
      error("'" .. name .. "' must be a " .. (setting.low and "number" or "string") .. ", not " .. type(value), 2)
    end
    fields[name] = value
  end
  return core.act(1, "set", fields)
end

function camera.show(title)
  if ui == nil then error("camera.show needs the 'ui' library", 2) end
  local screen = ui.screen({title = title or "Camera", ui.camera()})
  -- Called this way, its errors come without a position.
  local ok, shown, reason, code = pcall(ui.show, screen)
  if not ok then error(shown, 2) end
  if not shown then return nil, reason, code end
  return screen
end

return camera, core.dispatch, core.idle
