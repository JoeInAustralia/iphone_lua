-- mqtt.lua
-- The 'mqtt' library: messages through a broker, as home devices use.
--
-- Compiled into the runtime like network.lua, which gives it 'core'. It
-- returns the library, its event dispatcher and its idle function.

local core = ...

local type, ipairs, error = type, ipairs, error

local mqtt = {}
local methods, new = core.class("client")

-- mqtt.connect(address [, options])
function mqtt.connect(address, options)
  core.check(2, address, "string", 1, "connect")
  options = core.check_options(2, options, {
    username = "string", password = "string", client_id = "string", keep_alive = "number", will = "table",
    trust = "string", timeout = "number", on_close = "function",
  }, 2, "connect")
  core.check_timeout(2, options.timeout)
  if options.password and not options.username then
    error("option 'password' needs a 'username'", 2)
  end
  if options.keep_alive and not (options.keep_alive >= 2 and options.keep_alive <= 3600) then
    error("option 'keep_alive' must be from 2 to 3600 seconds, not " .. options.keep_alive, 2)
  end
  local will = options.will
  if will then
    if type(will.topic) ~= "string" then error("the will needs a 'topic'", 2) end
    will = {topic = will.topic, message = core.pack(2, will.message or "", 2, "connect"), retain = will.retain == true}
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

local function check_quality(level, options)
  if options.qos ~= nil and options.qos ~= 0 and options.qos ~= 1 then
    error("option 'qos' must be 0 or 1, not " .. options.qos, level + 1)
  end
end

-- client:publish(topic, message [, options])
function methods:publish(topic, message, options)
  local mine = core.own(self, "client", "publish")
  core.check(2, topic, "string", 1, "publish")
  local bytes = core.pack(2, message, 2, "publish")
  options = core.check_options(2, options, {qos = "number", retain = "boolean"}, 3, "publish")
  check_quality(2, options)
  local ok, problem = core.try(2, "publish", {
    id = mine.id, topic = topic, qos = options.qos, retain = options.retain,
  }, bytes)
  if not ok then return nil, problem end
  return true
end

-- client:subscribe(topic [, fn [, options]])
function methods:subscribe(topic, fn, options)
  local mine = core.own(self, "client", "subscribe")
  core.check(2, topic, "string", 1, "subscribe")
  core.check(2, fn, "function", 2, "subscribe", true)
  options = core.check_options(2, options, {qos = "number"}, 3, "subscribe")
  check_quality(2, options)
  if fn == nil and mine.listens then
    error("this client needs a function for the messages, as it has other functions", 2)
  elseif fn and mine.waits then
    error("this client's messages wait for client:receive, so they cannot go to a function", 2)
  end
  local before = mine.functions[topic]
  mine.functions[topic] = fn
  local ok, problem = core.try(2, "subscribe", {
    id = mine.id, topic = topic, qos = options.qos, listens = fn ~= nil,
  })
  if not ok then
    mine.functions[topic] = before
    return nil, problem
  end
  if fn then mine.listens = true else mine.waits = true end
  return true
end

-- client:unsubscribe(topic)
function methods:unsubscribe(topic)
  local mine = core.own(self, "client", "unsubscribe")
  core.check(2, topic, "string", 1, "unsubscribe")
  mine.functions[topic] = nil
  local ok, problem = core.try(2, "unsubscribe", {id = mine.id, topic = topic})
  if not ok then return nil, problem end
  return true
end

-- client:receive([seconds])
function methods:receive(seconds)
  local mine = core.own(self, "client", "receive")
  core.check_waits(2, mine, "receive")
  core.check_seconds(2, seconds, 1, "receive")
  local item, bytes = core.try(2, "receive", {id = mine.id, seconds = seconds})
  if not item then return nil, bytes end
  return bytes or "", item.topic, item.retained
end

-- client:close()
function methods:close()
  core.close(self, "client", "close")
end

return mqtt, core.dispatcher{
  message = function(_, mine, item, bytes)
    for _, filter in ipairs(item.filters) do
      local fn = mine.functions[filter]
      if fn then fn(bytes, item.topic, item.retained) end
    end
  end,
  close = function(client, mine, item)
    if mine.options.on_close then mine.options.on_close(client, item.problem) end
  end,
}, core.idle
