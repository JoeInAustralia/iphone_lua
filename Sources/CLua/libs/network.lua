-- network.lua
-- What the libraries that network.c opens share: calling the app, checking
-- arguments, and the objects for what is open, with their events.
--
-- This file is compiled into the runtime (network_script.h, made by
-- Scripts/embed-lua.py) and runs once for each of the libraries, with:
--   service   the library's name, which is also the app's service
--   request   calls the app; returns true, its answer's value and its
--             answer's bytes, or false and an error
--   encode    encodes JSON
--   fingerprint   gives a certificate's fingerprint as 64 lower case digits,
--             or nil when it is none
--   name_arguments(methods, kind)   has the methods of a kind of object take
--             their arguments by name
-- It returns a table of functions for the library's own file. Only the base
-- library may be relied on: scripts can run without the others.

local service, request, encode, fingerprint, name_arguments = ...

local type, error, pcall, tostring, setmetatable =
      type, error, pcall, tostring, setmetatable

local core = {name_arguments = name_arguments}

-- The objects by the app's numbers for them, and what belongs to each,
-- which is out of the script's reach.
local objects = {}
local state = setmetatable({}, {__mode = "k"})


-- {======================================================
-- Helpers
-- =======================================================

-- Calls the app, raising its errors at the line of the script that called
-- the library ('level' counts from the caller of this function).
function core.app(level, call, fields, payload)
  local ok, value, bytes = request(call, fields, payload)
  if not ok then error(value, level + 1) end
  return value, bytes
end

-- The same for what may fail as networks do: returns nil and a message then.
function core.try(level, call, fields, payload)
  local value, bytes = core.app(level + 1, call, fields, payload)
  if value.problem then return nil, value.problem end
  return value, bytes
end

-- Returns the port as an integer.
function core.check_port(level, port, lowest)
  if not (port >= lowest and port <= 65535) then
    error("'port' must be from " .. lowest .. " to 65535, not " .. port, level + 1)
  end
  return port
end

-- Checks how long to wait.
function core.check_timeout(level, seconds)
  if seconds ~= nil and not (seconds >= 0 and seconds <= 86400) then
    error("'timeout' must be from 0 to 86400, not " .. seconds, level + 1)
  end
end

function core.check_connecting(level, seconds)
  if seconds ~= nil and not (seconds > 0 and seconds <= 3600) then
    error("'timeout' must be from 0 to 3600, not " .. seconds, level + 1)
  end
end

-- Returns the certificate's fingerprint as the app wants it.
function core.check_trust(level, trust)
  if trust == nil then return nil end
  return fingerprint(trust) or
    error("'trust' must be a certificate's SHA-256 fingerprint (64 hex digits), as http.fingerprint returns",
          level + 1)
end

-- What to send for a value: strings as they are, so that they can hold any
-- bytes; tables as JSON; numbers and booleans as text.
function core.pack(level, value, name)
  local kind = type(value)
  if kind == "string" then return value end
  if kind == "number" or kind == "boolean" then return tostring(value) end
  if kind ~= "table" then
    error("'" .. name .. "' must be a string, a number, true, false or a table, not " ..
          (value == nil and "nil" or "a " .. kind), level + 1)
  end
  local ok, text = pcall(encode, value)
  if not ok then error("this table cannot be sent: " .. tostring(text), level + 1) end
  return text
end

-- }======================================================


-- {======================================================
-- Objects
-- =======================================================

-- Makes a kind of object; returns its methods, to fill in.
function core.class(kind)
  local methods = {}
  local meta = {
    __index = methods, __name = service .. "." .. kind,
    __tostring = function(self)
      return kind .. ": " .. tostring(self.address or self.url or self.name or self.port or "open")
    end,
  }
  return methods, function(id, fields, options)
    local object = setmetatable(fields, meta)
    objects[id] = object
    state[object] = {kind = kind, id = id, options = options or {}}
    return object
  end
end

-- What belongs to an object that a method was called on.
function core.own(self, kind, name)
  local mine = state[self]
  if mine == nil or mine.kind ~= kind then
    error("bad self to '" .. name .. "' (a " .. kind .. " expected; call it with a colon, as in " ..
          kind .. ":" .. name .. "())", 3)
  end
  return mine
end

-- Waiting for what a function gets would wait for ever.
function core.check_waits(level, mine, name)
  if mine.listens then
    error("'" .. name .. "' cannot be used here: what arrives goes to the functions you gave", level + 1)
  end
end

-- Closing twice is fine.
function core.close(self, kind, name)
  local mine = core.own(self, kind, name)
  if objects[mine.id] then
    objects[mine.id] = nil
    core.app(3, "close", {id = mine.id})
  end
end

-- Makes the dispatcher, which the runtime calls with each event. The event
-- only says that there is something: the next thing is asked for here, as
-- it can be large. 'handlers' has a function for each kind of event.
function core.dispatcher(handlers)
  return function()
    local item, bytes = core.app(1, "next")
    if item == nil then return end
    local object = objects[item.id]
    if object == nil then return end  -- closed in the meantime
    if item.kind == "close" then objects[item.id] = nil end
    local handler = handlers[item.kind]
    if handler then return handler(object, state[object], item, bytes or "") end
  end
end

-- Called by the runtime at the end of every execution.
function core.idle() end

-- }======================================================

return core
