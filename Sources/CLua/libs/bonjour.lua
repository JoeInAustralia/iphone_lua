-- bonjour.lua
-- The 'bonjour' library: the devices and programs on the network that
-- announce themselves, and announcing something oneself.
--
-- Compiled into the runtime like network.lua, which gives it 'core'. It
-- returns the library, its event dispatcher and its idle function.

local core = ...

local pairs, error, type_of, tostring = pairs, error, type, tostring

local bonjour = {}
local service_methods, new_service = core.class("service")
local listener_methods, new_listener = core.class("listener")

function bonjour.services(type, seconds)
  if seconds and not (seconds >= 0 and seconds <= 3600) then
    error("'seconds' must be from 0 to 3600, not " .. seconds, 2)
  end
  local found, reason, code = core.app(2, "find", {type = type, seconds = seconds or 2})
  if not found then return nil, reason, code end
  return found.services
end

function bonjour.watch(type, on_event)
  local found, reason, code = core.app(2, "watch", {type = type, listens = true})
  if not found then return nil, reason, code end
  return new_listener(found.service, {name = type}, {on_event = on_event})
end

function bonjour.advertise(name, type, port, details)
  if name == "" or #name > 63 then error("'name' must have 1 to 63 bytes", 2) end
  core.check_port(2, port, 1)
  local copy = {}
  for key, value in pairs(details or {}) do
    if type_of(key) ~= "string" or type_of(value) == "table" or type_of(value) == "function" then
      error("'details' must map names to strings", 2)
    end
    copy[key] = tostring(value)
    if key == "" or #key + #copy[key] > 254 then
      error("the detail '" .. key .. "' is too long: at most 254 bytes with its name", 2)
    end
  end
  local found, reason, code = core.app(2, "advertise", {name = name, type = type, port = port, details = copy})
  if not found then return nil, reason, code end
  return new_service(found.service, {name = name}, {})
end

function bonjour.types()
  return core.app(1, "types")
end

function service_methods:stop()
  return core.close(self, "service", "stop")
end

function listener_methods:stop()
  return core.close(self, "listener", "stop")
end

return bonjour, core.dispatcher{
  services = function(_, mine, item) mine.options.on_event(item.services) end,
  problem = function(_, _, item) error(item.problem, 0) end,
}, core.idle
