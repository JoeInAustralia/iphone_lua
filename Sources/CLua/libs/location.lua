-- location.lua
-- The 'location' library: where the phone is, distances and directions, and
-- the places that addresses stand for.
--
-- This file is compiled into the runtime (location_script.h, made by
-- Scripts/embed-lua.py) and runs once per Lua state, with the same
-- arguments and results as sensors.lua.

local core = ...

-- What cannot be done is returned as nil, a reason and a code; see core.app
-- for the levels of errors.
local location = {}

-- Just the latitude and longitude of a place.
local function position(place)
  return {latitude = place.latitude, longitude = place.longitude}
end

-- The app gives the date and time of a position, which can be from before the
-- script began.
local function timed(place)
  local now, elapsed = core.clock()
  place.elapsed = ((elapsed + place.timestamp - now) * 10000 + 0.5) // 1 / 10000
  return place
end

function location.authorize()
  return core.test(1, "authorize")
end

function location.current(timeout)
  core.check_range(2, timeout, 1, 300, "timeout")
  local place, reason, code = core.app(2, "current", {timeout = timeout or 15})
  if not place then return nil, reason, code end
  return timed(place)
end

function location.watch(on_event, meters)
  core.check_range(2, meters, 0, 100000, "meters")
  return core.listen(1, "watch", {meters = meters or 0}, function(place) on_event(timed(place)) end)
end

function location.distance(from, to)
  return core.app(1, "distance", {from = position(from), to = position(to)})
end

function location.bearing(from, to)
  return core.app(1, "bearing", {from = position(from), to = position(to)})
end

function location.destination(from, bearing, meters)
  core.check_range(2, bearing, -360, 360, "bearing")
  core.check_range(2, meters, 0, 20000000, "meters")
  return core.app(1, "destination", {from = position(from), bearing = bearing, meters = meters})
end

function location.find(address)
  return core.app(1, "find", {address = address})
end

function location.address(position)
  local place = position and {latitude = position.latitude, longitude = position.longitude}
  return core.app(1, "address", {position = place})
end

return location, core.dispatch, core.idle
