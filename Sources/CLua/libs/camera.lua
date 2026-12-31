-- camera.lua
-- The 'camera' library: photos, videos, and triggers for what the camera
-- sees (movement, and barcodes such as QR codes).
--
-- This file is compiled into the runtime (camera_script.h, made by
-- Scripts/embed-lua.py) and runs once per Lua state, with the same
-- arguments and results as sensors.lua, and then:
--   ui        the 'ui' library, or nil when it is not open

local core, resolve, _, ui = ...

local type, pairs, error, pcall = type, pairs, error, pcall

-- Calls are in parentheses where they return, so that they are not tail
-- calls: errors count the levels to the line of the script.
local camera = {}

local triggers = {"movement", "barcode"}


-- {======================================================
-- Checks
-- =======================================================

-- The file to make: the one given, or a new one named after the time.
-- Called by the library's functions, whose caller gets the errors.
local function output(path, kind)
  if path == nil then
    local folder, message = resolve(".", false)
    if not folder then error(message, 3) end
    path = core.app(3, "new_name", {folder = folder, kind = kind})
  end
  local full, message = resolve(path, true)
  if not full then error(message, 3) end
  return path, full
end

-- Checks the options of a trigger; returns the fields of the request.
local function check_trigger(name, options)
  core.check_name(3, name, triggers, "camera trigger")
  core.check_only(3, options, {gap = true, area = true, sensitivity = name == "movement", text = name == "barcode"}, name)
  core.check_range(3, options.sensitivity, 0, 1, "sensitivity")
  core.check_range(3, options.gap, 0.5, 3600, "gap")
  local area = core.check_area(3, options.area)
  return {trigger = name, sensitivity = options.sensitivity, text = options.text, gap = options.gap, area = area}
end

-- }======================================================


-- camera.authorize()
function camera.authorize()
  return core.app(2, "authorize") == true
end

function camera.take_photo(path, delay)
  core.check_range(2, delay, 0, 86400, "delay")
  local name, full = output(path, "photo")
  core.app(2, "take_photo", {path = full, name = name, delay = delay})
  return name
end

function camera.record(path, seconds, sound)
  core.check_range(2, seconds, 0.5, 3600, "seconds")
  local name, full = output(path, "video")
  core.app(2, "record", {path = full, name = name, seconds = seconds or 10, sound = sound ~= false})
  return name
end

function camera.start_recording(path, sound)
  local name, full = output(path, "video")
  core.app(2, "start_recording", {path = full, name = name, sound = sound ~= false})
  return name
end

-- camera.stop_recording()
function camera.stop_recording()
  return (core.app(2, "stop_recording"))
end

function camera.save_to_photos(path)
  local full, message = resolve(path, false)
  if not full then error(message, 2) end
  core.app(2, "save_to_photos", {path = full, name = path})
end

function camera.on(trigger, on_event, options)
  return (core.listen(2, "on", check_trigger(trigger, options), on_event))
end

function camera.wait_for(trigger, timeout, options)
  local fields = check_trigger(trigger, options)
  fields.timeout = timeout
  return (core.app(2, "wait", fields))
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
  core.app(2, "set", fields)
end

function camera.show(title)
  if ui == nil then error("camera.show needs the 'ui' library", 2) end
  local screen = ui.screen({title = title or "Camera", ui.camera()})
  -- Called this way, its errors come without a position.
  local ok, message = pcall(ui.show, screen)
  if not ok then error(message, 2) end
  return screen
end

return camera, core.dispatch, core.idle
