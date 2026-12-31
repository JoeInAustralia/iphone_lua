-- bluetooth.lua
-- The 'bluetooth' library: finds Bluetooth Low Energy devices, reads and
-- writes their values and hears the values they send.
--
-- Bluetooth's own terms are kept: a device has services (heart rate,
-- battery), and a service has characteristics, which hold the values. These
-- are bytes; this file knows what those of some standard ones mean, and
-- scripts say it for the others with a format.
--
-- Errors: without Bluetooth (refused, or off) functions raise. A device that
-- does not answer is an ordinary event, so what needs it returns nil and a
-- message.
--
-- This file is compiled into the runtime (bluetooth_script.h, made by
-- Scripts/embed-lua.py) and runs once per Lua state, with the same
-- arguments and results as sensors.lua, and then:
--   ui            (not used)
--   loaded        the open libraries by name
--   hex, unhex    bytes as hexadecimal digits, and back

local core, _, _, _, loaded, hex, unhex = ...

local type, pairs, ipairs, error, pcall, tostring, setmetatable =
      type, pairs, ipairs, error, pcall, tostring, setmetatable

-- Without these, values are plain bytes. Kept now in case the script changes
-- the libraries.
local str = {}
for name, fn in pairs(loaded.string or {}) do str[name] = fn end
local unpack = loaded.table and loaded.table.unpack

-- Calls are in parentheses where they return, so that they are not tail
-- calls: errors count the levels to the line of the script.
local bluetooth = {}


