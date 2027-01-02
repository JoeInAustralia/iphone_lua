-- camera.lua
-- The 'camera' library: photos, videos, and triggers for what the camera
-- sees (movement, barcodes such as QR codes, light), and how bright it is.
--
-- This file is compiled into the runtime (camera_script.h, made by
-- Scripts/embed-lua.py) and runs once per Lua state, with the same
-- arguments and results as sensors.lua, and then:
--   ui        the 'ui' library, or nil when it is not open

local core, resolve, _, ui = ...

local type, pairs, error, pcall = type, pairs, error, pcall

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
