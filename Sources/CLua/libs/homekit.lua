-- homekit.lua
-- The 'homekit' library: reads and controls the accessories of the user's
-- homes, and runs their scenes.
--
-- HomeKit's own terms are kept: a home has accessories, an accessory has
-- services (a lamp, each socket of a power strip), and a service has
-- characteristics (on, brightness). The app sends the layout of the homes
-- in one piece; values are read and written one at a time.
--
-- Errors: without access to HomeKit (refused, or the app in the background)
-- functions raise. An accessory that does not answer is an ordinary event,
-- so reading or writing it returns nil and a message.
--
-- This file is compiled into the runtime (homekit_script.h, made by
-- Scripts/embed-lua.py) and runs once per Lua state, with the same
-- arguments and results as sensors.lua. Only the base library may be relied
-- on: scripts can run without the others.

local core = ...
local request = core.request

local type, pairs, ipairs, error, tostring, setmetatable =
      type, pairs, ipairs, error, tostring, setmetatable
local lower = type(string) == "table" and string.lower or function(s) return s end

local homekit = {}

-- The characteristics of accessories and services, by object:
--   {id, name, format, readable, writable, watchable, min, max, step, unit,
--    valid}
-- Kept out of the objects so that they print and encode cleanly.
local records = setmetatable({}, {__mode = "k"})

-- What the numbers of some characteristics mean, from 0. These are the
-- enumerations in Apple's HomeKit documentation.
local flag = {[0] = false, true}
local states = {
  active = flag,
  -- The numbers of the HomeKit Accessory Protocol; Apple has no names for
  -- them in HomeKit itself.
  button_press = {[0] = "single", "double", "long"},
  air_quality = {[0] = "unknown", "excellent", "good", "fair", "inferior", "poor"},
  carbon_dioxide_detected = flag,
  carbon_monoxide_detected = flag,
  charging_state = {[0] = "not_charging", "charging", "not_chargeable"},
  -- HomeKit's 0 is "contact detected": the door or window is closed.
  contact = {[0] = true, false},
  current_air_purifier = {[0] = "inactive", "idle", "active"},
  current_door = {[0] = "open", "closed", "opening", "closing", "stopped"},
  current_fan = {[0] = "inactive", "idle", "active"},
  current_heater_cooler = {[0] = "inactive", "idle", "heating", "cooling"},
  current_heating_cooling = {[0] = "off", "heat", "cool"},
  current_humidifier = {[0] = "inactive", "idle", "humidifying", "dehumidifying"},
  current_lock = {[0] = "unlocked", "locked", "jammed", "unknown"},
  current_security = {[0] = "stay", "away", "night", "off", "triggered"},
  fault = flag,
  filter_change = flag,
  in_use = flag,
  leak = flag,
  lock_controls = flag,
  low_battery = flag,
  occupancy = flag,
  position_state = {[0] = "closing", "opening", "stopped"},
  rotation_direction = {[0] = "clockwise", "counterclockwise"},
  smoke = flag,
  swing = flag,
  tampered = flag,
  target_air_purifier = {[0] = "manual", "auto"},
  target_door = {[0] = "open", "closed"},
  target_fan = {[0] = "manual", "auto"},
  target_heater_cooler = {[0] = "auto", "heat", "cool"},
  target_heating_cooling = {[0] = "off", "heat", "cool", "auto"},
  target_humidifier = {[0] = "auto", "humidify", "dehumidify"},
  target_lock = {[0] = "unlocked", "locked"},
  target_security = {[0] = "stay", "away", "night", "off"},
  temperature_units = {[0] = "celsius", "fahrenheit"},
}


