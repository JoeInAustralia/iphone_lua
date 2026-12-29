-- webserver.lua
-- The 'webserver' library: web pages that a script makes, for the browsers
-- and devices on the same network.
--
-- Compiled into the runtime like network.lua, which gives it 'core', and
-- gets the functions that decode JSON and resolve paths. It returns the
-- library, its event dispatcher and its idle function.

local core, decode, resolve = ...

local type, pairs, error, pcall, tostring, setmetatable =
      type, pairs, error, pcall, tostring, setmetatable

local webserver = {}
local methods, new = core.class("server")

-- webserver.start(port, on_request)
function webserver.start(port, on_request)
  port = core.check_port(2, port, 1, "start", 0)
  core.check(2, on_request, "function", 2, "start")
  local found, problem = core.try(2, "start", {port = port, listens = true})
  if not found then return nil, problem end
  return new(found.server, {port = found.port, url = found.url}, {on_request = on_request})
end

-- server:close()
function methods:close()
  core.close(self, "server", "close")
end


-- {======================================================
-- Requests and answers
-- =======================================================

local request_meta = {__index = {}, __name = "webserver.request"}

-- request:json(): the body, decoded, or nil and a message
function request_meta.__index:json()
  if type(self) ~= "table" or type(self.body) ~= "string" then
    error("bad self to 'json' (a request expected; call it with a colon, as in request:json())", 2)
  end
  local ok, value = pcall(decode, self.body)
  if not ok then return nil, value end
  return value
end

local allowed = {status = "number", headers = "table", type = "string", file = "string", redirect = "string"}

-- Turns what the script's function returned into the app's words.
local function answer(reply)
  if reply == nil or reply == false then return {status = 404, empty = true} end
  if type(reply) ~= "table" then return {status = 200}, core.pack(1, reply, 1, "on_request") end
  local fields = {status = reply.status or 200, headers = {}}
  for key, value in pairs(reply) do
    if key ~= "body" then
      local expected = allowed[key]
      if expected == nil then
        error("the answer has a field '" .. tostring(key) ..
              "', which is none of status, headers, type, body, file and redirect; to send a table as JSON, return {body = the table}", 0)
      elseif type(value) ~= expected then
        error("the answer's '" .. key .. "' must be a " .. expected .. ", not " .. type(value), 0)
      end
    end
  end
  if not (fields.status >= 200 and fields.status <= 599 and fields.status // 1 == fields.status) then
    error("the answer's 'status' must be from 200 to 599, not " .. fields.status, 0)
  end
  for name, value in pairs(reply.headers or {}) do
    if type(name) ~= "string" or type(value) ~= "string" and type(value) ~= "number" then
      error("the answer's headers must map names to strings", 0)
    end
    fields.headers[name] = tostring(value)
  end
  if reply.type then fields.headers["Content-Type"] = reply.type end
  if reply.redirect then
    fields.status = reply.status or 303
    fields.headers.Location = reply.redirect
  end
  if reply.file then
    local path, problem = resolve(reply.file)
    if not path then error(problem, 0) end
    fields.file = path
  elseif reply.body == nil then
    fields.empty = true
  else
    if type(reply.body) == "table" and not reply.type then fields.headers["Content-Type"] = "application/json" end
    return fields, core.pack(1, reply.body, 1, "on_request")
  end
  return fields
end

-- }======================================================


return webserver, core.dispatcher{
  request = function(_, mine, item, bytes)
    local fields, body = answer(mine.options.on_request(setmetatable({
      method = item.method, path = item.path, query = item.query, headers = item.headers,
      form = item.form, address = item.address, body = bytes,
    }, request_meta)))
    fields.id, fields.request = item.id, item.request
    core.app(1, "respond", fields, body)
  end,
}, core.idle
