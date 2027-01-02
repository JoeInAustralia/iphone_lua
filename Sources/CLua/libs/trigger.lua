-- trigger.lua
-- The 'trigger' library: functions that respond to triggers, and apart from
-- them the choice of what counts as a trigger.
--
-- This file is compiled into the runtime (trigger_script.h, made by
-- Scripts/embed-lua.py) and runs once per Lua state, with the same
-- arguments and results as sensors.lua, and then:
--   ui        (not used)
--   loaded    the open libraries by name
--   hex, unhex   (not used)
--   call(f, arg)   calls f(arg), which cannot yield
--   running(thread)   whether that thread has not ended with an error;
--                  without one, returns the thread that calls it

local core, _, _, _, loaded, _, _, call, running = ...

local type, ipairs, error, pcall, setmetatable = type, ipairs, error, pcall, setmetatable

-- What cannot be done is returned as nil, a reason and a code; see core.app
-- for the levels of errors.
local trigger = {}

-- What can be a trigger, and the library that notices it. The app itself
-- gives those of 'trigger' and 'touch'.
local sources = {
  {"siri", "trigger"}, {"notification", "trigger"}, {"timer", "trigger"},
  {"tap", "touch"}, {"double_tap", "touch"}, {"long_press", "touch"},
  {"clap", "sound"}, {"loud", "sound"}, {"whistle", "sound"}, {"sound", "sound"},
  {"movement", "camera"}, {"barcode", "camera"}, {"bright", "camera"}, {"dark", "camera"},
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

-- The arguments of trigger.use that go with each; the others have none.
local fingers, level = {fingers = true}, {level = true}
local allowed = {
  tap = fingers, double_tap = fingers, long_press = fingers,
  clap = level, loud = level, whistle = level,
  sound = {name = true, confidence = true, gap = true},
  movement = {area = true, gap = true, sensitivity = true},
  barcode = {area = true, gap = true, text = true},
  bright = {area = true, level = true},
  dark = {area = true, level = true},
  text = {area = true, gap = true, text = true, languages = true, fast = true},
  object = {gap = true, name = true, confidence = true},
  face = {area = true, gap = true, count = true},
  animal = {area = true, gap = true, name = true, count = true},
  body = {area = true, gap = true, count = true},
  hand = {area = true, gap = true, side = true, fingers = true, count = true},
  steps = {every = true},
  activity = {activity = true},
  homekit = {accessory = true, room = true, name = true, value = true},
  bluetooth = {device = true, name = true, format = true, value = true},
}

-- What starts listening, by library, given the arguments of trigger.use and
-- with them 'trigger' and 'on_event'. Each
-- library's 'on' is kept now in case the script changes the library.
local listen = {}
for _, name in ipairs{"sound", "camera", "vision", "sensors"} do
  listen[name] = loaded[name] and loaded[name].on
end

-- For HomeKit the options say which accessory to listen to, and to what.
local find_accessory = loaded.homekit and loaded.homekit.find
listen.homekit = find_accessory and function(options)
  local accessory = options.accessory
  if type(accessory) == "string" then
    local reason, code
    accessory, reason, code = find_accessory({name = accessory, room = options.room})
    if code then return nil, reason, code end
    if not accessory then
      return core.fail("there is no accessory named '" .. options.accessory .. "'" ..
                       (options.room and " in '" .. options.room .. "'" or ""), "not_found")
    end
  end
  return accessory:on_change({name = options.name, on_event = options.on_event, value = options.value})
end

-- For Bluetooth they say which value of which device counts.
local connect = loaded.bluetooth and loaded.bluetooth.connect
listen.bluetooth = connect and function(options)
  local device = options.device
  if type(device) == "string" then
    local reason, code
    device, reason, code = connect({device = device})
    if not device then return nil, reason, code end
  end
  return device:on_value({name = options.name, on_event = options.on_event, format = options.format,
                          value = options.value})
end

local function check_there(value, source, what)
  if value == nil then error("the trigger '" .. source .. "' needs " .. what, 3) end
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

-- The events being passed on: a list with the 'first' and 'last' that wait,
-- and the 'thread' that does it. Nil when there are none.
local queue

-- An event fired by one of the functions waits until all of them have had
-- the current one, so all of them see the events in the same order.
local function fire(source, event)
  event.source = source
  -- A coroutine that ended with an error leaves its queue behind.
  if queue and running(queue.thread) then
    queue.last = queue.last + 1
    queue[queue.last] = event
    return
  end
  local mine = {event, first = 1, last = 1, thread = running()}
  -- After any other error the next event starts afresh, too.
  local _ <close> = setmetatable({}, {__close = function()
    if queue == mine then queue = nil end
  end})
  queue = mine
  while mine.first <= mine.last do
    event = mine[mine.first]
    mine[mine.first] = nil
    mine.first = mine.first + 1
    for _, listener in ipairs(responders) do
      -- One that ran before it may have stopped it.
      if is_listening(listener) then call(functions[listener], event) end
    end
  end
end

-- }======================================================


function trigger.on(on_event)
  local listener = setmetatable({}, meta)
  functions[listener] = on_event
  local all = {}
  for i, other in ipairs(responders) do all[i] = other end
  all[#all + 1] = listener
  responders = all
  return listener
end

function trigger.use(source, options)
  core.check_name(2, source, names, "trigger")
  core.check_only(2, options, allowed[source] or {}, source)
  local library = library_of[source]
  local function respond(event) fire(source, event) end
  if library == "touch" then
    core.check_range(2, options.fingers, 1, 5, "fingers")
    return core.listen(1, "on", {trigger = source, fingers = options.fingers or 1}, respond)
  end
  if library == "trigger" then
    return core.listen(1, "on", {trigger = source}, respond)
  end
  if listen[library] == nil then
    error("the trigger '" .. source .. "' needs the '" .. library .. "' library", 2)
  end
  if library == "homekit" then
    check_there(options.accessory, source, "an 'accessory', by its name or from homekit.find")
    check_there(options.name, source, "the 'name' of a value, such as \"motion\" or \"on\"")
  elseif library == "bluetooth" then
    check_there(options.device, source, "a 'device', by its name or from bluetooth.connect")
    check_there(options.name, source, "the 'name' of a value, such as \"heart_rate\" or a UUID")
  else
    options.trigger = source
  end
  options.on_event = respond
  local ok, listener, reason, code = pcall(listen[library], options)
  if not ok then error(listener, 2) end
  if not listener then return nil, reason, code end
  return listener
end

-- What the script says about its event goes in a field of its own, so that it
-- cannot take the place of the others.
function trigger.fire(source, data)
  local timestamp, elapsed = core.clock()
  fire(source or "script", {timestamp = timestamp, elapsed = elapsed, data = data})
end

return trigger, core.dispatch, core.idle
