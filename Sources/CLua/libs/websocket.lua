-- websocket.lua
-- The 'websocket' library: connections to web servers that send by
-- themselves.
--
-- Compiled into the runtime like network.lua, which gives it 'core'. It
-- returns the library, its event dispatcher and its idle function.

local core = ...

local type, pairs, ipairs, error, tostring = type, pairs, ipairs, error, tostring

local websocket = {}
local methods, new = core.class("websocket")

function websocket.connect(url, options)
  core.check_connecting(2, options.timeout)
  local headers, protocols = {}, {}
  for name, value in pairs(options.headers or {}) do
    if type(name) ~= "string" or type(value) ~= "string" and type(value) ~= "number" then
      error("'headers' must map names to strings", 2)
    end
    headers[name] = tostring(value)
  end
  for i, name in ipairs(options.protocols or {}) do
    if type(name) ~= "string" then error("'protocols' must be a list of names", 2) end
    protocols[i] = name
  end
  local listens = options.on_message ~= nil or options.on_close ~= nil
  local found, reason, code = core.app(2, "connect", {
    url = url, headers = headers, protocols = protocols, trust = core.check_trust(2, options.trust),
    seconds = options.timeout, listens = listens,
  })
  if not found then return nil, reason, code end
  local object = new(found.websocket, {url = url, protocol = found.protocol}, options)
  core.own(object, "websocket").listens = listens
  return object
end

-- What arrived, as 'websocket:receive' and 'on_message' give it.
local function make_message(object, item, bytes)
  return core.timed({message = bytes or "", type = item.format, websocket = object}, item)
end

function methods:send(message, type)
  local mine = core.own(self, "websocket", "send")
  if type ~= nil and type ~= "text" and type ~= "binary" then
    error("'type' must be \"text\" or \"binary\", not '" .. type .. "'", 2)
  end
  local binary
  if type then binary = type == "binary" end
  return core.act("send", {id = mine.id, binary = binary}, core.pack(2, message, "message"))
end

function methods:receive(timeout)
  local mine = core.own(self, "websocket", "receive")
  core.check_waits(2, mine, "receive")
  core.check_timeout(2, timeout)
  local item, bytes, code = core.app(2, "receive", {id = mine.id, seconds = timeout})
  if not item then return nil, bytes, code end
  return make_message(self, item, bytes)
end

function methods:close()
  return core.close(self, "websocket", "close")
end

core.name_arguments(methods, "websocket")

return websocket, core.dispatcher{
  message = function(object, mine, item, bytes)
    if mine.options.on_message then mine.options.on_message(make_message(object, item, bytes)) end
  end,
  close = function(object, mine, item)
    if mine.options.on_close then
      local reason = item.reason ~= "" and item.reason or nil
      mine.options.on_close(core.timed({websocket = object, reason = item.problem or reason, code = item.failure,
                                        close_code = item.code}, item))
    end
  end,
}, core.idle
