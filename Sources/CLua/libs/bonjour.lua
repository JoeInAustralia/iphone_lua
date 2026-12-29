-- bonjour.lua
-- The 'bonjour' library: the devices and programs on the network that
-- announce themselves, and announcing something oneself.
--
-- Compiled into the runtime like network.lua, which gives it 'core'. It
-- returns the library, its event dispatcher and its idle function.

local core = ...

local pairs, error, type, tostring = pairs, error, type, tostring

local bonjour = {}
local service_methods, new_service = core.class("service")
local listener_methods, new_listener = core.class("listener")

-- bonjour.find(type [, seconds])
function bonjour.find(kind, seconds)
  core.check(2, kind, "string", 1, "find")
  core.check_seconds(2, seconds, 2, "find")
  local found, problem = core.try(2, "find", {type = kind, seconds = seconds or 2})
  if not found then return nil, problem end
  return found.services
end

-- bonjour.watch(type, fn)
function bonjour.watch(kind, fn)
  core.check(2, kind, "string", 1, "watch")
  core.check(2, fn, "function", 2, "watch")
  local found, problem = core.try(2, "watch", {type = kind, listens = true})
  if not found then return nil, problem end
  return new_listener(found.service, {name = kind}, {fn = fn})
end

-- bonjour.advertise(name, type, port [, details])
function bonjour.advertise(name, kind, port, details)
  core.check(2, name, "string", 1, "advertise")
  if name == "" or #name > 63 then error("the name must have 1 to 63 bytes", 2) end
  core.check(2, kind, "string", 2, "advertise")
  port = core.check_port(2, port, 3, "advertise", 1)
  core.check(2, details, "table", 4, "advertise", true)
  local copy = {}
  for key, value in pairs(details or {}) do
    if type(key) ~= "string" or type(value) == "table" or type(value) == "function" then
      error("the details must map names to strings", 2)
    end
    copy[key] = tostring(value)
    if key == "" or #key + #copy[key] > 254 then
      error("the detail '" .. key .. "' is too long: at most 254 bytes with its name", 2)
    end
  end
  local found, problem = core.try(2, "advertise", {name = name, type = kind, port = port, details = copy})
  if not found then return nil, problem end
  return new_service(found.service, {name = name}, {})
end

-- bonjour.types()
function bonjour.types()
  return (core.app(2, "types"))
end

-- service:stop()
function service_methods:stop()
  core.close(self, "service", "stop")
end

-- listener:stop()
function listener_methods:stop()
  core.close(self, "listener", "stop")
end

return bonjour, core.dispatcher{
  services = function(_, mine, item) mine.options.fn(item.services) end,
  problem = function(_, _, item) error(item.problem, 0) end,
}, core.idle
