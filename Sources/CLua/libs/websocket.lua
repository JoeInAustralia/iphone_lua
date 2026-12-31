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
  local found, problem = core.try(2, "connect", {
    url = url, headers = headers, protocols = protocols, trust = core.check_trust(2, options.trust),
    seconds = options.timeout, listens = listens,
  })
  if not found then return nil, problem end
  local object = new(found.websocket, {url = url, protocol = found.protocol}, options)
  core.own(object, "websocket").listens = listens
  return object
end

function methods:send(message, kind)
  local mine = core.own(self, "websocket", "send")
  if kind ~= nil and kind ~= "text" and kind ~= "binary" then
    error("'kind' must be \"text\" or \"binary\", not '" .. kind .. "'", 2)
  end
  local binary
  if kind then binary = kind == "binary" end
  local ok, problem = core.try(2, "send", {id = mine.id, binary = binary}, core.pack(2, message, "message"))
  if not ok then return nil, problem end
  return true
end

function methods:receive(timeout)
  local mine = core.own(self, "websocket", "receive")
  core.check_waits(2, mine, "receive")
  core.check_timeout(2, timeout)
  local item, bytes = core.try(2, "receive", {id = mine.id, seconds = timeout})
  if not item then return nil, bytes end
  return bytes or "", item.format
end

function methods:close()
  core.close(self, "websocket", "close")
end

core.name_arguments(methods, "websocket")

return websocket, core.dispatcher{
  message = function(object, mine, item, bytes)
    if mine.options.on_message then mine.options.on_message({message = bytes, websocket = object, kind = item.format}) end
  end,
  close = function(object, mine, item)
    if mine.options.on_close then
      local reason = item.reason ~= "" and item.reason or nil
      mine.options.on_close({websocket = object, reason = item.problem or reason, code = item.code})
    end
  end,
}, core.idle
