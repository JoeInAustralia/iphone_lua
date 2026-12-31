-- location.lua
-- The 'location' library: where the phone is, distances and directions, and
-- the places that addresses stand for.
--
-- This file is compiled into the runtime (location_script.h, made by
-- Scripts/embed-lua.py) and runs once per Lua state, with the same
-- arguments and results as sensors.lua.

local core = ...

-- Calls are in parentheses where they return, so that they are not tail
-- calls: errors count the levels to the line of the script.
local location = {}

-- Just the latitude and longitude of a place.
local function position(place)
  return {latitude = place.latitude, longitude = place.longitude}
end

function location.authorize()
  return core.app(2, "authorize") == true
end

function location.current(timeout)
  core.check_range(2, timeout, 1, 300, "timeout")
  return (core.app(2, "current", {timeout = timeout or 15}))
end

function location.watch(on_event, metres)
  core.check_range(2, metres, 0, 100000, "metres")
  return (core.listen(2, "watch", {metres = metres or 0}, on_event))
end

function location.distance(from, to)
  return (core.app(2, "distance", {from = position(from), to = position(to)}))
end

function location.bearing(from, to)
  return (core.app(2, "bearing", {from = position(from), to = position(to)}))
end

function location.destination(from, bearing, metres)
  core.check_range(2, bearing, -360, 360, "bearing")
  core.check_range(2, metres, 0, 20000000, "metres")
  return (core.app(2, "destination", {from = position(from), bearing = bearing, metres = metres}))
end

function location.find(address)
  return (core.app(2, "find", {address = address}))
end

function location.address(position)
  local place = position and {latitude = position.latitude, longitude = position.longitude}
  return (core.app(2, "address", {position = place}))
end

return location, core.dispatch, core.idle