-- {======================================================
-- What bytes mean
-- =======================================================

-- Names for the usual kinds of number. Bluetooth sends the low byte first.
local formats = {
  uint8 = "<I1", int8 = "<i1", uint16 = "<I2", int16 = "<i2", uint24 = "<I3", int24 = "<i3",
  uint32 = "<I4", int32 = "<i4", float = "<f", double = "<d",
}

local function scaled(format, divisor)
  return function(data) return str.unpack(format, data) / divisor end
end

local function text(data) return (str.gsub(data, "\0+$", "")) end

local alerts = {[0] = "none", "mild", "high"}

-- Standard characteristics by UUID: the library's name, what turns bytes
-- into a value, and what turns a value into bytes. The layouts are those of
-- the Bluetooth SIG's GATT Specification Supplement.
local standard = {
  ["2A19"] = {"battery_level", function(data) return (str.unpack("<I1", data)) end},
  ["2A37"] = {"heart_rate", function(data)
    return (str.unpack(str.byte(data) & 1 == 0 and "<I1" or "<I2", data, 2))
  end},
  ["2A6E"] = {"temperature", scaled("<i2", 100)},
  ["2A6F"] = {"humidity", scaled("<I2", 100)},
  ["2A6D"] = {"pressure", scaled("<I4", 1000)},  -- tenths of a pascal; hPa here
  ["2AFB"] = {"illuminance", scaled("<I3", 100)},
  ["2A1C"] = {"body_temperature", function(data)
    local flags, digits, exponent = str.unpack("<I1i3i1", data)
    local value = digits * 10.0 ^ exponent
    if flags & 1 == 1 then value = (value - 32) / 1.8 end
    return value
  end},
  ["2A9D"] = {"weight", function(data)
    local flags, value = str.unpack("<I1I2", data)
    if flags & 1 == 1 then return value * 0.01 * 0.45359237 end  -- pounds
    return value / 200
  end},
  ["2A63"] = {"cycling_power", function(data) return (str.unpack("<i2", data, 3)) end},
  ["2A06"] = {"alert_level", function(data) return alerts[str.byte(data)] end, function(value)
    for number = 0, #alerts do
      if alerts[number] == value then return str.char(number) end
    end
  end, "\"none\", \"mild\" or \"high\""},
  ["2A29"] = {"manufacturer_name", text},
  ["2A24"] = {"model_number", text},
  ["2A25"] = {"serial_number", text},
  ["2A26"] = {"firmware_revision", text},
  ["2A27"] = {"hardware_revision", text},
  ["2A28"] = {"software_revision", text},
  -- Nordic's serial line, which many boards have. One is for each way, but
  -- boards do not agree on which: what they can do tells.
  ["6E400002-B5A3-F393-E0A9-E50E24DCCA9E"] = {"uart", function(data) return data end},
  ["6E400003-B5A3-F393-E0A9-E50E24DCCA9E"] = {"uart", function(data) return data end},
}

local services = {
  ["1802"] = "immediate_alert", ["1803"] = "link_loss", ["1804"] = "tx_power",
  ["1809"] = "health_thermometer", ["180A"] = "device_information", ["180D"] = "heart_rate",
  ["180F"] = "battery", ["1810"] = "blood_pressure", ["1812"] = "human_interface_device",
  ["1814"] = "running_speed", ["1816"] = "cycling_speed", ["1818"] = "cycling_power",
  ["181A"] = "environmental_sensing", ["181D"] = "weight_scale", ["1826"] = "fitness_machine",
  ["6E400001-B5A3-F393-E0A9-E50E24DCCA9E"] = "uart",
}
local service_ids = {}
for id, name in pairs(services) do service_ids[name] = id end

local function service_name(id) return services[id] or id end

-- A UUID as the app writes it: capitals, and four digits when it is one of
-- the standard ones.
local function plain_id(id)
  if not str.upper then return id end
  id = str.upper(id)
  return str.match(id, "^0000(%x%x%x%x)%-0000%-1000%-8000%-00805F9B34FB$") or id
end

-- The string.pack format for the name of a format, or nil for "bytes" and
-- "text".
local function pack_format(level, format)
  if format == "bytes" or format == "text" then return nil end
  if not str.unpack then error("formats need the 'string' library", level + 1) end
  local layout = formats[format] or format
  -- Without data every good format fails too, but for another reason.
  local ok, message = pcall(str.unpack, layout, "")
  if layout == "" or not ok and not str.find(message, "too short", 1, true)
     and not str.find(message, "unfinished", 1, true) then
    error("there is no format '" .. format .. "' (use \"bytes\", \"text\", a kind of number such as " ..
          "\"uint8\" or \"int16\", or a format of string.unpack)", level + 1)
  end
  return layout
end

-- The value of the bytes; nil when they do not fit the format.
local function decoded(record, data, format)
  if format == nil then
    local known = standard[record.uuid]
    if not known or not str.unpack then return data end
    local ok, value = pcall(known[2], data)
    if ok then return value end
    return nil
  end
  if format == "bytes" then return data end
  if format == "text" then return str.gsub and text(data) or data end
  local values = {pcall(str.unpack, formats[format] or format, data)}
  if not values[1] then return nil end
  -- After the values comes the place where the next would start.
  if #values <= 3 then return values[2] end
  local list = {}
  for i = 2, #values - 1 do list[i - 1] = values[i] end
  return list
end

-- The bytes for a value, raising an error at the script's line.
local function encoded(level, record, value, format)
  local layout = format and pack_format(level + 1, format)
  if layout then
    local ok, data
    if type(value) == "table" and unpack then
      ok, data = pcall(str.pack, layout, unpack(value))
    else
      ok, data = pcall(str.pack, layout, value)
    end
    if not ok then
      error("this value cannot be sent as '" .. format .. "': " ..
            (str.match(data, "%((.-)%)$") or data), level + 1)
    end
    return data
  end
  local known = not format and standard[record.uuid]
  if known and known[3] and str.char then
    local data = known[3](value)
    if data then return data end
    error("'" .. known[1] .. "' must be " .. known[4] .. ", not " .. tostring(value), level + 1)
  end
  if type(value) ~= "string" then
    error("a " .. type(value) .. " needs a format to be sent, such as \"uint8\"", level + 1)
  end
  return value
end

-- }======================================================


