-- nearby.lua
-- The 'nearby' library: scripts on phones near each other that send each
-- other messages. One hosts under a name, others join it.
--
-- This file is compiled into the runtime (nearby_script.h, made by
-- Scripts/embed-lua.py) and runs once per Lua state, with:
--   request   calls the app; returns true, its answer's value and its
--             answer's bytes, or false and an error
--   encode, decode   JSON
-- It returns the library, its event dispatcher and its idle function. Only
-- the base library may be relied on: scripts can run without the others.

local request, encode, decode = ...

local type, pairs, error, pcall, tostring, setmetatable =
      type, pairs, error, pcall, tostring, setmetatable

local nearby = {}

-- Hosts and phones by the app's numbers for them, and the other way round.
-- What belongs to each is out of the script's reach.
local hosts, phones = {}, {}
local state = setmetatable({}, {__mode = "k"})


-- {======================================================
-- Helpers
-- =======================================================

-- Calls the app, raising its errors at the line of the script that called
-- the library ('level' counts from the caller of this function).
local function app(level, call, fields, payload)
  local ok, value, bytes = request(call, fields, payload)
  if not ok then error(value, level + 1) end
  return value, bytes
end

local function check(level, value, expected, index, name, optional)
  if optional and value == nil then return end
  if type(value) ~= expected then
    error("bad argument #" .. index .. " to '" .. name .. "' (" .. expected ..
          " expected, got " .. (value == nil and "no value" or type(value)) .. ")", level + 1)
  end
end

local function check_name(level, name, fn)
  check(level + 1, name, "string", 1, fn)
  if name == "" or #name > 60 then
    error("the name must have 1 to 60 bytes", level + 1)
  end
end

-- A function alone stands for {on_message = function}.
local function check_options(level, options, allowed, fn)
  if type(options) == "function" then options = {on_message = options} end
  check(level + 1, options, "table", 2, fn, true)
  local copy = {}
  for key, value in pairs(options or copy) do
    local expected = allowed[key]
    if expected == nil then
      error("nearby." .. fn .. " has no option '" .. tostring(key) .. "'", level + 1)
    end
    if type(value) ~= expected then
      error("option '" .. tostring(key) .. "' must be a " .. expected .. ", not " .. type(value), level + 1)
    end
    copy[key] = value
  end
  return copy
end

local function check_seconds(level, seconds)
  if seconds ~= nil and not (seconds > 0 and seconds <= 3600) then
    error("the seconds must be from 0 to 3600, not " .. seconds, level + 1)
  end
end

-- Strings go as they are, so that they can hold any bytes, such as a
-- picture's; other values as JSON.
local function pack(level, value)
  if type(value) == "string" then return "string", value end
  if value == nil then return "nil", nil end
  local ok, text = pcall(encode, value)
  if not ok then error("this value cannot be sent: " .. tostring(text), level + 1) end
  return "json", text
end

-- Returns whether the value could be read, and the value.
local function unpack_value(format, bytes)
  if format == "string" then return true, bytes or "" end
  if format == "json" then return pcall(decode, bytes or "") end
  return true, nil
end

local function own(self, kind, name)
  local mine = state[self]
  if mine == nil or mine.kind ~= kind then
    error("bad self to '" .. name .. "' (a " .. kind .. " expected; call it with a colon, as in " ..
          kind .. ":" .. name .. "())", 3)
  end
  return mine
end

-- }======================================================


-- {======================================================
-- Phones
-- =======================================================

local phone_methods = {}
local phone_meta = {
  __index = phone_methods, __name = "nearby.phone",
  __tostring = function(self) return "phone: " .. tostring(self.name) end,
}

-- The object for a phone that the app describes, the same one each time.
local function phone_object(described, options)
  local phone = phones[described.phone]
  if phone == nil then
    phone = setmetatable({id = described.id, name = described.name}, phone_meta)
    phones[described.phone] = phone
    state[phone] = {kind = "phone", number = described.phone, options = options}
  end
  return phone
end

-- phone:send(value)
function phone_methods:send(value)
  local mine = own(self, "phone", "send")
  if value == nil then check(2, value, "value", 1, "send") end
  local format, bytes = pack(2, value)
  local problem = app(2, "send", {phone = mine.number, format = format}, bytes).problem
  if problem then return nil, problem end
  return true
end

-- phone:ask(value [, seconds])
function phone_methods:ask(value, seconds)
  local mine = own(self, "phone", "ask")
  if value == nil then check(2, value, "value", 1, "ask") end
  check(2, seconds, "number", 2, "ask", true)
  check_seconds(2, seconds)
  local format, bytes = pack(2, value)
  local answer, reply = app(2, "ask", {phone = mine.number, format = format, seconds = seconds}, bytes)
  if answer.problem then return nil, answer.problem end
  local ok, result = unpack_value(answer.format, reply)
  if not ok then return nil, "the answer could not be read" end
  return result
end

-- phone:disconnect()
function phone_methods:disconnect()
  local mine = own(self, "phone", "disconnect")
  phones[mine.number] = nil
  app(2, "disconnect", {phone = mine.number})
end

-- }======================================================


