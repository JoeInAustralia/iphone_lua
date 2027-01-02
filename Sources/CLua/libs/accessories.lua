-- accessories.lua
-- What 'homekit' and 'smart_home' share: accessories and their methods, and
-- looking through homes. The app gives both libraries the same answers,
-- whatever system is behind them (HomeControl.swift).
--
-- This file is compiled into the runtime (accessories_script.h, made by
-- Scripts/embed-lua.py). sensing.c has it ready as core.accessories, which
-- each of the two calls with its 'core' and its name. It returns a table of
-- functions that take the homes as the app gave them.

local core, service = ...

local type, next, pairs, ipairs, error, tostring, setmetatable =
      type, next, pairs, ipairs, error, tostring, setmetatable
local lower = type(string) == "table" and string.lower or function(s) return s end

-- The characteristics of accessories and services, by object:
--   {id, name, format, readable, writable, watchable, min, max, step, unit,
--    valid}
-- Kept out of the objects so that they print and encode cleanly.
local records = setmetatable({}, {__mode = "k"})

-- What HomeKit's numbers for some characteristics mean, from 0. These are the
-- enumerations in Apple's HomeKit documentation. Other systems send words.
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
  if record.words then return record.words end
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
local meta = {__index = methods, __name = service .. ".accessory"}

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
  if record.words then
    local names = {}
    for i, word in ipairs(record.words) do
      if word == value then return value end
      names[i] = quoted(word)
    end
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

-- Reads a characteristic: its value, or nil, a reason and a code.
local function read(record)
  local answer, reason, code = core.app(3, "read", {id = record.id, hub = record.hub})
  if code then return nil, reason, code end
  return decoded(record, answer.value)
end

-- Writes a value that has been encoded: true, or nil, a reason and a code.
local function write(record, value)
  local _, reason, code = core.app(3, "write", {id = record.id, hub = record.hub, format = record.format, value = value})
  if code then return nil, reason, code end
  return true
end

function methods:get(name)
  checked_object(self, "get")
  local record = record_named(self, name)
  if not record.readable then
    error("'" .. name .. "' of '" .. self.name .. "' cannot be read", 2)
  end
  local value, reason, code = read(record)
  if code then return nil, reason, code end
  return value
end