-- {======================================================
-- Devices
-- =======================================================

local methods = {}
local meta = {
  __index = methods, __name = "bluetooth.device",
  __tostring = function(self) return "device: " .. tostring(self.name or self.id) end,
}

-- The devices made, and the characteristics of those that have been
-- connected, by ID: {id, uuid, service, readable, writable, watchable}.
local devices = setmetatable({}, {__mode = "k"})
local records = {}

local function device_object(given)
  local device = setmetatable({
    id = given.id,
    name = given.name,
    signal = given.signal and given.signal // 1 | 0,
    services = {},
    connectable = given.connectable,
    manufacturer = given.manufacturer and unhex(given.manufacturer),
    service_data = {},
  }, meta)
  for i, id in ipairs(given.services or {}) do device.services[i] = service_name(id) end
  for id, data in pairs(given.service_data or {}) do device.service_data[service_name(id)] = unhex(data) end
  devices[device] = given.id
  return device
end

local function own(self, method)
  local id = devices[self]
  if id == nil then
    error("bad self to '" .. method .. "' (a device expected; call it with a colon, as in device:" ..
          method .. "())", 3)
  end
  return id
end

local function called(device) return "'" .. tostring(device.name or device.id) .. "'" end

-- Calls the app about a device: its answer, or nil and a message.
local function ask_app(level, call, fields)
  local answer = core.app(level + 1, call, fields)
  if answer.failed then return nil, answer.failed end
  return answer
end

local function name_of(record)
  local known = standard[record.uuid]
  return known and known[1] or record.uuid
end

-- The characteristic called 'name', which may start with a service, as in
-- "battery/battery_level". When several have the name, the first that can do
-- one of 'uses'.
local function record_named(level, device, name, uses, doing)
  local all = records[devices[device]]
  if all == nil then
    error(called(device) .. " has not been connected (call its connect method first)", level + 1)
  end
  local service, wanted
  if str.match then service, wanted = str.match(name, "^(.-)/(.+)$") end
  wanted = wanted or name
  local id, service_id = plain_id(wanted), service and (service_ids[service] or plain_id(service))
  local found
  for _, record in ipairs(all) do
    if (name_of(record) == wanted or record.uuid == id) and (service == nil or record.service == service_id) then
      for _, use in ipairs(uses) do
        if record[use] then return record end
      end
      found = found or record
    end
  end
  if found then error("'" .. name .. "' of " .. called(device) .. " " .. doing, level + 1) end
  local names, seen = "", {}
  for _, record in ipairs(all) do
    local other = name_of(record)
    if not seen[other] then
      seen[other] = true
      names = names .. (names == "" and "" or ", ") .. other
    end
  end
  error(called(device) .. " has no '" .. name .. "'" ..
        (names ~= "" and " (it has: " .. names .. ")" or ""), level + 1)
end

local function check_format(level, format)
  if format then pack_format(level + 1, format) end
end

local function check_seconds(level, seconds, name)
  core.check_range(level + 1, seconds, 0, 3600, name or "timeout")
end

-- What a script gets for the bytes of an answer.
local function result(record, answer, format)
  local data = unhex(answer.data)
  local value = decoded(record, data, format)
  if value == nil then
    return nil, "the device sent " .. #data .. " bytes that are not " ..
      (format and "'" .. format .. "'" or "a " .. name_of(record))
  end
  return value
end

function methods:connect(timeout)
  local id = own(self, "connect")
  check_seconds(2, timeout)
  local answer, message = ask_app(2, "connect", {device = id, seconds = timeout})
  if not answer then return nil, message end
  records[id] = answer.characteristics
  return true
end

-- device:disconnect(): disconnecting twice is fine.
function methods:disconnect()
  core.app(2, "disconnect", {device = own(self, "disconnect")})
end

-- device:connected()
function methods:connected()
  return core.app(2, "connected", {device = own(self, "connected")}) == true
end

-- device:read_signal()
function methods:read_signal()
  local answer, message = ask_app(2, "signal", {device = own(self, "read_signal")})
  if not answer then return nil, message end
  self.signal = answer.signal
  return answer.signal
end

-- device:characteristics()
function methods:characteristics()
  local id = own(self, "characteristics")
  if records[id] == nil then
    error(called(self) .. " has not been connected (call its connect method first)", 2)
  end
  local list = {}
  for i, record in ipairs(records[id]) do
    list[i] = {
      name = name_of(record), uuid = record.uuid, service = service_name(record.service),
      readable = record.readable, writable = record.writable, watchable = record.watchable,
    }
  end
  return list
end

function methods:read(name, format)
  local id = own(self, "read")
  check_format(2, format)
  local record = record_named(2, self, name, {"readable", "watchable"}, "cannot be read")
  -- Some values are only sent, such as a heart rate: waits for the next.
  local answer, message = ask_app(2, record.readable and "read" or "next",
                                  {device = id, characteristic = record.id})
  if not answer then return nil, message end
  local value, wrong = result(record, answer, format)
  if value == nil then return nil, wrong end
  return value
end

function methods:write(name, value, format)
  local id = own(self, "write")
  check_format(2, format)
  local record = record_named(2, self, name, {"writable"}, "cannot be written")
  local data = encoded(2, record, value, format)
  local answer, message = ask_app(2, "write", {device = id, characteristic = record.id, data = hex(data)})
  if not answer then return nil, message end
  return true
end

function methods:ask(name, value, options)
  local id = own(self, "ask")
  check_seconds(2, options.timeout)
  check_format(2, options.format)
  local question = record_named(2, self, name, {"writable"}, "cannot be written")
  local record = record_named(2, self, options.answer or name, {"watchable"},
                              "does not send values (name the one that does with 'answer')")
  local data = encoded(2, question, value, options.format)
  local answer, message = ask_app(2, "next", {
    device = id, characteristic = record.id, question = question.id, data = hex(data), seconds = options.timeout,
  })
  if not answer then return nil, message end
  local reply, wrong = result(record, answer, options.format)
  if reply == nil then return nil, wrong end
  return reply
end

function methods:on_value(name, on_event, format, value)
  local id = own(self, "on_value")
  local wanted = value
  check_format(2, format)
  local record = record_named(2, self, name, {"watchable"}, "does not send values (use device:read)")
  local listener, answer = core.listen(2, "watch", {device = id, characteristic = record.id}, function(event)
    local data = unhex(event.data)
    local value = decoded(record, data, format)
    if wanted ~= nil and value ~= wanted then return end
    on_event({device = self.name, name = name, value = value, data = data, time = event.time})
  end)
  if answer.failed then
    listener:stop()
    return nil, answer.failed
  end
  return listener
end

function methods:on_connection(on_event)
  local id = own(self, "on_connection")
  local listener, answer = core.listen(2, "on_connection", {device = id}, function(event)
    on_event({device = self.name, connected = event.connected, reason = event.reason, time = event.time})
  end)
  if answer.failed then
    listener:stop()
    return nil, answer.failed
  end
  return listener
end

-- }======================================================


