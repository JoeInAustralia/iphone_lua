-- trigger.lua
-- The 'trigger' library: functions that respond to triggers, and apart from
-- them the choice of what counts as a trigger.
--
-- This file is compiled into the runtime (trigger_script.h, made by
-- Scripts/embed-lua.py) and runs once per Lua state, with the same
-- arguments and results as sensors.lua, and then:
--   ui        (not used)
--   loaded    the open libraries by name

local core, _, _, _, loaded = ...

local type, pairs, ipairs, error, pcall, tostring, setmetatable =
      type, pairs, ipairs, error, pcall, tostring, setmetatable

-- Calls are in parentheses where they return, so that they are not tail
-- calls: errors count the levels to the line of the script.
local trigger = {}

-- What can be a trigger, and the library that notices it. The app itself
-- gives those of 'trigger' and 'touch'.
local sources = {
  {"siri", "trigger"}, {"notification", "trigger"}, {"timer", "trigger"},
  {"tap", "touch"}, {"double_tap", "touch"}, {"long_press", "touch"},
  {"clap", "sound"}, {"loud", "sound"},
  {"movement", "camera"}, {"barcode", "camera"},
  {"text", "vision"}, {"object", "vision"}, {"face", "vision"}, {"animal", "vision"}, {"body", "vision"},
  {"hand", "vision"},
  {"moved", "sensors"}, {"picked_up", "sensors"}, {"put_down", "sensors"}, {"shaken", "sensors"},
  {"dropped", "sensors"}, {"face_down", "sensors"}, {"face_up", "sensors"}, {"magnet", "sensors"}, {"steps", "sensors"},
  {"covered", "sensors"}, {"uncovered", "sensors"}, {"plugged_in", "sensors"}, {"unplugged", "sensors"},
  {"activity", "sensors"}, {"nod", "sensors"}, {"head_shake", "sensors"},
  {"homekit", "homekit"},
  {"bluetooth", "bluetooth"},
}
local names, library_of = {}, {}
for i, source in ipairs(sources) do
  names[i] = source[1]
  library_of[source[1]] = source[2]
end

-- Each library's 'on', kept now in case the script changes the library.
local listen = {}
for _, name in ipairs{"sound", "camera", "vision", "sensors"} do
  listen[name] = loaded[name] and loaded[name].on
end

-- For HomeKit the options say which accessory to listen to, and to what.
local find_accessory = loaded.homekit and loaded.homekit.find
listen.homekit = find_accessory and function(_, respond, options)
  local accessory, message = options.accessory, nil
  if type(accessory) == "string" then
    accessory, message = find_accessory(accessory, options.room)
    if not accessory then error(message, 0) end
  end
  -- Called this way, its errors come without a position.
  local ok, listener = pcall(accessory.on_change, accessory, options.name, respond, {value = options.value})
  if not ok then error(listener, 0) end
  return listener
end

-- Checks what 'listen.homekit' does not.
local function check_homekit(options)
  for key in pairs(options) do
    if key ~= "accessory" and key ~= "room" and key ~= "name" and key ~= "value" then
      error("trigger.use(\"homekit\") has no option '" .. tostring(key) .. "'", 3)
    end
  end
  local kind = type(options.accessory)
  if kind ~= "string" and not (kind == "table" and options.accessory.on_change) then
    error("trigger.use(\"homekit\") needs the option 'accessory', a name or an accessory", 3)
  end
  if type(options.name) ~= "string" then
    error("trigger.use(\"homekit\") needs the option 'name', such as \"motion\" or \"on\"", 3)
  end
  if options.room ~= nil and type(options.room) ~= "string" then
    error("option 'room' must be a string, not " .. type(options.room), 3)
  end
end


-- For Bluetooth they say which value of which device counts.
local connect = loaded.bluetooth and loaded.bluetooth.connect
listen.bluetooth = connect and function(_, respond, options)
  -- Called this way, their errors come without a position.
  local ok, device, message = true, options.device, nil
  if type(device) == "string" then
    ok, device, message = pcall(connect, device)
    if not ok or not device then error(message or device, 0) end
  end
  local listener
  ok, listener, message = pcall(device.on_value, device, options.name, respond,
                                {format = options.format, value = options.value})
  if not ok or not listener then error(message or listener, 0) end
  return listener
