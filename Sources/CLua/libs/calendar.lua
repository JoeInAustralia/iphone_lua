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

local everywhere = {timezone = "string"}
local with_names = {timezone = "string", language = "string"}

-- Checks a time; without one it is now.
local function check_time(time, index, name, optional)
  core.check(3, time, "number", index, name, optional)
  if time ~= nil and not (time >= first_time and time <= last_time) then
    error("bad argument #" .. index .. " to '" .. name .. "' (time out of range (years 1 to 9999))", 3)
  end
end

local function check_options(options, index, name, allowed)
  core.check(3, options, "table", index, name, true)
  if options then core.check_options(3, options, allowed, name) end
end

local function check_whole(level, value, what)
  if type(value) ~= "number" or value % 1 ~= 0 or value < -100000 or value > 100000 then
    error("field '" .. what .. "' must be a whole number, not " .. tostring(value), level + 1)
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
local function date_fields(fields, index, name, needed)
  core.check(3, fields, "table", index, name)
  local result = {}
  for key, value in pairs(fields) do
    local kind = kinds[key]
    if kind == nil then
      error("a date has no field '" .. tostring(key) .. "'", 3)
    elseif kind == "whole" or kind == "month" and type(value) ~= "string" then
      check_whole(3, value, key)
    elseif kind == "boolean" and type(value) ~= "boolean" then
      error("field '" .. key .. "' must be a boolean, not " .. type(value), 3)
    end
    if kind ~= "ignored" then result[key] = value end
  end
  -- The number says more: names of leap months differ.
  result.month = result.month or result.month_name
  result.month_name = nil
  if result[needed] == nil then error("field '" .. needed .. "' missing in the date", 3) end
  return result
end

-- Calls the app for the function that called this one. When there is no such
-- date, returns nil and why.
local function ask(call, id, options, fields)
  fields = fields or {}
  fields.calendar = id
  if options then
    fields.timezone, fields.language = options.timezone, options.language
  end
  local answer = core.app(3, call, fields)
  if answer.missing then return nil, answer.missing end
  return answer.value
end

-- calendar.names()
function calendar.names()
  return (core.app(2, "names"))
end

-- calendar.components(calendar [, time [, options]])
function calendar.components(id, time, options)
  core.check(2, id, "string", 1, "components")
  check_time(time, 2, "components", true)
  check_options(options, 3, "components", with_names)
  return (ask("components", id, options, {time = time}))
end

-- calendar.make(calendar, fields [, options])
function calendar.make(id, fields, options)
  core.check(2, id, "string", 1, "make")
  local wanted = date_fields(fields, 2, "make", "year")
  check_options(options, 3, "make", with_names)
  local time, why = ask("make", id, options, {fields = wanted})
  return time, why
end

-- calendar.convert(from, fields, to [, options])
function calendar.convert(from, fields, to, options)
  core.check(2, from, "string", 1, "convert")
  local wanted = date_fields(fields, 2, "convert", "year")
  core.check(2, to, "string", 3, "convert")
  check_options(options, 4, "convert", with_names)
  local components, why = ask("convert", from, options, {fields = wanted, to = to})
  return components, why
end

-- calendar.format(calendar [, time [, style [, options]]])
function calendar.format(id, time, style, options)
  core.check(2, id, "string", 1, "format")
  check_time(time, 2, "format", true)
  core.check(2, style, "string", 3, "format", true)
  check_options(options, 4, "format", with_names)
  return (ask("format", id, options, {time = time, style = style or "long"}))
end

-- calendar.months(calendar [, year [, options]])
function calendar.months(id, year, options)
  core.check(2, id, "string", 1, "months")
  core.check(2, year, "number", 2, "months", true)
  if year then check_whole(2, year, "year") end
  check_options(options, 3, "months", with_names)
  local months, why = ask("months", id, options, {year = year})
  return months, why
end

-- calendar.next(calendar, fields [, after [, options]])
function calendar.next(id, fields, after, options)
  core.check(2, id, "string", 1, "next")
  local wanted = date_fields(fields, 2, "next", "month")
  if wanted.year or wanted.era then
    error("calendar.next takes a day of any year; for one year use calendar.make", 2)
  end
  check_time(after, 3, "next", true)
  check_options(options, 4, "next", with_names)
  local time, why = ask("next", id, options, {fields = wanted, time = after})
  return time, why
end

local amounts = {"years", "months", "weeks", "days", "hours", "minutes", "seconds"}
local allowed_amounts = {}
for i = 1, #amounts do allowed_amounts[amounts[i]] = "number" end

-- calendar.add(calendar, time, amounts [, options])
function calendar.add(id, time, change, options)
  core.check(2, id, "string", 1, "add")
  check_time(time, 2, "add")
  core.check(2, change, "table", 3, "add")
  core.check_options(2, change, allowed_amounts, "add")
  check_options(options, 4, "add", everywhere)
  local whole = {}
  for i = 1, 4 do
    local value = change[amounts[i]]
    if value then check_whole(2, value, amounts[i]) end
    whole[amounts[i]] = value
  end
  local seconds = (change.hours or 0) * 3600 + (change.minutes or 0) * 60 + (change.seconds or 0)
  if not (seconds > -1e12 and seconds < 1e12) then error("the date is out of range (years 1 to 9999)", 2) end
  return (ask("add", id, options, {time = time, amounts = whole, seconds = seconds}))
end

-- calendar.difference(calendar, from, to [, options])
function calendar.difference(id, from, to, options)
  core.check(2, id, "string", 1, "difference")
  check_time(from, 2, "difference")
  check_time(to, 3, "difference")
  check_options(options, 4, "difference", everywhere)
  return (ask("difference", id, options, {time = from, to = to}))
end

return calendar, core.dispatch, core.idle