-- {======================================================
-- Finding devices
-- =======================================================

-- The UUIDs for a list of services.
local function check_services(level, given)
  if given == nil then return nil end
  local ids = {}
  for i, service in ipairs(given) do
    if type(service) ~= "string" then
      error("'services' must be a list of strings, such as {\"heart_rate\"}", level + 1)
    end
    ids[i] = service_ids[service] or plain_id(service)
  end
  if #ids == 0 then return nil end  -- any
  return ids
end

-- bluetooth.state()
function bluetooth.state()
  return (core.app(2, "state"))
end

-- bluetooth.authorize()
function bluetooth.authorize()
  return core.app(2, "authorize") == true
end

function bluetooth.devices(seconds, services)
  check_seconds(2, seconds, "seconds")
  local list = {}
  for i, given in ipairs(core.app(2, "devices", {seconds = seconds, services = check_services(2, services)})) do
    list[i] = device_object(given)
  end
  return list
end

local function find(level, name, options)
  options.name = name
  local given = core.app(level + 1, "find", options)
  if given.id then return device_object(given) end
  return nil, name and "no device named '" .. name .. "' was found" or "no device was found"
end

function bluetooth.find(name, timeout, services)
  check_seconds(2, timeout)
  services = check_services(2, services)
  if name == nil and services == nil then
    error("bluetooth.find needs a 'name' or 'services'", 2)
  end
  local device, message = find(2, name, {seconds = timeout, services = services})
  return device, message
end

function bluetooth.connect(device, timeout, services)
  check_seconds(2, timeout)
  services = check_services(2, services)
  if devices[device or 0] == nil then
    if device == nil and services == nil then
      error("bluetooth.connect needs a 'device' or 'services'", 2)
    end
    local message
    device, message = find(2, device, {services = services, seconds = timeout})
    if not device then return nil, message end
  end
  local id = devices[device]
  local answer, message = ask_app(2, "connect", {device = id, seconds = timeout})
  if not answer then return nil, message end
  records[id] = answer.characteristics
  return device
end

function bluetooth.watch(on_event, options)
  options.services = check_services(2, options.services)
  return (core.listen(2, "scan", options, function(given)
    local device = device_object(given)
    device.time = given.time
    on_event(device)
  end))
end

-- }======================================================

core.name_arguments(methods, "device")

return bluetooth, core.dispatch, core.idle