-- accessory:set({on = true, brightness = 40}): checks all the values before
-- it writes any. When one cannot be written it tries the others all the same.
function methods:set(...)
  checked_object(self, "set")
  local values, more = ...
  if type(values) ~= "table" or more ~= nil or next(values) == nil then
    error("accessory:set: takes its values by name: accessory:set({" ..
          (type(values) == "string" and values or "on") .. " = ...})", 2)
  end
  local list = {}
  for name, value in pairs(values) do
    if type(name) ~= "string" then
      error("accessory:set: every value needs a name, as in accessory:set({on = true})", 2)
    end
    local record = record_named(self, name)
    if not record.writable then
      error("'" .. name .. "' of '" .. self.name .. "' cannot be changed", 2)
    end
    local new, wrong = encoded(record, value)
    if wrong then
      error("'" .. name .. "' of '" .. self.name .. "' " .. wrong, 2)
    end
    list[#list + 1] = {record, new, name}
  end
  -- In the order of the accessory's own list, so that it is always the same;
  -- but turning off comes last, as a lamp given a brightness may light up.
  local place = {}
  for i, record in ipairs(records[self]) do place[record] = i end
  for _, item in ipairs(list) do
    if item[3] == "on" and item[2] == false then place[item[1]] = #records[self] + 1 end
  end
  for i = 2, #list do
    local item, j = list[i], i - 1
    while j > 0 and place[list[j][1]] > place[item[1]] do
      list[j + 1] = list[j]
      j = j - 1
    end
    list[j + 1] = item
  end
  local failed = {}
  for _, item in ipairs(list) do
    local _, reason, code = write(item[1], item[2])
    if code then failed[#failed + 1] = {item[3], reason, code} end
  end
  if #failed == 0 then return true end
  local code = failed[1][3]
  if #list == 1 then return nil, failed[1][2], code end
  local text = ""
  for i, item in ipairs(failed) do
    text = text .. (i > 1 and "; " or "") .. "'" .. item[1] .. "' was not changed: " .. item[2]
    if item[3] ~= code then code = "failed" end
  end
  return nil, text, code
end

function methods:has(name)
  checked_object(self, "has")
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

function methods:on_change(name, on_event, value)
  checked_object(self, "on_change")
  local record = record_named(self, name)
  if not record.watchable then
    error("'" .. name .. "' of '" .. self.name .. "' does not report its changes", 2)
  end
  local wanted = value
  if wanted ~= nil then
    local _, wrong = encoded(record, wanted)
    if wrong then error("'value' " .. wrong, 2) end
  end
  -- Presses have no state: each counts, even when it is like the last.
  local fields = {characteristic = record.id, hub = record.hub, momentary = name == "button_press",
                  writable = record.writable}
  return core.listen(1, "watch", fields, function(given)
    local value = decoded(record, given.value)
    if wanted ~= nil and value ~= wanted then return end
    on_event({
      accessory = self,
      name = name,
      value = value,
      previous = decoded(record, given.previous),
      timestamp = given.timestamp,
      elapsed = given.elapsed,
    })
  end)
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
  return turn(switch(self), true)
end

function methods:turn_off()
  checked_object(self, "turn_off")
  return turn(switch(self), false)
end

-- accessory:toggle(): returns whether it is now on.
function methods:toggle()
  checked_object(self, "toggle")
  local record = switch(self)
  local on, reason, code = read(record)
  if code then return nil, reason, code end
  local _
  _, reason, code = turn(record, not on)
  if code then return nil, reason, code end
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
    for _, record in ipairs(service.characteristics) do
      record.hub = home.hub
      all[#all + 1] = record
    end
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
    group = given.group,
    members = given.members,
  }, meta)
  records[object] = all
  return object
end

-- }======================================================


core.name_arguments(methods, "accessory")


-- {======================================================
-- Looking through homes
-- =======================================================

local find = {}

-- The accessories in a home of that name, a room, or with a part of a type.
function find.accessories(homes, name, room, type)
  local list = {}
  for _, home in ipairs(homes) do
    if name == nil or same(home.name, name) then
      for _, given in ipairs(home.accessories) do
        local matches = room == nil or same(given.room, room)
        if matches and type then
          matches = false
          for _, service in ipairs(given.services) do
            matches = matches or service.type == type
          end
        end
        if matches then list[#list + 1] = accessory_object(home, given) end
      end
    end
  end
  return list
end

-- An accessory; or a service, since the Home app shows some services (the
-- sockets of a power strip) as accessories. Nil when there is none.
function find.accessory(homes, name, room)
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
  return nil
end

function find.scenes(homes, name)
  local list = {}
  for _, home in ipairs(homes) do
    if name == nil or same(home.name, name) then
      for _, scene in ipairs(home.scenes) do
        list[#list + 1] = {id = scene.id, name = scene.name, home = home.name}
      end
    end
  end
  return list
end

-- Runs the first scene of that name: true, or nil, a reason and a code.
function find.run_scene(homes, name, home_name)
  for _, home in ipairs(homes) do
    if home_name == nil or same(home.name, home_name) then
      for _, scene in ipairs(home.scenes) do
        if same(scene.name, name) then
          local _, reason, code = core.app(3, "run_scene", {id = scene.id, hub = home.hub})
          if code then return nil, reason, code end
          return true
        end
      end
    end
  end
  return core.fail("no scene named '" .. name .. "'" .. (home_name and " in '" .. home_name .. "'" or ""),
                   "not_found")
end

-- }======================================================

return find
