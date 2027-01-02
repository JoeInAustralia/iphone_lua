-- nearby.lua
-- The 'nearby' library: scripts on phones near each other that send each
-- other messages. One hosts under a name, others join it.
--
-- This file is compiled into the runtime (nearby_script.h, made by
-- Scripts/embed-lua.py) and runs once per Lua state, with:
--   request   calls the app; returns true, its answer's value and its
--             answer's bytes, or false, a reason and its code (nil when the
--             script is to blame)
--   encode, decode   JSON
--   name_arguments(methods, kind)   has the methods of a kind of object take
--             their arguments by name
--   fail(reason, code)   returns nil, the reason and the code
--   clock     gives the time since 1970 and the seconds since the script began
-- It returns the library, its event dispatcher and its idle function. Only
-- the base library may be relied on: scripts can run without the others.

local request, encode, decode, name_arguments, fail, clock = ...

local type, error, pcall, tostring, setmetatable =
      type, error, pcall, tostring, setmetatable

local nearby = {}

-- Hosts and phones by the app's numbers for them, and the other way round.
-- What belongs to each is out of the script's reach.
local hosts, phones = {}, {}
local state = setmetatable({}, {__mode = "k"})


-- {======================================================
-- Helpers
-- =======================================================

-- Calls the app: returns its answer's value and bytes, or nil, a reason and a
-- code when it could not do it. Raises the errors of the script at the line
-- that called the library ('level' counts from the caller of this function).
local function app(level, call, fields, payload)
  local ok, value, bytes = request(call, fields, payload)
  if ok then return value, bytes end
  if bytes == nil then error(value, level + 1) end
  return fail(value, bytes)
end

-- Gives an event its two times: of when the app got it, which 'item' says.
local function timed(event, item)
  local _, now = clock()
  event.timestamp, event.elapsed = clock(now - (item.age or 0))
  return event
end

local function check_name(level, name)
  if name == "" or #name > 60 then
    error("'name' must have 1 to 60 bytes", level + 1)
  end
end

local function check_timeout(level, seconds)
  if seconds ~= nil and not (seconds > 0 and seconds <= 3600) then
    error("'timeout' must be from 0 to 3600, not " .. seconds, level + 1)
  end
end

local function check_value(level, value, what)
  if value == nil then error(what .. ": 'value' is nil", level + 1) end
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

function phone_methods:send(value)
  local mine = own(self, "phone", "send")
  check_value(2, value, "phone:send")
  local format, bytes = pack(2, value)
  local _, reason, code = app(2, "send", {phone = mine.number, format = format}, bytes)
  if code then return nil, reason, code end
  return true
end

function phone_methods:ask(value, timeout)
  local mine = own(self, "phone", "ask")
  check_value(2, value, "phone:ask")
  check_timeout(2, timeout)
  local format, bytes = pack(2, value)
  local answer, reply, code = app(2, "ask", {phone = mine.number, format = format, seconds = timeout}, bytes)
  if not answer then return nil, reply, code end
  local ok, result = unpack_value(answer.format, reply)
  if not ok then return fail("the answer could not be read", "invalid_data") end
  return result
end

function phone_methods:disconnect()
  local mine = own(self, "phone", "disconnect")
  phones[mine.number] = nil
  local _, reason, code = app(2, "disconnect", {phone = mine.number})
  if code then return nil, reason, code end
  return true
end

-- Where a phone is, as the app says it.
local function position_of(given)
  return {distance = given.distance, angle = given.angle, elevation = given.elevation, height = given.height}
end

function phone_methods:read_position(timeout, camera)
  local mine = own(self, "phone", "read_position")
  check_timeout(2, timeout)
  local position, reason, code = app(2, "position", {phone = mine.number, seconds = timeout, camera = camera})
  if not position then return nil, reason, code end
  return position_of(position)
end

-- The listeners: what each is for, out of the script's reach. Those of a
-- phone are in its 'listeners', in order; the list is replaced, not changed,
-- as 'moved' may be going through it.
local listeners = setmetatable({}, {__mode = "k"})

-- Has the app measure for the listeners in the list; returns nil, a reason
-- and a code when it cannot.
local function watch(level, mine, list)
  local camera = false
  for i = 1, #list do camera = camera or listeners[list[i]].camera end
  local _, reason, code = app(level + 1, "watch", {phone = mine.number, watched = #list > 0, camera = camera})
  if code then return nil, reason, code end
  mine.listeners = list
  return true
end

local listener_methods = {}
local listener_meta = {__index = listener_methods, __name = "nearby.listener"}

-- listener:stop(): stopping twice is fine.
function listener_methods:stop()
  local mine = listeners[self]
  if mine == nil then
    error("bad self to 'stop' (a listener expected; call it with a colon, as in listener:stop())", 2)
  end
  mine.is_stopped = true
  local old, left = mine.phone.listeners or {}, {}
  for i = 1, #old do
    if old[i] ~= self then left[#left + 1] = old[i] end
  end
  if #left < #old then
    mine.phone.listeners = left
    watch(2, mine.phone, left)
  end
end

function phone_methods:on_position(on_event, camera)
  local mine = own(self, "phone", "on_position")
  local listener = setmetatable({}, listener_meta)
  listeners[listener] = {phone = mine, on_event = on_event, camera = camera == true}
  local old, list = mine.listeners or {}, {}
  for i = 1, #old do list[i] = old[i] end
  list[#list + 1] = listener
  local _, reason, code = watch(2, mine, list)
  if code then return nil, reason, code end
  return listener
end

-- A phone has moved, or is lost. Each function gets a table of its own.
local function moved(phone, item)
  local mine = state[phone]
  local list = mine.listeners or {}
  if item.over then mine.listeners = nil end  -- the app has stopped measuring
  for i = 1, #list do
    local listener = listeners[list[i]]
    -- One that ran before it may have stopped it.
    if not listener.is_stopped then
      local event = timed(position_of(item.position), item)
      event.phone, event.reason, event.code = phone, item.reason, item.code
      listener.on_event(event)
    end
  end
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

function nearby.host(name, options)
  check_name(2, name)
  local number, reason, code = app(2, "host", {name = name, scripted = options.allow ~= nil})
  if not number then return nil, reason, code end
  local host = setmetatable({name = name}, host_meta)
  hosts[number] = host
  state[host] = {kind = "host", number = number, options = options}
  return host
end

function host_methods:send(value)
  local mine = own(self, "host", "send")
  check_value(2, value, "host:send")
  local format, bytes = pack(2, value)
  local count, reason, code = app(2, "send", {room = mine.number, format = format}, bytes)
  if not count then return nil, reason, code end
  return count
end

function host_methods:phones()
  local mine = own(self, "host", "phones")
  local list, reason, code = app(2, "phones", {room = mine.number})
  if not list then return nil, reason, code end
  local result = {}
  for i = 1, #list do result[i] = phone_object(list[i], mine.options) end
  return result
end

function host_methods:close()
  local mine = own(self, "host", "close")
  if hosts[mine.number] then
    hosts[mine.number] = nil
    local _, reason, code = app(2, "close", {room = mine.number})
    if code then return nil, reason, code end
  end
  return true
end

-- What an 'allow' function says, in the app's words.
local function verdict(options, described)
  local answer = options.allow({id = described.id, name = described.name})
  return answer == "ask" and "ask" or answer and "yes" or "no"
end

function nearby.join(name, options)
  check_name(2, name)
  check_timeout(2, options.timeout)
  local found, reason, code = app(2, "join", {
    name = name, seconds = options.timeout, scripted = options.allow ~= nil,
    listens = options.on_message ~= nil or options.on_leave ~= nil,
  })
  if found and found.applicant then
    found, reason, code = app(2, "decide", {applicant = found.applicant, verdict = verdict(options, found)})
  end
  if not found then return nil, reason, code end
  return phone_object(found, options)
end

function nearby.me()
  local me, reason, code = app(2, "me")
  if not me then return nil, reason, code end
  return me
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
  elseif item.kind == "moved" then
    moved(phone, item)
  elseif item.kind == "message" then
    local ok, value = unpack_value(item.format, bytes)
    local answer
    if ok and options.on_message then answer = options.on_message(timed({message = value, phone = phone}, item)) end
    if item.question then
      local format, reply = pack(1, answer)
      app(1, "reply", {phone = item.phone, question = item.question, format = format}, reply)
    end
  end
end

-- }======================================================

name_arguments(phone_methods, "phone")
name_arguments(host_methods, "host")
name_arguments(listener_methods, "listener")

return nearby, dispatch, function() end
