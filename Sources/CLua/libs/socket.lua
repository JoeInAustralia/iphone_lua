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

-- socket.connect(host, port [, options])
function socket.connect(host, port, options)
  core.check(2, host, "string", 1, "connect")
  port = core.check_port(2, port, 2, "connect", 1)
  options = core.check_options(2, options, {
    tls = "boolean", trust = "string", timeout = "number", on_data = "function", on_close = "function",
  }, 3, "connect")
  core.check_timeout(2, options.timeout)
  local found, problem = core.try(2, "connect", {
    host = host, port = port, tls = options.tls, trust = core.check_trust(2, options.trust),
    seconds = options.timeout, listens = options.on_data ~= nil or options.on_close ~= nil,
  })
  if not found then return nil, problem end
  return make_connection(found, options)
end

-- connection:send(data)
function connection_methods:send(data)
  local mine = core.own(self, "connection", "send")
  local ok, problem = core.try(2, "send", {id = mine.id}, core.pack(2, data, 1, "send"))
  if not ok then return nil, problem end
  return true
end

-- connection:receive([seconds])
function connection_methods:receive(seconds)
  local mine = core.own(self, "connection", "receive")
  core.check_waits(2, mine, "receive")
  core.check_seconds(2, seconds, 1, "receive")
  local ok, bytes = core.try(2, "receive", {id = mine.id, seconds = seconds})
  if not ok then return nil, bytes end
  return bytes
end

-- connection:read_line([seconds])
function connection_methods:read_line(seconds)
  local mine = core.own(self, "connection", "read_line")
  core.check_waits(2, mine, "read_line")
  core.check_seconds(2, seconds, 1, "read_line")
  local ok, bytes = core.try(2, "read", {id = mine.id, seconds = seconds})
  if not ok then return nil, bytes end
  return bytes or ""
end

-- connection:read(count [, seconds])
function connection_methods:read(count, seconds)
  local mine = core.own(self, "connection", "read")
  core.check_waits(2, mine, "read")
  core.check(2, count, "number", 1, "read")
  if not (count >= 1 and count <= 16777216 and count // 1 == count) then
    error("the number of bytes must be a whole number from 1 to 16777216, not " .. count, 2)
  end
  core.check_seconds(2, seconds, 2, "read")
  local ok, bytes = core.try(2, "read", {id = mine.id, seconds = seconds, count = count // 1 | 0})
  if not ok then return nil, bytes end
  return bytes
end

-- connection:close()
function connection_methods:close()
  core.close(self, "connection", "close")
end

-- }======================================================


-- {======================================================
-- Servers
-- =======================================================

-- socket.listen(port [, options])
function socket.listen(port, options)
  port = core.check_port(2, port, 1, "listen", 0)
  options = core.check_options(2, options, {
    on_connect = "function", on_data = "function", on_close = "function",
  }, 2, "listen")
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

-- tcpserver:accept([seconds])
function server_methods:accept(seconds)
  local mine = core.own(self, "tcpserver", "accept")
  core.check_waits(2, mine, "accept")
  core.check_seconds(2, seconds, 1, "accept")
  local found, problem = core.try(2, "receive", {id = mine.id, seconds = seconds})
  if not found then return nil, problem end
  return make_connection(found, {})
end

-- tcpserver:close()
function server_methods:close()
  core.close(self, "tcpserver", "close")
end

-- }======================================================


-- {======================================================
-- UDP
-- =======================================================

-- socket.udp([options])
function socket.udp(options)
  options = core.check_options(2, options, {port = "number", on_message = "function"}, 1, "udp")
  local port = options.port and core.check_port(2, options.port, 1, "udp", 0) or 0
  local found, problem = core.try(2, "udp", {port = port, listens = options.on_message ~= nil})
  if not found then return nil, problem end
  local udp = new_udp(found.socket, {port = found.port}, options)
  core.own(udp, "udp").listens = options.on_message ~= nil
  return udp
end

-- udp:send(data, host, port)
function udp_methods:send(data, host, port)
  local mine = core.own(self, "udp", "send")
  local bytes = core.pack(2, data, 1, "send")
  core.check(2, host, "string", 2, "send")
  port = core.check_port(2, port, 3, "send", 1)
  local ok, problem = core.try(2, "send_to", {id = mine.id, host = host, port = port}, bytes)
  if not ok then return nil, problem end
  return true
end

-- udp:receive([seconds])
function udp_methods:receive(seconds)
  local mine = core.own(self, "udp", "receive")
  core.check_waits(2, mine, "receive")
  core.check_seconds(2, seconds, 1, "receive")
  local from, bytes = core.try(2, "receive", {id = mine.id, seconds = seconds})
  if not from then return nil, bytes end
  return bytes or "", from.address, from.port
end

-- udp:close()
function udp_methods:close()
  core.close(self, "udp", "close")
end

-- socket.address()
function socket.address()
  return (core.app(2, "address"))
end

-- }======================================================


return socket, core.dispatcher{
  connect = function(_, mine, item)
    local connection = make_connection(item, mine.options)
    if mine.options.on_connect then mine.options.on_connect(connection) end
  end,
  data = function(connection, mine, _, bytes)
    if mine.options.on_data then mine.options.on_data(bytes, connection) end
  end,
  message = function(udp, mine, item, bytes)
    mine.options.on_message(bytes, item.address, item.port, udp)
  end,
  close = function(object, mine, item)
    if mine.options.on_close then mine.options.on_close(object, item.problem) end
  end,
}, core.idle
