-- mqtt.lua
-- The 'mqtt' library: messages through a broker, as home devices use.
--
-- Compiled into the runtime like network.lua, which gives it 'core'. It
-- returns the library, its event dispatcher and its idle function.

local core = ...

local type, ipairs, error = type, ipairs, error

local mqtt = {}
local methods, new = core.class("client")

function mqtt.connect(address, options)
  core.check_connecting(2, options.timeout)
  if options.password and not options.username then
    error("'password' needs a 'username'", 2)
  end
  if options.keep_alive and not (options.keep_alive >= 2 and options.keep_alive <= 3600) then
    error("'keep_alive' must be from 2 to 3600 seconds, not " .. options.keep_alive, 2)
  end
  local will = options.will
  if will then
    if type(will.topic) ~= "string" then error("'will' needs a 'topic'", 2) end
    will = {topic = will.topic, message = core.pack(2, will.message or "", "message"), retain = will.retain == true}
  end
  local found, problem = core.try(2, "connect", {
    address = address, username = options.username, password = options.password, client_id = options.client_id,
    keep_alive = options.keep_alive, will = will, trust = core.check_trust(2, options.trust),
    seconds = options.timeout, listens = options.on_close ~= nil,
  })
  if not found then return nil, problem end
  local client = new(found.client, {address = address}, options)
  local mine = core.own(client, "client")
  mine.listens = options.on_close ~= nil
  mine.functions = {}
  return client
end

local function check_quality(level, qos)
  if qos ~= nil and qos ~= 0 and qos ~= 1 then
    error("'qos' must be 0 or 1, not " .. qos, level + 1)
  end
end

function methods:publish(topic, message, retain, qos)
  local mine = core.own(self, "client", "publish")
  local bytes = core.pack(2, message, "message")
  check_quality(2, qos)
  local ok, problem = core.try(2, "publish", {
    id = mine.id, topic = topic, qos = qos, retain = retain,
  }, bytes)
  if not ok then return nil, problem end
  return true
end

function methods:subscribe(topic, on_message, qos)
  local mine = core.own(self, "client", "subscribe")
  check_quality(2, qos)
  if on_message == nil and mine.listens then
    error("this client needs an 'on_message', as it has other functions", 2)
  elseif on_message and mine.waits then
    error("this client's messages wait for client:receive, so they cannot go to a function", 2)
  end
  local before = mine.functions[topic]
  mine.functions[topic] = on_message
  local ok, problem = core.try(2, "subscribe", {
    id = mine.id, topic = topic, qos = qos, listens = on_message ~= nil,
  })
  if not ok then
    mine.functions[topic] = before
    return nil, problem
  end
  if on_message then mine.listens = true else mine.waits = true end
  return true
end

function methods:unsubscribe(topic)
  local mine = core.own(self, "client", "unsubscribe")
  mine.functions[topic] = nil
  local ok, problem = core.try(2, "unsubscribe", {id = mine.id, topic = topic})
  if not ok then return nil, problem end
  return true
end

function methods:receive(timeout)
  local mine = core.own(self, "client", "receive")
  core.check_waits(2, mine, "receive")
  core.check_timeout(2, timeout)
  local item, bytes = core.try(2, "receive", {id = mine.id, seconds = timeout})
  if not item then return nil, bytes end
  return bytes or "", item.topic, item.retained
end

function methods:close()
  core.close(self, "client", "close")
end

core.name_arguments(methods, "client")

return mqtt, core.dispatcher{
  message = function(_, mine, item, bytes)
    for _, filter in ipairs(item.filters) do
      local fn = mine.functions[filter]
      if fn then fn({message = bytes, topic = item.topic, retained = item.retained}) end
    end
  end,
  close = function(client, mine, item)
    if mine.options.on_close then mine.options.on_close({client = client, reason = item.problem}) end
  end,
}, core.idle
