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
  local found, problem = core.try(2, "connect", {
    host = host, port = port, tls = options.tls, trust = core.check_trust(2, options.trust),
    seconds = options.timeout, listens = options.on_data ~= nil or options.on_close ~= nil,
  })
  if not found then return nil, problem end
  return make_connection(found, options)
end

function connection_methods:send(data)
  local mine = core.own(self, "connection", "send")
  local ok, problem = core.try(2, "send", {id = mine.id}, core.pack(2, data, "data"))
  if not ok then return nil, problem end
  return true
end

function connection_methods:receive(timeout)
  local mine = core.own(self, "connection", "receive")
  core.check_waits(2, mine, "receive")
  core.check_timeout(2, timeout)
  local ok, bytes = core.try(2, "receive", {id = mine.id, seconds = timeout})
  if not ok then return nil, bytes end
  return bytes
end

function connection_methods:read_line(timeout)
  local mine = core.own(self, "connection", "read_line")
  core.check_waits(2, mine, "read_line")
  core.check_timeout(2, timeout)
  local ok, bytes = core.try(2, "read", {id = mine.id, seconds = timeout})
  if not ok then return nil, bytes end
  return bytes or ""
end

function connection_methods:read(count, timeout)
  local mine = core.own(self, "connection", "read")
  core.check_waits(2, mine, "read")
  if not (count >= 1 and count <= 16777216) then
    error("'count' must be from 1 to 16777216, not " .. count, 2)
  end
  core.check_timeout(2, timeout)
  local ok, bytes = core.try(2, "read", {id = mine.id, seconds = timeout, count = count})
  if not ok then return nil, bytes end
  return bytes
end

function connection_methods:close()
  core.close(self, "connection", "close")
end

-- }======================================================


-- {======================================================
-- Servers
-- =======================================================

function socket.listen(port, options)
  core.check_port(2, port, 0)
  local connections_listen = options.on_data ~= nil or options.on_close ~= nil
  local listens = connections_listen or options.on_connect ~= nil
  local found, problem = core.try(2, "listen", {
    port = port, listens = listens, connections_listen = connections_listen,
  })
  if not found then return nil, problem end
  local server = new_server(found.listener, {port = found.port}, options)
  core.own(server, "tcpserver").listens = listens
  return server
end

function server_methods:accept(timeout)
  local mine = core.own(self, "tcpserver", "accept")
  core.check_waits(2, mine, "accept")
  core.check_timeout(2, timeout)
  local found, problem = core.try(2, "receive", {id = mine.id, seconds = timeout})
  if not found then return nil, problem end
  return make_connection(found, {})
end

function server_methods:close()
  core.close(self, "tcpserver", "close")
end

-- }======================================================


-- {======================================================
-- UDP
-- =======================================================

function socket.udp(options)
  local port = core.check_port(2, options.port or 0, 0)
  local found, problem = core.try(2, "udp", {port = port, listens = options.on_message ~= nil})
  if not found then return nil, problem end
  local udp = new_udp(found.socket, {port = found.port}, options)
  core.own(udp, "udp").listens = options.on_message ~= nil
  return udp
end

function udp_methods:send(data, host, port)
  local mine = core.own(self, "udp", "send")
  local bytes = core.pack(2, data, "data")
  core.check_port(2, port, 1)
  local ok, problem = core.try(2, "send_to", {id = mine.id, host = host, port = port}, bytes)
  if not ok then return nil, problem end
  return true
end

function udp_methods:receive(timeout)
  local mine = core.own(self, "udp", "receive")
  core.check_waits(2, mine, "receive")
  core.check_timeout(2, timeout)
  local from, bytes = core.try(2, "receive", {id = mine.id, seconds = timeout})
  if not from then return nil, bytes end
  return bytes or "", from.address, from.port
end

function udp_methods:close()
  core.close(self, "udp", "close")
end

function socket.address()
  return (core.app(2, "address"))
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
  data = function(connection, mine, _, bytes)
    if mine.options.on_data then mine.options.on_data({data = bytes, connection = connection}) end
  end,
  message = function(udp, mine, item, bytes)
    mine.options.on_message({data = bytes, address = item.address, port = item.port, udp = udp})
  end,
  close = function(object, mine, item)
    if mine.options.on_close then mine.options.on_close({connection = object, reason = item.problem}) end
  end,
}, core.idle