-- {======================================================
-- Hosting and joining
-- =======================================================

local host_methods = {}
local host_meta = {
  __index = host_methods, __name = "nearby.host",
  __tostring = function(self) return "host: " .. tostring(self.name) end,
}

-- nearby.host(name [, options])
function nearby.host(name, options)
  check_name(2, name, "host")
  options = check_options(2, options, {
    on_message = "function", on_join = "function", on_leave = "function", allow = "function",
  }, "host")
  local number = app(2, "host", {name = name, scripted = options.allow ~= nil})
  local host = setmetatable({name = name}, host_meta)
  hosts[number] = host
  state[host] = {kind = "host", number = number, options = options}
  return host
end

-- host:send(value)
function host_methods:send(value)
  local mine = own(self, "host", "send")
  if value == nil then check(2, value, "value", 1, "send") end
  local format, bytes = pack(2, value)
  return (app(2, "send", {room = mine.number, format = format}, bytes))
end

-- host:phones()
function host_methods:phones()
  local mine = own(self, "host", "phones")
  local list = app(2, "phones", {room = mine.number})
  local result = {}
  for i = 1, #list do result[i] = phone_object(list[i], mine.options) end
  return result
end

-- host:close()
function host_methods:close()
  local mine = own(self, "host", "close")
  if hosts[mine.number] then
    hosts[mine.number] = nil
    app(2, "close", {room = mine.number})
  end
end

-- What an 'allow' function says, in the app's words.
local function verdict(options, described)
  local answer = options.allow({id = described.id, name = described.name})
  return answer == "ask" and "ask" or answer and "yes" or "no"
end

-- nearby.join(name [, options])
function nearby.join(name, options)
  check_name(2, name, "join")
  options = check_options(2, options, {
    on_message = "function", on_leave = "function", allow = "function", timeout = "number",
  }, "join")
  check_seconds(2, options.timeout)
  local found = app(2, "join", {
    name = name, seconds = options.timeout, scripted = options.allow ~= nil,
    listens = options.on_message ~= nil or options.on_leave ~= nil,
  })
  if found.applicant then
    found = app(2, "decide", {applicant = found.applicant, verdict = verdict(options, found)})
  end
  if found.problem then return nil, found.problem end
  return phone_object(found, options)
end

-- nearby.me()
function nearby.me()
  return (app(2, "me"))
end

-- }======================================================


-- {======================================================
-- Events
-- =======================================================

-- Called by the runtime with each event. The event only says that there is
-- something: the next thing is asked for here, as messages can be large.
local function dispatch()
  local item, bytes = app(1, "next")
  if item == nil then return end
  local host = item.room and hosts[item.room]
  if item.room and not host then return end  -- closed in the meantime
  local options = host and state[host].options
  if item.kind == "allow" then
    app(1, "decide", {applicant = item.applicant, verdict = verdict(options, item)})
    return
  end
  local phone = phone_object(item, options)
  options = state[phone].options or {}
  if item.kind == "joined" then
    if options.on_join then options.on_join(phone) end
  elseif item.kind == "left" then
    phones[item.phone] = nil
    if options.on_leave then options.on_leave(phone) end
  elseif item.kind == "message" then
    local ok, value = unpack_value(item.format, bytes)
    local answer
    if ok and options.on_message then answer = options.on_message(value, phone) end
    if item.question then
      local format, reply = pack(1, answer)
      app(1, "reply", {phone = item.phone, question = item.question, format = format}, reply)
    end
  end
end

-- }======================================================

return nearby, dispatch, function() end
