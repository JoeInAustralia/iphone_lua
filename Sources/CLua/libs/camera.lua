-- camera.lua
-- The 'camera' library: photos, videos, and triggers for what the camera
-- sees (movement, and barcodes such as QR codes).
--
-- This file is compiled into the runtime (camera_script.h, made by
-- Scripts/embed-lua.py) and runs once per Lua state, with the same
-- arguments and results as sensors.lua, and then:
--   ui        the 'ui' library, or nil when it is not open

local core, resolve, _, ui = ...

local type, pairs, error, pcall, tostring = type, pairs, error, pcall, tostring

-- Calls are in parentheses where they return, so that they are not tail
-- calls: errors count the levels to the line of the script.
local camera = {}

local triggers = {"movement", "barcode"}


-- {======================================================
-- Checks
-- =======================================================

-- The file to make: the one given, or a new one named after the time.
-- Called by the library's functions, whose caller gets the errors.
local function output(path, fn, kind)
  core.check(3, path, "string", 1, fn, true)
  if path == nil then
    local folder, message = resolve(".", false)
    if not folder then error(message, 3) end
    path = core.app(3, "new_name", {folder = folder, kind = kind})
  end
  local full, message = resolve(path, true)
  if not full then error(message, 3) end
  return path, full
end

local sides = {"x", "y", "width", "height"}

-- Checks the options of a trigger; returns the fields of the request.
local function check_trigger(name, options, fn, index)
  core.check(3, name, "string", 1, fn)
  core.check_name(3, name, triggers, "camera trigger")
  core.check(3, options, "table", index, fn, true)
  options = options or {}
  local allowed = {gap = "number", area = "table"}
  if name == "movement" then allowed.sensitivity = "number" else allowed.text = "string" end
  core.check_options(3, options, allowed, fn)
  core.check_range(3, options.sensitivity, 0, 1, "option 'sensitivity'")
  core.check_range(3, options.gap, 0.5, 3600, "option 'gap'")
  local area
  if options.area then
    core.check_options(3, options.area, {x = "number", y = "number", width = "number", height = "number"}, fn)
    area = {}
    for i = 1, 4 do
      local side = sides[i]
      area[side] = options.area[side] or i > 2 and 1 - area[sides[i - 2]] or 0
      core.check_range(3, area[side], 0, 1, "'" .. side .. "' of the area")
    end
    if area.width == 0 or area.height == 0 then error("the area is empty", 3) end
  end
  return {trigger = name, sensitivity = options.sensitivity, text = options.text, gap = options.gap, area = area}
end

-- }======================================================


-- camera.authorize()
function camera.authorize()
  return core.app(2, "authorize") == true
end

-- camera.take_photo([path [, options]])
function camera.take_photo(path, options)
  if type(path) == "table" and options == nil then path, options = nil, path end
  core.check(2, options, "table", 2, "take_photo", true)
  options = options or {}
  core.check_options(2, options, {delay = "number"}, "take_photo")
  core.check_range(2, options.delay, 0, 86400, "option 'delay'")
  local name, full = output(path, "take_photo", "photo")
  core.app(2, "take_photo", {path = full, name = name, delay = options.delay})
  return name
end

local function check_sound(options, fn, index)
  core.check(3, options, "table", index, fn, true)
  core.check_options(3, options or {}, {sound = "boolean"}, fn)
  return not (options and options.sound == false)
end

-- camera.record([path [, seconds [, options]]])
function camera.record(path, seconds, options)
  core.check(2, seconds, "number", 2, "record", true)
  core.check_range(2, seconds, 0.5, 3600, "seconds")
  local sound = check_sound(options, "record", 3)
  local name, full = output(path, "record", "video")
  core.app(2, "record", {path = full, name = name, seconds = seconds or 10, sound = sound})
  return name
end

-- camera.start_recording([path [, options]])
function camera.start_recording(path, options)
  if type(path) == "table" and options == nil then path, options = nil, path end
  local sound = check_sound(options, "start_recording", 2)
  local name, full = output(path, "start_recording", "video")
  core.app(2, "start_recording", {path = full, name = name, sound = sound})
  return name
end

-- camera.stop_recording()
function camera.stop_recording()
  return (core.app(2, "stop_recording"))
end

-- camera.save_to_photos(path)
function camera.save_to_photos(path)
  core.check(2, path, "string", 1, "save_to_photos")
  local full, message = resolve(path, false)
  if not full then error(message, 2) end
  core.app(2, "save_to_photos", {path = full, name = path})
end

-- camera.on(trigger, fn [, options])
function camera.on(trigger, fn, options)
  local fields = check_trigger(trigger, options, "on", 3)
  core.check(2, fn, "function", 2, "on")
  return (core.listen(2, "on", fields, fn))
end

-- camera.wait_for(trigger [, seconds [, options]])
function camera.wait_for(trigger, seconds, options)
  local fields = check_trigger(trigger, options, "wait_for", 3)
  core.check(2, seconds, "number", 2, "wait_for", true)
  fields.timeout = seconds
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

-- camera.set{...}
function camera.set(options)
  core.check(2, options, "table", 1, "set")
  local fields = {}
  for name, value in pairs(options) do
    local setting = settings[name]
    if setting == nil then error("the camera has no setting '" .. tostring(name) .. "'", 2) end
    if name == "torch" and type(value) == "boolean" then value = value and 1 or 0 end
    if name == "focus" and type(value) == "table" then
      -- A place in the picture, such as one that was touched.
      core.check_options(2, value, {x = "number", y = "number"}, "set: focus")
      if value.x == nil or value.y == nil then error("a place to focus on needs an 'x' and a 'y'", 2) end
      core.check_range(2, value.x, 0, 1, "'x' of the focus")
      core.check_range(2, value.y, 0, 1, "'y' of the focus")
      value = {x = value.x, y = value.y}
    elseif type(value) == "string" and setting.names then
      core.check_name(2, value, setting.names, "value for '" .. name .. "':")
    elseif type(value) == "number" and setting.low then
      core.check_range(2, value, setting.low, setting.high, "'" .. name .. "'")
    else
      error("'" .. name .. "' must be a " .. (setting.low and "number" or "string") .. ", not " .. type(value), 2)
    end
    fields[name] = value
  end
  core.app(2, "set", fields)
end

-- camera.show([title])
function camera.show(title)
  core.check(2, title, "string", 1, "show", true)
  if ui == nil then error("camera.show needs the 'ui' library", 2) end
  local screen = ui.screen{title = title or "Camera", ui.camera{}}
  -- Called this way, its errors come without a position.
  local ok, message = pcall(ui.show, screen)
  if not ok then error(message, 2) end
  return screen
end

return camera, core.dispatch, core.idle
