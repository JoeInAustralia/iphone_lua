-- haptics.lua
-- The 'haptics' library: taps and vibrations.
--
-- This file is compiled into the runtime (haptics_script.h, made by
-- Scripts/embed-lua.py) and runs once per Lua state, with the same
-- arguments and results as sensors.lua.

local core = ...

local type, pairs, ipairs, error, tostring = type, pairs, ipairs, error, tostring

-- What cannot be done is returned as nil, a reason and a code; see core.app
-- for the levels of errors.
local haptics = {}

local names = {"success", "warning", "error", "selection", "light", "medium", "heavy", "soft", "rigid"}

-- iOS plays no longer ones.
local longest = 30

function haptics.is_available()
  return core.app(2, "available") == true
end

function haptics.play(name)
  if name then core.check_name(2, name, names, "haptic") end
  return core.act(1, "play", {name = name or "success"})
end

function haptics.vibrate(seconds, strength, sharpness)
  core.check_range(2, seconds, 0.01, longest, "seconds")
  core.check_range(2, strength, 0, 1, "strength")
  core.check_range(2, sharpness, 0, 1, "sharpness")
  return core.act(1, "pattern", {events = {
    {at = 0, seconds = seconds or 0.4, strength = strength or 1, sharpness = sharpness or 0.5},
  }})
end

function haptics.pattern(events)
  if #events == 0 then
    error("haptics.pattern needs a list of taps, as in haptics.pattern({events = {{at = 0}, {at = 0.2}}})", 2)
  end
  local list = {}
  for i, event in ipairs(events) do
    if type(event) ~= "table" then
      error("each of 'events' must be a table, as in {at = 0.2}, not a " .. type(event), 2)
    end
    for key, value in pairs(event) do
      if key ~= "at" and key ~= "seconds" and key ~= "strength" and key ~= "sharpness" then
        error("a tap has no '" .. tostring(key) .. "' (use at, seconds, strength and sharpness)", 2)
      end
      if type(value) ~= "number" then error("'" .. key .. "' must be a number, not a " .. type(value), 2) end
    end
    core.check_range(2, event.at, 0, longest, "at")
    core.check_range(2, event.seconds, 0.01, longest, "seconds")
    core.check_range(2, event.strength, 0, 1, "strength")
    core.check_range(2, event.sharpness, 0, 1, "sharpness")
    list[i] = {at = event.at or 0, seconds = event.seconds, strength = event.strength or 1,
               sharpness = event.sharpness or 0.5}
  end
  return core.act(1, "pattern", {events = list})
end

function haptics.stop()
  return core.act(1, "stop")
end

return haptics, core.dispatch, core.idle
