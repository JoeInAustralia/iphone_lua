-- haptics.lua
-- The 'haptics' library: taps and vibrations.
--
-- This file is compiled into the runtime (haptics_script.h, made by
-- Scripts/embed-lua.py) and runs once per Lua state, with the same
-- arguments and results as sensors.lua.

local core = ...

local ipairs, error = ipairs, error

-- Calls are in parentheses where they return, so that they are not tail
-- calls: errors count the levels to the line of the script.
local haptics = {}

local names = {"success", "warning", "error", "selection", "light", "medium", "heavy", "soft", "rigid"}

-- iOS plays no longer ones.
local longest = 30

-- haptics.available()
function haptics.available()
  return core.app(2, "available") == true
end

-- haptics.play([name])
function haptics.play(name)
  core.check(2, name, "string", 1, "play", true)
  if name then core.check_name(2, name, names, "haptic") end
  core.app(2, "play", {name = name or "success"})
end

-- haptics.vibrate([seconds [, options]])
function haptics.vibrate(seconds, options)
  core.check(2, seconds, "number", 1, "vibrate", true)
  core.check(2, options, "table", 2, "vibrate", true)
  options = options or {}
  core.check_options(2, options, {strength = "number", sharpness = "number"}, "vibrate")
  core.check_range(2, seconds, 0.01, longest, "seconds")
  core.check_range(2, options.strength, 0, 1, "option 'strength'")
  core.check_range(2, options.sharpness, 0, 1, "option 'sharpness'")
  core.app(2, "pattern", {events = {
    {at = 0, seconds = seconds or 0.4, strength = options.strength or 1, sharpness = options.sharpness or 0.5},
  }})
end

-- haptics.pattern(events)
function haptics.pattern(events)
  core.check(2, events, "table", 1, "pattern")
  if #events == 0 then error("haptics.pattern needs a list of taps, as in haptics.pattern{{at = 0}, {at = 0.2}}", 2) end
  local list = {}
  for i, event in ipairs(events) do
    core.check(2, event, "table", 1, "pattern")
    core.check_options(2, event, {at = "number", seconds = "number", strength = "number", sharpness = "number"},
                       "pattern")
    core.check_range(2, event.at, 0, longest, "'at'")
    core.check_range(2, event.seconds, 0.01, longest, "'seconds'")
    core.check_range(2, event.strength, 0, 1, "'strength'")
    core.check_range(2, event.sharpness, 0, 1, "'sharpness'")
    list[i] = {at = event.at or 0, seconds = event.seconds, strength = event.strength or 1,
               sharpness = event.sharpness or 0.5}
  end
  core.app(2, "pattern", {events = list})
end

-- haptics.stop()
function haptics.stop()
  core.app(2, "stop")
end

return haptics, core.dispatch, core.idle