-- {======================================================
-- Helpers
-- =======================================================

-- Calls the app, raising its errors at the script's line.
local function app(call, fields)
  local ok, value = request(call, fields)
  if not ok then error(value, 3) end
  return value
end

local function check(value, expected, index, name, optional)
  if optional and value == nil then return end
  if type(value) ~= expected then
    error("bad argument #" .. index .. " to '" .. name .. "' (" .. expected ..
          " expected, got " .. (value == nil and "no value" or type(value)) .. ")", 3)
  end
end

-- Whether a name is the one asked for. Letter case does not matter, as in
-- the Home app and Siri.
local function same(name, wanted)
  return name ~= nil and (name == wanted or lower(name) == lower(wanted))
end

-- "a, b, c", for messages.
local function listed(names)
  local text = ""
  for i, name in ipairs(names) do
    text = text .. (i > 1 and ", " or "") .. name
  end
  return text
end

local function quoted(value)
  return type(value) == "string" and "'" .. value .. "'" or tostring(value)
end

-- The states a characteristic can be given or have, in order.
local function allowed_states(record)
  local meaning = states[record.name]
  if not meaning then return nil end
  local list = {}
  if record.valid then
    for _, number in ipairs(record.valid) do
      if meaning[number] ~= nil then list[#list + 1] = meaning[number] end
    end
  else
    for number = 0, #meaning do list[#list + 1] = meaning[number] end
  end
  return list
end

-- }======================================================


-- {======================================================
-- Accessories and services
-- =======================================================

local methods = {}
local meta = {__index = methods, __name = "homekit.accessory"}

-- The characteristic called 'name'. When several services have it, the
-- first service's; the app sends the main service first.
local function find_record(object, name)
  for _, record in ipairs(records[object]) do
    if record.name == name then return record end
  end
end

local function checked_object(object, method)
  if records[object] == nil then
    error("bad self to '" .. method .. "' (an accessory expected; call it with a colon, as in lamp:" .. method .. "())", 3)
  end
end

local function record_named(object, name)
  local record = find_record(object, name)
  if record then return record end
  local names, seen = {}, {}
  for _, other in ipairs(records[object]) do
    if not seen[other.name] then
      seen[other.name] = true
      names[#names + 1] = other.name
    end
  end
  error("'" .. object.name .. "' has no '" .. name .. "'" ..
        (#names > 0 and " (it has: " .. listed(names) .. ")" or ""), 3)
end

-- What a script sees for the number, boolean or text HomeKit has.
local function decoded(record, value)
  local meaning = states[record.name]
  if meaning == nil or type(value) ~= "number" then return value end
  for number = 0, #meaning do
    if number == value then return meaning[number] end
  end
  return value
end

-- What HomeKit gets for a script's value; or nil and what is wrong.
local function encoded(record, value)
  local meaning = states[record.name]
  if meaning and record.format ~= "bool" then
    local list = allowed_states(record)
    for _, state in ipairs(list) do
      if state == value then
        for number = 0, #meaning do
          if meaning[number] == value then return number end
        end
      end
    end
    local names = {}
    for i, state in ipairs(list) do names[i] = quoted(state) end
    return nil, "must be one of " .. listed(names) .. ", not " .. quoted(value)
  end
  local expected = record.format == "bool" and "boolean"
    or record.format == "string" and "string" or "number"
  if type(value) ~= expected then
    return nil, "must be a " .. expected .. ", not " ..
      (type(value) == "string" and quoted(value) or type(value))
  end
  if expected == "number" then
    if value ~= value then return nil, "must be a number, not nan" end
    if record.min and value < record.min or record.max and value > record.max then
      return nil, "must be " ..
        (record.min and record.max and "from " .. record.min .. " to " .. record.max
         or record.min and "at least " .. record.min or "at most " .. record.max) ..
        ", not " .. value
    end
  end
  return value
end

-- Reads a characteristic: its value, or nil and a message.
local function read(record)
  local ok, answer = request("read", {id = record.id})
  if not ok then return nil, answer, true end
  if answer.failed then return nil, answer.failed end
  return decoded(record, answer.value)
end

-- Writes a value that has been encoded: true, or nil and a message.
local function write(record, value)
  local ok, answer = request("write", {id = record.id, format = record.format, value = value})
  if not ok then return nil, answer, true end
  if answer.failed then return nil, answer.failed end
  return true
end

-- accessory:get(name)
function methods:get(name)
  checked_object(self, "get")
  check(name, "string", 1, "get")
  local record = record_named(self, name)
  if not record.readable then
    error("'" .. name .. "' of '" .. self.name .. "' cannot be read", 2)
  end
  local value, message, fatal = read(record)
  if fatal then error(message, 2) end
  if message then return nil, message end
  return value
end

-- accessory:set(name, value)
function methods:set(name, value)
  checked_object(self, "set")
  check(name, "string", 1, "set")
  local record = record_named(self, name)
  if not record.writable then
    error("'" .. name .. "' of '" .. self.name .. "' cannot be changed", 2)
  end
  local new, wrong = encoded(record, value)
  if wrong then
    error("'" .. name .. "' of '" .. self.name .. "' " .. wrong, 2)
  end
  local ok, message, fatal = write(record, new)
  if fatal then error(message, 2) end
  if message then return nil, message end
  return ok
end

-- accessory:has(name)
function methods:has(name)
  checked_object(self, "has")
  check(name, "string", 1, "has")
  return find_record(self, name) ~= nil
end

-- accessory:characteristics()
function methods:characteristics()
  checked_object(self, "characteristics")
  local list = {}
  for i, record in ipairs(records[self]) do
    list[i] = {
      name = record.name,
      readable = record.readable,
      writable = record.writable,
      watchable = record.watchable,
      min = record.min,
      max = record.max,
      step = record.step,
      unit = record.unit,
      values = allowed_states(record),
    }
  end
  return list
end

-- accessory:on_change(name, fn [, options])
function methods:on_change(name, fn, options)
  checked_object(self, "on_change")
  check(name, "string", 1, "on_change")
  check(fn, "function", 2, "on_change")
  check(options, "table", 3, "on_change", true)
  local record = record_named(self, name)
  if not record.watchable then
    error("'" .. name .. "' of '" .. self.name .. "' does not report its changes", 2)
  end
  local wanted
  for key, value in pairs(options or {}) do
    if key ~= "value" then
      error("accessory:on_change has no option '" .. tostring(key) .. "' (use value)", 2)
    end
    wanted = value
  end
  if wanted ~= nil then
    local _, wrong = encoded(record, wanted)
    if wrong then error("option 'value' " .. wrong, 2) end
  end
  -- Presses have no state: each counts, even when it is like the last.
  local fields = {characteristic = record.id, momentary = name == "button_press",
                  writable = record.writable}
  return (core.listen(2, "watch", fields, function(given)
    local value = decoded(record, given.value)
    if wanted ~= nil and value ~= wanted then return end
    fn({
      accessory = self.name,
      room = self.room,
      name = name,
      value = value,
      previous = decoded(record, given.previous),
      time = given.time,
    })
  end))
end

-- What turning an accessory on and off changes. Newer kinds of accessory
-- (heaters, purifiers, valves) are 'active' rather than 'on'.
local function switch(object)
  for _, name in ipairs{"on", "active"} do
    local record = find_record(object, name)
    if record and record.writable then return record end
  end
  error("'" .. object.name .. "' cannot be turned on and off", 3)
end

local function turn(record, on)
  return write(record, (encoded(record, on)))
end

function methods:turn_on()
  checked_object(self, "turn_on")
  local ok, message, fatal = turn(switch(self), true)
  if fatal then error(message, 2) end
  if message then return nil, message end
  return ok
end

function methods:turn_off()
  checked_object(self, "turn_off")
  local ok, message, fatal = turn(switch(self), false)
  if fatal then error(message, 2) end
  if message then return nil, message end
  return ok
end

-- accessory:toggle(): returns whether it is now on, or nil and a message.
function methods:toggle()
  checked_object(self, "toggle")
  local record = switch(self)
  local on, message, fatal = read(record)
  if fatal then error(message, 2) end
  if message then return nil, message end
  local _, failed, stopped = turn(record, not on)
  if stopped then error(failed, 2) end
  if failed then return nil, failed end
  return not on
end

-- Makes the object scripts use for an accessory of the app's answer.
local function accessory_object(home, given)
  local all = {}
  local services = {}
  for i, service in ipairs(given.services) do
    local object = setmetatable({
      id = service.id,
      name = service.name,
      type = service.type,
      accessory = given.name,
      room = given.room,
      home = home.name,
      reachable = given.reachable,
    }, meta)
    records[object] = service.characteristics
    services[i] = object
    for _, record in ipairs(service.characteristics) do all[#all + 1] = record end
  end
  local object = setmetatable({
    id = given.id,
    name = given.name,
    type = services[1] and services[1].type or "other",
    room = given.room,
    home = home.name,
    reachable = given.reachable,
    manufacturer = given.manufacturer,
    model = given.model,
    services = services,
  }, meta)
  records[object] = all
  return object
end

-- }======================================================


-- {======================================================
-- Homes
-- =======================================================

-- homekit.authorize()
function homekit.authorize()
  return app("authorize") == true
end

-- homekit.homes()
function homekit.homes()
  local list = {}
  for i, home in ipairs(app("homes")) do
    local scenes = {}
    for j, scene in ipairs(home.scenes) do scenes[j] = scene.name end
    list[i] = {id = home.id, name = home.name, primary = home.primary,
               rooms = home.rooms, scenes = scenes}
  end
  return list
end

local filters = {home = true, room = true, type = true}

-- homekit.accessories([filter])
function homekit.accessories(filter)
  check(filter, "table", 1, "accessories", true)
  filter = filter or {}
  for key, value in pairs(filter) do
    if not filters[key] then
      error("homekit.accessories has no option '" .. tostring(key) .. "' (use home, room or type)", 2)
    end
    if type(value) ~= "string" then
      error("option '" .. key .. "' must be a string, not " .. type(value), 2)
    end
  end
  local list = {}
  for _, home in ipairs(app("homes")) do
    if filter.home == nil or same(home.name, filter.home) then
      for _, given in ipairs(home.accessories) do
        local matches = filter.room == nil or same(given.room, filter.room)
        if matches and filter.type then
          matches = false
          for _, service in ipairs(given.services) do
            matches = matches or service.type == filter.type
          end
        end
        if matches then list[#list + 1] = accessory_object(home, given) end
      end
    end
  end
  return list
end

-- homekit.find(name [, room]): an accessory; or a service, since the Home
-- app shows some services (the sockets of a power strip) as accessories.
function homekit.find(name, room)
  check(name, "string", 1, "find")
  check(room, "string", 2, "find", true)
  local homes = app("homes")
  local service_match
  for _, home in ipairs(homes) do
    for _, given in ipairs(home.accessories) do
      if room == nil or same(given.room, room) then
        if same(given.name, name) then return accessory_object(home, given) end
        for i, service in ipairs(given.services) do
          if not service_match and same(service.name, name) then
            service_match = {home, given, i}
          end
        end
      end
    end
  end
  if service_match then
    return accessory_object(service_match[1], service_match[2]).services[service_match[3]]
  end
  return nil, "no accessory named '" .. name .. "'" .. (room and " in '" .. room .. "'" or "")
end

-- homekit.scenes([home])
function homekit.scenes(name)
  check(name, "string", 1, "scenes", true)
  local list = {}
  for _, home in ipairs(app("homes")) do
    if name == nil or same(home.name, name) then
      for _, scene in ipairs(home.scenes) do
        list[#list + 1] = {id = scene.id, name = scene.name, home = home.name}
      end
    end
  end
  return list
end

-- homekit.run_scene(name [, home])
function homekit.run_scene(name, home_name)
  check(name, "string", 1, "run_scene")
  check(home_name, "string", 2, "run_scene", true)
  for _, home in ipairs(app("homes")) do
    if home_name == nil or same(home.name, home_name) then
      for _, scene in ipairs(home.scenes) do
        if same(scene.name, name) then
          local answer = app("run_scene", {id = scene.id})
          if answer.failed then return nil, answer.failed end
          return true
        end
      end
    end
  end
  return nil, "no scene named '" .. name .. "'" .. (home_name and " in '" .. home_name .. "'" or "")
end

-- }======================================================

return homekit, core.dispatch, core.idle
