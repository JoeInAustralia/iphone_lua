-- sensors.lua
-- The 'sensors' library: the phone's motion and magnetic field, and
-- triggers such as being picked up.
--
-- This file is compiled into the runtime (sensors_script.h, made by
-- Scripts/embed-lua.py) and runs once per Lua state, with:
--   core      what it shares with 'sound' (sensing.lua)
--   resolve   the full path of a file, or nil and a message
--   write     writes a list of strings to a file; returns true, or nil and
--             a message
-- It returns the library table, the event dispatcher and the idle function.

local core, resolve, write = ...

local type, ipairs, error = type, ipairs, error

-- Calls are in parentheses where they return, so that they are not tail
-- calls: errors count the levels to the line of the script.
local sensors = {}

local names = {"acceleration", "accelerometer", "gravity", "rotation", "tilt", "magnetic_field"}
local triggers = {"moved", "picked_up", "put_down", "shaken", "dropped", "face_down", "face_up", "magnet", "steps"}

-- What each sensor is measured in, and the least range its graph shows.
local units = {
  acceleration = {"m/s²", 4},
  accelerometer = {"m/s²", 20},
  gravity = {"m/s²", 20},
  rotation = {"degrees per second", 40},
  tilt = {"degrees", 90},
  magnetic_field = {"microtesla", 100},
}

local function fields_of(name)
  if name == "tilt" then return {"pitch", "roll", "yaw"} end
  return {"x", "y", "z"}
end

local function check_sensor(name, fn, index)
  core.check(3, name, "string", index or 1, fn)
  core.check_name(3, name, names, "sensor")
end

-- Returns how many steps set off the trigger "steps".
local function check_trigger(name, options, fn)
  core.check(3, name, "string", 1, fn)
  core.check_name(3, name, triggers, "trigger")
  core.check(3, options, "table", 3, fn, true)
  options = options or {}
  core.check_options(3, options, name == "steps" and {every = "number"} or {}, fn .. "(\"" .. name .. "\")")
  core.check_range(3, options.every, 1, 1000000, "option 'every'")
  return name == "steps" and (options.every or 1) or nil
end

-- sensors.available(name)
function sensors.available(name)
  check_sensor(name, "available")
  return core.app(2, "available", {sensor = name}) == true
end

-- sensors.read(name)
function sensors.read(name)
  check_sensor(name, "read")
  return (core.app(2, "read", {sensor = name}))
end

-- sensors.watch(name, fn [, rate])
function sensors.watch(name, fn, rate)
  check_sensor(name, "watch")
  core.check(2, fn, "function", 2, "watch")
  core.check(2, rate, "number", 3, "watch", true)
  core.check_range(2, rate, 0.1, 100, "the rate")
  return (core.listen(2, "watch", {sensor = name, rate = rate or 10}, fn))
end

-- sensors.on(trigger, fn [, options])
function sensors.on(trigger, fn, options)
  local every = check_trigger(trigger, options, "on")
  core.check(2, fn, "function", 2, "on")
  return (core.listen(2, "on", {trigger = trigger, every = every}, fn))
end

-- sensors.wait_for(trigger [, seconds [, options]])
function sensors.wait_for(trigger, seconds, options)
  local every = check_trigger(trigger, options, "wait_for")
  core.check(2, seconds, "number", 2, "wait_for", true)
  return (core.app(2, "wait", {trigger = trigger, every = every, timeout = seconds}))
end

-- sensors.steps([from [, to]])
function sensors.steps(from, to)
  core.check(2, from, "number", 1, "steps", true)
  core.check(2, to, "number", 2, "steps", true)
  if from and to and from > to then error("the steps must be from an earlier time to a later one", 2) end
  return (core.app(2, "steps", {from = from, to = to}))
end

-- sensors.record{name, seconds =, rate =, save =}
function sensors.record(options)
  core.check(2, options, "table", 1, "record")
  core.check_options(2, options, {[1] = "string", seconds = "number", rate = "number", save = "string"}, "record")
  local name = options[1]
  if name == nil then
    error("sensors.record needs a sensor, as in sensors.record{\"acceleration\", seconds = 10}", 2)
  end
  check_sensor(name, "record")
  core.check_range(2, options.seconds, 0.1, 3600, "seconds")
  core.check_range(2, options.rate, 0.1, 100, "the rate")
  local path = options.save
  if path then
    -- Better now than after the recording.
    local ok, message = resolve(path, true)
    if not ok then error(message, 2) end
  end
  local readings = core.app(2, "record", {
    sensor = name, seconds = options.seconds or 5, rate = options.rate or 50,
  })
  if path then
    local columns = {"time"}
    for _, field in ipairs(fields_of(name)) do columns[#columns + 1] = field end
    if name ~= "tilt" then columns[#columns + 1] = "total" end
    local lines = {}
    local header = ""
    for i, column in ipairs(columns) do header = header .. (i > 1 and "," or "") .. column end
    lines[1] = header .. "\n"
    for i, reading in ipairs(readings) do
      local line = ""
      for j, column in ipairs(columns) do line = line .. (j > 1 and "," or "") .. reading[column] end
      lines[i + 1] = line .. "\n"
    end
    local ok, message = write(path, lines)
    if not ok then error(message, 2) end
  end
  return readings
end

-- sensors.graph(name [, seconds])
function sensors.graph(name, seconds)
  check_sensor(name, "graph")
  core.check(2, seconds, "number", 2, "graph", true)
  core.check_range(2, seconds, 1, 60, "seconds")
  core.graph(2, {
    title = name, unit = units[name][1], smallest = units[name][2],
    series = fields_of(name), seconds = seconds or 10,
    subscribe = function(fn)
      return (core.listen(4, "watch", {sensor = name, rate = 30}, fn))
    end,
  })
end

return sensors, core.dispatch, core.idle
