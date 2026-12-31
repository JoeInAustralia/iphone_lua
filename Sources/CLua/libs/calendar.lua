-- calendar.lua
-- The 'calendar' library: dates in the Hebrew and other calendars.
--
-- This file is compiled into the runtime (calendar_script.h, made by
-- Scripts/embed-lua.py) and runs once per Lua state, with the same
-- arguments and results as sensors.lua.

local core = ...

local type, pairs, error, tostring = type, pairs, error, tostring

-- Calls are in parentheses where they return, so that they are not tail
-- calls: errors count the levels to the line of the script.
local calendar = {}

-- Years 1 to 9999, as in 'date'.
local first_time, last_time = -62135596800, 253402300799

-- Checks a time; without one it is now.
local function check_time(time, name)
  if time ~= nil and not (time >= first_time and time <= last_time) then
    error("'" .. name .. "' is out of range (years 1 to 9999)", 3)
  end
end

local function check_whole(level, value, what)
  if type(value) ~= "number" or value % 1 ~= 0 or value < -100000 or value > 100000 then
    error("'" .. what .. "' must be a whole number, not " .. tostring(value), level + 1)
  end
end

-- What calendar.components returns. Of these, only the first ones count.
local kinds = {
  era = "whole", year = "whole", day = "whole", hour = "whole", min = "whole", sec = "whole",
  month = "month", month_name = "month", leap_month = "boolean",
  weekday = "ignored", wday = "ignored", yday = "ignored", isdst = "ignored", era_name = "ignored",
}

-- Checks a date's fields, of which 'needed' must be there, and returns those
-- that count.
local function date_fields(fields, needed)
  local result = {}
  for key, value in pairs(fields) do
    local kind = kinds[key]
    if kind == nil then
      error("a date has no field '" .. tostring(key) .. "'", 3)
    elseif kind == "whole" or kind == "month" and type(value) ~= "string" then
      check_whole(3, value, key)
    elseif kind == "boolean" and type(value) ~= "boolean" then
      error("'" .. key .. "' must be true or false, not a " .. type(value), 3)
    end
    if kind ~= "ignored" then result[key] = value end
  end
  -- The number says more: names of leap months differ.
  result.month = result.month or result.month_name
  result.month_name = nil
  if result[needed] == nil then error("'" .. needed .. "' is missing in the date", 3) end
  return result
end

-- Calls the app for the function that ends with this. When there is no such
-- date that is a failure, except when the script was looking for one.
local function ask(call, id, timezone, language, fields)
  fields.calendar, fields.timezone, fields.language = id, timezone, language
  local answer, reason, code = core.app(2, call, fields)
  if not answer then return nil, reason, code end
  if answer.missing then
    if call == "next" then return nil end
    return core.fail(answer.missing, "not_found")
  end
  return answer.value
end

function calendar.names()
  return core.app(1, "names")
end

function calendar.components(calendar, time, timezone, language)
  check_time(time, "time")
  return ask("components", calendar, timezone, language, {time = time})
end

function calendar.make(calendar, date, timezone, language)
  local wanted = date_fields(date, "year")
  return ask("make", calendar, timezone, language, {fields = wanted})
end

function calendar.convert(from, date, to, timezone, language)
  local wanted = date_fields(date, "year")
  return ask("convert", from, timezone, language, {fields = wanted, to = to})
end

function calendar.format(calendar, time, style, timezone, language)
  check_time(time, "time")
  return ask("format", calendar, timezone, language, {time = time, style = style or "long"})
end

function calendar.months(calendar, year, timezone, language)
  if year then check_whole(2, year, "year") end
  return ask("months", calendar, timezone, language, {year = year})
end

function calendar.next(calendar, date, after, timezone, language)
  local wanted = date_fields(date, "month")
  if wanted.year or wanted.era then
    error("calendar.next takes a day of any year; for one year use calendar.make", 2)
  end
  check_time(after, "after")
  return ask("next", calendar, timezone, language, {fields = wanted, time = after})
end

local amounts = {"years", "months", "weeks", "days"}

function calendar.add(calendar, time, options)
  check_time(time, "time")
  local whole = {}
  for i = 1, 4 do
    local value = options[amounts[i]]
    if value then check_whole(2, value, amounts[i]) end
    whole[amounts[i]] = value
  end
  local seconds = (options.hours or 0) * 3600 + (options.minutes or 0) * 60 + (options.seconds or 0)
  if not (seconds > -1e12 and seconds < 1e12) then error("the date is out of range (years 1 to 9999)", 2) end
  return ask("add", calendar, options.timezone, nil, {time = time, amounts = whole, seconds = seconds})
end

function calendar.difference(calendar, from, to, timezone)
  check_time(from, "from")
  check_time(to, "to")
  return ask("difference", calendar, timezone, nil, {time = from, to = to})
end

return calendar, core.dispatch, core.idle
