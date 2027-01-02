-- bluetooth.lua
-- The 'bluetooth' library: finds Bluetooth Low Energy devices, reads and
-- writes their values and hears the values they send. And has the iPhone act
-- as such a device (a peripheral) for others.
--
-- Bluetooth's own terms are kept: a device has services (heart rate,
-- battery), and a service has characteristics, which hold the values. These
-- are bytes; this file knows what those of some standard ones mean, and
-- scripts say it for the others with a format.
--
-- Without Bluetooth (refused, or off), and when a device does not answer,
-- functions return nil, a reason and a code.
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

-- What cannot be done is returned as nil, a reason and a code; see core.app
-- for the levels of errors.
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

-- The opposite, for a number: a string is sent as it is.
local function packed(format, factor)
  return function(value)
    if type(value) ~= "number" then return nil end
    return str.pack(format, (value * factor + 0.5) // 1 | 0)
  end
end

local function text(data) return (str.gsub(data, "\0+$", "")) end

local alerts = {[0] = "none", "mild", "high"}

-- Standard characteristics by UUID: the library's name, what turns bytes
-- into a value, what turns a value into bytes (nil if it cannot), and for
-- some what the value must be. The layouts are those of the Bluetooth SIG's
-- GATT Specification Supplement.
local standard = {
  ["2A19"] = {"battery_level", function(data) return (str.unpack("<I1", data)) end, packed("<I1", 1)},
  ["2A37"] = {"heart_rate", function(data)
    return (str.unpack(str.byte(data) & 1 == 0 and "<I1" or "<I2", data, 2))
  end, function(value)
    if type(value) ~= "number" then return nil end
    local rate = (value + 0.5) // 1 | 0
    if rate < 256 then return str.pack("<I1I1", 0, rate) end
    return str.pack("<I1I2", 1, rate)
  end},
  ["2A6E"] = {"temperature", scaled("<i2", 100), packed("<i2", 100)},
  ["2A6F"] = {"humidity", scaled("<I2", 100), packed("<I2", 100)},
  ["2A6D"] = {"pressure", scaled("<I4", 1000), packed("<I4", 1000)},  -- tenths of a pascal; hPa here
  ["2AFB"] = {"illuminance", scaled("<I3", 100), packed("<I3", 100)},
  ["2A1C"] = {"body_temperature", function(data)
    local flags, digits, exponent = str.unpack("<I1i3i1", data)
    local value = digits * 10.0 ^ exponent
    if flags & 1 == 1 then value = (value - 32) / 1.8 end
    return value
  end, function(value)
    if type(value) ~= "number" then return nil end
    return str.pack("<I1i3i1", 0, (value * 100 + 0.5) // 1 | 0, -2)
  end},
  ["2A9D"] = {"weight", function(data)
    local flags, value = str.unpack("<I1I2", data)
    if flags & 1 == 1 then return value * 0.01 * 0.45359237 end  -- pounds
    return value / 200
  end, packed("<xI2", 200)},
  ["2A63"] = {"cycling_power", function(data) return (str.unpack("<i2", data, 3)) end, packed("<xxi2", 1)},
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
  if known and known[3] and str.pack then
    local ok, data = pcall(known[3], value)
    if ok and data then return data end
    if known[4] then
      error("'" .. known[1] .. "' must be " .. known[4] .. ", not " .. tostring(value), level + 1)
    elseif not ok then
      error("'" .. known[1] .. "' cannot be " .. tostring(value), level + 1)
    end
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

-- What the iPhone offers, by the objects of bluetooth.advertise: lists of
-- the same, seen from the other side, with the 'format' of each.
local offers, offer_keys = setmetatable({}, {__mode = "k"}), setmetatable({}, {__mode = "k"})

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

local function name_of(record)
  local known = standard[record.uuid]
  return known and known[1] or record.uuid
end

-- The characteristic called 'name', which may start with a service, as in
-- "battery/battery_level". When several have the name, the first that can do
-- one of 'uses'.
local function record_named(level, device, name, uses, doing)
  local all = offers[device] or records[devices[device]]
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
    return core.fail("the device sent " .. #data .. " bytes that are not " ..
                     (format and "'" .. format .. "'" or "a " .. name_of(record)), "invalid_data")
  end
  return value
end

function methods:connect(timeout)
  local id = own(self, "connect")
  check_seconds(2, timeout)
  local answer, reason, code = core.app(2, "connect", {device = id, seconds = timeout})
  if not answer then return nil, reason, code end
  records[id] = answer.characteristics
  return true
end

-- device:disconnect(): disconnecting twice is fine.
function methods:disconnect()
  return core.act(1, "disconnect", {device = own(self, "disconnect")})
end

-- device:is_connected()
function methods:is_connected()
  return core.app(2, "connected", {device = own(self, "is_connected")}) == true
end

function methods:connected()
  error("device:connected is now device:is_connected", 2)
end

-- device:read_signal()
function methods:read_signal()
  local answer, reason, code = core.app(2, "signal", {device = own(self, "read_signal")})
  if not answer then return nil, reason, code end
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
  local answer, reason, code = core.app(2, record.readable and "read" or "next",
                                           {device = id, characteristic = record.id})
  if not answer then return nil, reason, code end
  return result(record, answer, format)
end

function methods:write(name, value, format)
  local id = own(self, "write")
  check_format(2, format)
  local record = record_named(2, self, name, {"writable"}, "cannot be written")
  local data = encoded(2, record, value, format)
  local answer, reason, code = core.app(2, "write", {device = id, characteristic = record.id, data = hex(data)})
  if not answer then return nil, reason, code end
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
  local answer, reason, code = core.app(2, "next", {
    device = id, characteristic = record.id, question = question.id, data = hex(data), seconds = options.timeout,
  })
  if not answer then return nil, reason, code end
  return result(record, answer, options.format)
end

function methods:on_value(name, on_event, format, value)
  local id = own(self, "on_value")
  local wanted = value
  check_format(2, format)
  local record = record_named(2, self, name, {"watchable"}, "does not send values (use device:read)")
  return core.listen(1, "watch", {device = id, characteristic = record.id}, function(event)
    local data = unhex(event.data)
    local value = decoded(record, data, format)
    if wanted ~= nil and value ~= wanted then return end
    on_event({device = self, name = name, value = value, data = data,
              timestamp = event.timestamp, elapsed = event.elapsed})
  end)
end

function methods:on_connection(on_event)
  local id = own(self, "on_connection")
  return core.listen(1, "on_connection", {device = id}, function(event)
    on_event({device = self, connected = event.connected, reason = event.reason, code = event.code,
              timestamp = event.timestamp, elapsed = event.elapsed})
  end)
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
  return core.app(1, "state")
end

-- bluetooth.authorize()
function bluetooth.authorize()
  return core.test(1, "authorize")
end

function bluetooth.devices(seconds, services)
  check_seconds(2, seconds, "seconds")
  local found, reason, code = core.app(2, "devices", {seconds = seconds, services = check_services(2, services)})
  if not found then return nil, reason, code end
  local list = {}
  for i, given in ipairs(found) do
    list[i] = device_object(given)
  end
  return list
end

-- The device; or nil, with a reason and a code if it is not just that there
-- is none.
local function find(level, name, options)
  options.name = name
  local given, reason, code = core.app(level + 1, "find", options)
  if code then return nil, reason, code end
  return given.id and device_object(given) or nil
end

function bluetooth.find(name, timeout, services)
  check_seconds(2, timeout)
  services = check_services(2, services)
  if name == nil and services == nil then
    error("bluetooth.find needs a 'name' or 'services'", 2)
  end
  return find(1, name, {seconds = timeout, services = services})
end

function bluetooth.connect(device, timeout, services)
  check_seconds(2, timeout)
  services = check_services(2, services)
  if devices[device or 0] == nil then
    if device == nil and services == nil then
      error("bluetooth.connect needs a 'device' or 'services'", 2)
    end
    local name, reason, code = device, nil, nil
    device, reason, code = find(2, name, {services = services, seconds = timeout})
    if code then return nil, reason, code end
    if not device then
      return core.fail(name and "no device named '" .. name .. "' was found" or "no device was found", "not_found")
    end
  end
  local id = devices[device]
  local answer, reason, code = core.app(2, "connect", {device = id, seconds = timeout})
  if not answer then return nil, reason, code end
  records[id] = answer.characteristics
  return device
end

function bluetooth.watch(on_event, options)
  options.services = check_services(2, options.services)
  return core.listen(1, "scan", options, function(given)
    on_event({device = device_object(given), timestamp = given.timestamp, elapsed = given.elapsed})
  end)
end

-- }======================================================


-- {======================================================
-- The iPhone as a device for others
-- =======================================================

local peripheral = {}
local peripheral_meta = {
  __index = peripheral, __name = "bluetooth.peripheral",
  __tostring = function(self) return "peripheral: " .. tostring(self.name) end,
}

local uart_write, uart_send = "6E400002-B5A3-F393-E0A9-E50E24DCCA9E", "6E400003-B5A3-F393-E0A9-E50E24DCCA9E"

-- For values that belong to no standard service. Battery level and the names
-- of maker and model are among them: iOS has those services to itself.
local own_service = "449D9A7C-D607-4BEC-ABA2-E60E75B9C0CF"

-- The UUIDs of values by name, and the services they usually are in.
local value_ids = {}
for id, known in pairs(standard) do value_ids[known[1]] = id end
local usual_service = {
  heart_rate = "180D", temperature = "181A", humidity = "181A", pressure = "181A", illuminance = "181A",
  body_temperature = "1809", weight = "181D", cycling_power = "1818", alert_level = "1802",
}

local fields = {name = "string", service = "string", format = "string", writable = "boolean"}
local longest = 512  -- bytes that a value can have

local function check_length(level, data, name)
  if #data > longest then
    error("'" .. name .. "' can have at most " .. longest .. " bytes, not " .. #data, level + 1)
  end
end

-- Adds to 'list' what the script wrote about one value.
local function add_offer(level, list, given, service)
  if type(given) ~= "table" then
    error("'values' must be a list of tables, such as {{\"temperature\", value = 21.5}}", level + 1)
  end
  local about = {}
  for key, value in pairs(given) do
    if key == 1 then
      if given.name ~= nil then error("one of the 'values' has two names", level + 1) end
      key = "name"
    end
    if key ~= "value" then
      local wanted = fields[key]
      if wanted == nil then
        error("one of the 'values' has an unknown field '" .. tostring(key) ..
              "' (it can have name, value, format, writable and service)", level + 1)
      elseif type(value) ~= wanted then
        error("'" .. key .. "' of one of the 'values' must be a " .. wanted .. ", not a " .. type(value), level + 1)
      end
    end
    about[key] = value
  end
  local name, format = about.name, about.format
  if name == nil then error("one of the 'values' has no name", level + 1) end
  check_format(level + 1, format)

  if name == "uart" then
    -- Others write to one and listen to the other.
    if about.value ~= nil then error("'uart' cannot start with a value (use peripheral:write)", level + 1) end
    local id = service_ids.uart
    list[#list + 1] = {id = id .. "/" .. uart_write, uuid = uart_write, service = id, name = name,
                       writable = true, stream = true, format = format, data = ""}
    list[#list + 1] = {id = id .. "/" .. uart_send, uuid = uart_send, service = id, name = name,
                       watchable = true, stream = true, format = format, data = ""}
    return
  end

  local id = about.service or service
  id = id and (service_ids[id] or plain_id(id)) or usual_service[name] or own_service
  local record = {uuid = value_ids[name] or plain_id(name), service = id, name = name, format = format,
                  readable = true, watchable = true, writable = about.writable}
  record.id = id .. "/" .. record.uuid
  record.data = about.value == nil and "" or encoded(level + 1, record, about.value, format)
  check_length(level + 1, record.data, name)
  for _, other in ipairs(list) do
    if other.id == record.id then
      error("'" .. name .. "' is twice in the 'values' (they need a different 'service')", level + 1)
    end
  end
  list[#list + 1] = record
end

function bluetooth.advertise(name, values, service)
  local list, sent = {}, {}
  for _, given in ipairs(values or {}) do add_offer(2, list, given, service) end
  for i, record in ipairs(list) do
    sent[i] = {id = record.id, uuid = record.uuid, service = record.service, name = record.name,
               readable = record.readable, writable = record.writable, watchable = record.watchable,
               stream = record.stream, data = hex(record.data)}
    record.data = nil
  end
  service = service and (service_ids[service] or plain_id(service)) or own_service
  local key, reason, code = core.app(2, "advertise", {name = name, main_service = service, values = sent})
  if not key then return nil, reason, code end
  local self = setmetatable({name = name}, peripheral_meta)
  offers[self], offer_keys[self] = list, key
  return self
end

local function own_offer(self, method)
  local key = offer_keys[self or 0]
  if key == nil then
    error("bad self to '" .. method .. "' (a peripheral expected; call it with a colon, as in peripheral:" ..
          method .. "())", 3)
  end
  return key
end

function peripheral:write(name, value)
  local key = own_offer(self, "write")
  local record = record_named(2, self, name, {"watchable"}, "cannot be written")
  local data = encoded(2, record, value, record.format)
  if not record.stream then check_length(2, data, name) end
  return core.act(1, "offer", {offer = key, characteristic = record.id, data = hex(data)})
end

function peripheral:read(name)
  local key = own_offer(self, "read")
  local record = record_named(2, self, name, {"readable", "writable"}, "cannot be read")
  local answer, reason, code = core.app(2, "offered", {offer = key, characteristic = record.id})
  if not answer then return nil, reason, code end
  local data = unhex(answer.data)
  local value = decoded(record, data, record.format)
  if value == nil and #data > 0 then
    return core.fail("'" .. name .. "' has " .. #data .. " bytes that do not fit it", "invalid_data")
  end
  return value
end

function peripheral:on_value(name, on_event, value)
  local key, wanted = own_offer(self, "on_value"), value
  local record = record_named(2, self, name, {"writable"},
                              "cannot be changed by others (advertise it with writable = true)")
  return core.listen(1, "on_written", {offer = key, characteristic = record.id}, function(event)
    local data = unhex(event.data)
    local value = decoded(record, data, record.format)
    if wanted ~= nil and value ~= wanted then return end
    on_event({peripheral = self, name = name, value = value, data = data, sender = event.sender,
              timestamp = event.timestamp, elapsed = event.elapsed})
  end)
end

function peripheral:on_subscription(on_event)
  local key = own_offer(self, "on_subscription")
  return core.listen(1, "on_subscription", {offer = key}, function(event)
    for _, record in ipairs(offers[self]) do
      if record.id == event.characteristic then
        on_event({peripheral = self, name = record.name, subscribed = event.subscribed, count = event.count // 1 | 0,
                  sender = event.sender, timestamp = event.timestamp, elapsed = event.elapsed})
      end
    end
  end)
end

-- peripheral:stop(): stopping twice is fine.
function peripheral:stop()
  return core.act(1, "stop_offer", {offer = own_offer(self, "stop")})
end

-- }======================================================

core.name_arguments(methods, "device")
core.name_arguments(peripheral, "peripheral")

return bluetooth, core.dispatch, core.idle
