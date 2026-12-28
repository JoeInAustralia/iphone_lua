-- timers.lua
-- The 'timers' library: timers and alarms that ring like those of the Clock
-- app, whether or not the app is open.
--
-- This file is compiled into the runtime (timers_script.h, made by
-- Scripts/embed-lua.py) and runs once per Lua state, with the same
-- arguments and results as sensors.lua.

local core = ...

local type, pairs, ipairs, error, pcall, tostring = type, pairs, ipairs, error, pcall, tostring

-- Calls are in parentheses where they return, so that they are not tail
-- calls: errors count the levels to the line of the script.
local timers = {}

local days = {"sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"}
local day_numbers = {}
for i, day in ipairs(days) do day_numbers[day] = i end

-- The hour and minute in "7:30" or "07:30", or nil. The string library may
-- not be open.
local function clock_time(text)
  for hour = 0, 23 do
    for minute = 0, 59 do
      local rest = (minute < 10 and ":0" or ":") .. minute
      if text == hour .. rest or (hour < 10 and text == "0" .. hour .. rest) then return hour, minute end
    end
  end
end

local button_options = {title = "string", id = "string", open = "boolean"}

local function check_button(level, button)
  if button == nil then return nil end
  if type(button) == "string" then button = {title = button} end
  if type(button) ~= "table" then
    error("option 'button' must be a title or a table, not " .. type(button), level + 1)
  end
  for key, value in pairs(button) do
    local expected = button_options[key]
    if expected == nil then error("a button has no option '" .. tostring(key) .. "'", level + 1) end
    if type(value) ~= expected then
      error("option '" .. key .. "' of a button must be a " .. expected .. ", not " .. type(value), level + 1)
    end
  end
  if button.title == nil or button.title == "" then error("a button needs a title", level + 1) end
  return {title = button.title, id = button.id or button.title, open = button.open ~= false}
end

-- The numbers of the days that 'repeats' names; none for nil.
local function check_repeats(level, repeats)
  if repeats == nil then return nil end
  if repeats == "daily" then return {1, 2, 3, 4, 5, 6, 7} end
  if type(repeats) ~= "table" or #repeats == 0 then
    error("option 'repeats' must be \"daily\" or a list of days, such as {\"monday\", \"friday\"}", level + 1)
  end
  local chosen, numbers = {}, {}
  for _, day in ipairs(repeats) do
    local number = day_numbers[day]
    if number == nil then core.check_name(level + 1, tostring(day), days, "day") end
    chosen[number] = true
  end
  for i in ipairs(days) do
    if chosen[i] then numbers[#numbers + 1] = i end
  end
  return numbers
end

local function start(level, fields, options, name, allowed, title)
  core.check(level + 1, options, "table", 2, name, true)
  options = options or {}
  local plain = {}
  for key, value in pairs(options) do
    -- These can be of two types.
    if key ~= "button" and key ~= "repeats" then plain[key] = value end
    if key == "repeats" and not allowed.repeats then plain[key] = value end
  end
  core.check_options(level + 1, plain, {id = "string", title = "string", snooze = "number"}, name)
  core.check_range(level + 1, options.snooze, 1, 86400, "option 'snooze'")
  fields.button = check_button(level + 1, options.button)
  if fields.button and options.snooze then
    error("give 'button' or 'snooze', not both: there is room for one button beside Stop", level + 1)
  end
  fields.id, fields.title, fields.snooze = options.id, options.title or title, options.snooze
  -- As with notifications, it is no mistake of the script when the user
  -- does not allow it.
  local ok, value = pcall(core.app, -1, "start", fields)
  if not ok then return nil, value end
  return value
end

-- timers.start(seconds [, options])
function timers.start(seconds, options)
  core.check(2, seconds, "number", 1, "start")
  core.check_range(2, seconds, 1, 604800, "the seconds")
  local id, message = start(2, {after = seconds}, options, "start", {}, "Timer")
  if id then return id end
  return nil, message
end

-- timers.at(time [, options])
function timers.at(time, options)
  local fields = {}
  if type(time) == "number" then
    fields.at = time
  elseif type(time) == "string" then
    local hour, minute = clock_time(time)
    if hour == nil then error("'" .. time .. "' is not a time of day, such as \"07:30\"", 2) end
    fields.hour, fields.minute = hour, minute
  else
    core.check(2, time, "string", 1, "at")
  end
  if type(options) == "table" and options.repeats ~= nil then
    if fields.at then error("option 'repeats' needs a time of day, such as \"07:30\"", 2) end
    fields.weekdays = check_repeats(2, options.repeats)
  end
  local id, message = start(2, fields, options, "at", {repeats = true}, "Alarm")
  if id then return id end
  return nil, message
end

-- timers.cancel(id)
function timers.cancel(id)
  core.check(2, id, "string", 1, "cancel")
  core.app(2, "cancel", {id = id})
end

-- timers.cancel_all()
function timers.cancel_all()
  core.app(2, "cancel_all")
end

-- timers.pending()
function timers.pending()
  return core.app(2, "pending") or {}
end

-- timers.authorize()
function timers.authorize()
  return core.app(2, "authorize") == true
end

-- timers.action()
function timers.action()
  return (core.app(2, "action"))
end

return timers, core.dispatch, core.idle
