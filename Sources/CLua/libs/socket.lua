-- socket.lua
-- The 'socket' library: TCP connections and UDP messages.
--
-- Compiled into the runtime like network.lua, which gives it 'core'. It
-- returns the library, its event dispatcher and its idle function.

local core = ...

local error = error

local socket = {}
local connection_methods, new_connection = core.class("connection")
local server_methods, new_server = core.class("tcpserver")
local udp_methods, new_udp = core.class("udp")


-- {======================================================
-- Connections
-- =======================================================

local function make_connection(found, options)
  local connection = new_connection(found.connection, {address = found.address, port = found.port}, options)
  core.own(connection, "connection").listens = options.on_data ~= nil or options.on_close ~= nil
  return connection
end

function socket.connect(host, port, options)
  core.check_port(2, port, 1)
  core.check_connecting(2, options.timeout)
  local found, reason, code = core.app(2, "connect", {
    host = host, port = port, tls = options.tls, trust = core.check_trust(2, options.trust),
    seconds = options.timeout, listens = options.on_data ~= nil or options.on_close ~= nil,
  })
  if not found then return nil, reason, code end
  return make_connection(found, options)
end

function connection_methods:send(data)
  local mine = core.own(self, "connection", "send")
  return core.act("send", {id = mine.id}, core.pack(2, data, "data"))
end

function connection_methods:receive(timeout)
  local mine = core.own(self, "connection", "receive")
  core.check_waits(2, mine, "receive")
  core.check_timeout(2, timeout)
  local ok, bytes, code = core.app(2, "receive", {id = mine.id, seconds = timeout})
  if not ok then return nil, bytes, code end
  return bytes
end

function connection_methods:read_line(timeout)
  local mine = core.own(self, "connection", "read_line")
  core.check_waits(2, mine, "read_line")
  core.check_timeout(2, timeout)
  local ok, bytes, code = core.app(2, "read", {id = mine.id, seconds = timeout})
  if not ok then return nil, bytes, code end
  return bytes or ""
end

function connection_methods:read(count, timeout)
  local mine = core.own(self, "connection", "read")
  core.check_waits(2, mine, "read")
  if not (count >= 1 and count <= 16777216) then
    error("'count' must be from 1 to 16777216, not " .. count, 2)
  end
  core.check_timeout(2, timeout)
  local ok, bytes, code = core.app(2, "read", {id = mine.id, seconds = timeout, count = count})
  if not ok then return nil, bytes, code end
  return bytes
end

function connection_methods:close()
  return core.close(self, "connection", "close")
end

-- }======================================================


-- {======================================================
-- Servers
-- =======================================================

function socket.listen(port, options)
  core.check_port(2, port, 0)
  local connections_listen = options.on_data ~= nil or options.on_close ~= nil
  local listens = connections_listen or options.on_connect ~= nil
  local found, reason, code = core.app(2, "listen", {
    port = port, listens = listens, connections_listen = connections_listen,
  })
  if not found then return nil, reason, code end
  local server = new_server(found.listener, {port = found.port}, options)
  core.own(server, "tcpserver").listens = listens
  return server
end

function server_methods:accept(timeout)
  local mine = core.own(self, "tcpserver", "accept")
  core.check_waits(2, mine, "accept")
  core.check_timeout(2, timeout)
  local found, reason, code = core.app(2, "receive", {id = mine.id, seconds = timeout})
  if not found then return nil, reason, code end
  return make_connection(found, {})
end

function server_methods:close()
  return core.close(self, "tcpserver", "close")
end

-- }======================================================


-- {======================================================
-- UDP
-- =======================================================

function socket.udp(options)
  local port = core.check_port(2, options.port or 0, 0)
  local found, reason, code = core.app(2, "udp", {port = port, listens = options.on_message ~= nil})
  if not found then return nil, reason, code end
  local udp = new_udp(found.socket, {port = found.port}, options)
  core.own(udp, "udp").listens = options.on_message ~= nil
  return udp
end

-- What arrived, as 'udp:receive' and 'on_message' give it.
local function make_message(udp, item, bytes)
  return core.timed({message = bytes or "", address = item.address, port = item.port, udp = udp}, item)
end

function udp_methods:send(message, host, port)
  local mine = core.own(self, "udp", "send")
  local bytes = core.pack(2, message, "message")
  core.check_port(2, port, 1)
  return core.act("send_to", {id = mine.id, host = host, port = port}, bytes)
end

function udp_methods:receive(timeout)
  local mine = core.own(self, "udp", "receive")
  core.check_waits(2, mine, "receive")
  core.check_timeout(2, timeout)
  local item, bytes, code = core.app(2, "receive", {id = mine.id, seconds = timeout})
  if not item then return nil, bytes, code end
  return make_message(self, item, bytes)
end

function udp_methods:close()
  return core.close(self, "udp", "close")
end

function socket.address()
  return core.app(1, "address")
end

-- }======================================================

core.name_arguments(connection_methods, "connection")
core.name_arguments(server_methods, "tcpserver")
core.name_arguments(udp_methods, "udp")

return socket, core.dispatcher{
  connect = function(_, mine, item)
    local connection = make_connection(item, mine.options)
    if mine.options.on_connect then mine.options.on_connect(connection) end
  end,
  data = function(connection, mine, item, bytes)
    if mine.options.on_data then mine.options.on_data(core.timed({data = bytes, connection = connection}, item)) end
  end,
  message = function(udp, mine, item, bytes)
    mine.options.on_message(make_message(udp, item, bytes))
  end,
  close = function(object, mine, item)
    if mine.options.on_close then
      mine.options.on_close(core.timed({connection = object, reason = item.problem, code = item.failure}, item))
    end
  end,
}, core.idle