end

local function check_bluetooth(options)
  for key in pairs(options) do
    if key ~= "device" and key ~= "name" and key ~= "format" and key ~= "value" then
      error("trigger.use(\"bluetooth\") has no option '" .. tostring(key) .. "'", 3)
    end
  end
  local kind = type(options.device)
  if kind ~= "string" and not (kind == "table" and options.device.on_value) then
    error("trigger.use(\"bluetooth\") needs the option 'device', a name or a device", 3)
  end
  if type(options.name) ~= "string" then
    error("trigger.use(\"bluetooth\") needs the option 'name', such as \"heart_rate\" or a UUID", 3)
  end
end


-- {======================================================
-- The functions that respond
-- =======================================================

-- The listeners made by trigger.on that have not been stopped, in order.
-- The list is replaced, not changed, as 'fire' may be going through it.
local responders = {}
local functions = setmetatable({}, {__mode = "k"})

local methods = {}
local meta = {__index = methods, __name = "trigger.listener"}

-- listener:stop(): stopping twice is fine.
function methods:stop()
  if functions[self] == nil then
    error("bad self to 'stop' (a listener expected; call it with a colon, as in listener:stop())", 2)
  end
  local left = {}
  for _, listener in ipairs(responders) do
    if listener ~= self then left[#left + 1] = listener end
  end
  responders = left
end

local function is_listening(listener)
  for _, other in ipairs(responders) do
    if other == listener then return true end
  end
  return false
end

local function fire(source, event)
  event.source = source
  for _, listener in ipairs(responders) do
    -- One that ran before it may have stopped it.
    if is_listening(listener) then functions[listener](event) end
  end
end

-- }======================================================


-- trigger.on(fn)
function trigger.on(fn)
  core.check(2, fn, "function", 1, "on")
  local listener = setmetatable({}, meta)
  functions[listener] = fn
  local all = {}
  for i, other in ipairs(responders) do all[i] = other end
  all[#all + 1] = listener
  responders = all
  return listener
end

-- trigger.use(source [, options])
function trigger.use(source, options)
  core.check(2, source, "string", 1, "use")
  core.check_name(2, source, names, "trigger")
  core.check(2, options, "table", 2, "use", true)
  local library = library_of[source]
  local function respond(event) fire(source, event) end
  if library == "trigger" or library == "sensors" then
    core.check_options(2, options or {}, source == "steps" and {every = "number"} or
                       source == "activity" and {activity = "string"} or {},
                       "use(\"" .. source .. "\")")
  end
  if library == "touch" then
    options = options or {}
    core.check_options(2, options, {fingers = "number"}, "use(\"" .. source .. "\")")
    local fingers = options.fingers or 1
    if fingers % 1 ~= 0 then error("option 'fingers' must be a whole number, not " .. fingers, 2) end
    core.check_range(2, fingers, 1, 5, "option 'fingers'")
    return (core.listen(2, "on", {trigger = source, fingers = fingers}, respond))
  end
  if library == "trigger" then
    return (core.listen(2, "on", {trigger = source}, respond))
  end
  if listen[library] == nil then
    error("the trigger '" .. source .. "' needs the '" .. library .. "' library", 2)
  end
  if library == "homekit" then
    options = options or {}
    check_homekit(options)
  end
  if library == "bluetooth" then
    options = options or {}
    check_bluetooth(options)
  end
  -- Called this way, its errors come without a position.
  local ok, listener = pcall(listen[library], source, respond, options)
  if not ok then error(listener, 2) end
  return listener
end

-- trigger.fire([source])
function trigger.fire(source)
  core.check(2, source, "string", 1, "fire", true)
  fire(source or "script", {})
end

return trigger, core.dispatch, core.idle
