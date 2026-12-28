-- location.lua
-- The 'location' library: where the phone is, distances and directions, and
-- the places that addresses stand for.
--
-- This file is compiled into the runtime (location_script.h, made by
-- Scripts/embed-lua.py) and runs once per Lua state, with the same
-- arguments and results as sensors.lua.

local core = ...

local type, error = type, error

-- Calls are in parentheses where they return, so that they are not tail
-- calls: errors count the levels to the line of the script.
local location = {}

-- Checks that an argument is a table with a latitude and a longitude, and
-- returns just these.
local function position(value, index, name)
  core.check(3, value, "table", index, name)
  local latitude, longitude = value.latitude, value.longitude
  if type(latitude) ~= "number" or type(longitude) ~= "number" then
    error("bad argument #" .. index .. " to '" .. name ..
          "' (a table with the numbers latitude and longitude expected)", 3)
  end
  core.check_range(3, latitude, -90, 90, "the latitude")
  core.check_range(3, longitude, -180, 180, "the longitude")
  return {latitude = latitude, longitude = longitude}
end

-- location.authorize()
function location.authorize()
  return core.app(2, "authorize") == true
end

-- location.current([seconds])
function location.current(seconds)
  core.check(2, seconds, "number", 1, "current", true)
  core.check_range(2, seconds, 1, 300, "seconds")
  return (core.app(2, "current", {timeout = seconds or 15}))
end

-- location.watch(fn [, metres])
function location.watch(fn, metres)
  core.check(2, fn, "function", 1, "watch")
  core.check(2, metres, "number", 2, "watch", true)
  core.check_range(2, metres, 0, 100000, "metres")
  return (core.listen(2, "watch", {metres = metres or 0}, fn))
end

-- location.distance(from, to)
function location.distance(from, to)
  return (core.app(2, "distance", {from = position(from, 1, "distance"), to = position(to, 2, "distance")}))
end

-- location.bearing(from, to)
function location.bearing(from, to)
  return (core.app(2, "bearing", {from = position(from, 1, "bearing"), to = position(to, 2, "bearing")}))
end

-- location.destination(from, bearing, metres)
function location.destination(from, bearing, metres)
  local start = position(from, 1, "destination")
  core.check(2, bearing, "number", 2, "destination")
  core.check(2, metres, "number", 3, "destination")
  core.check_range(2, bearing, -360, 360, "the bearing")
  core.check_range(2, metres, 0, 20000000, "metres")
  return (core.app(2, "destination", {from = start, bearing = bearing, metres = metres}))
end

-- location.find(address)
function location.find(address)
  core.check(2, address, "string", 1, "find")
  return (core.app(2, "find", {address = address}))
end

-- location.address([position])
function location.address(place)
  if place ~= nil then place = position(place, 1, "address") end
  return (core.app(2, "address", {position = place}))
end

return location, core.dispatch, core.idle
