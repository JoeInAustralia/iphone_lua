-- sensors.lua
-- The 'sensors' library: the phone's motion, the compass, the air pressure
-- and more, and triggers such as being picked up.
--
-- This file is compiled into the runtime (sensors_script.h, made by
-- Scripts/embed-lua.py) and runs once per Lua state, with:
--   core      what it shares with 'sound' (sensing.lua)
--   resolve   the full path of a file, or nil, a reason and a code
--   write     writes a list of strings to a file; returns true, or nil, a
--             reason and a code
-- It returns the library table, the event dispatcher and the idle function.

local core, resolve, write = ...

local type, ipairs, error = type, ipairs, error

-- What cannot be done is returned as nil, a reason and a code; see core.app
-- for the levels of errors.
local sensors = {}

local names = {"acceleration", "accelerometer", "gravity", "rotation", "tilt", "magnetic_field", "compass", "pressure", "height",
               "battery", "proximity", "activity", "head"}
local triggers = {"moved", "picked_up", "put_down", "shaken", "dropped", "face_down", "face_up", "magnet", "steps",
                  "covered", "uncovered", "plugged_in", "unplugged", "activity", "nod", "head_shake"}
local activities = {"still", "walking", "running", "cycling", "driving"}

-- What each sensor is measured in, and the least range its graph shows.
local units = {
  acceleration = {"m/s²", 4},
  accelerometer = {"m/s²", 20},
  gravity = {"m/s²", 20},
  rotation = {"degrees per second", 40},
  tilt = {"degrees", 90},
  magnetic_field = {"microtesla", 100},
  compass = {"degrees from north"},
  pressure = {"hectopascals", 1},
  height = {"meters from the start", 2},
  head = {"degrees", 90},
}

-- Those that say something only when it changes: the readings are not
-- numbers to draw or to put in a table.
local changing = {battery = true, proximity = true, activity = true}

local fields = {
  tilt = {"pitch", "roll", "yaw"}, head = {"pitch", "roll", "yaw"},
  compass = {"heading"}, pressure = {"pressure"}, height = {"height"},
}
local vector = {"x", "y", "z"}

local function fields_of(name)
  return fields[name] or vector
end

local function check_sensor(name)
  core.check_name(3, name, names, "sensor")
end

local function check_measures(name, fn)
  if changing[name] then
    error("sensors." .. fn .. " cannot be used with '" .. name .. "', which only changes now and then; use sensors.watch", 3)
  end
end

local allowed = {steps = {every = true}, activity = {activity = true}}

-- Returns what to ask of the app.
local function check_trigger(name, options)
  core.check_name(3, name, triggers, "trigger")
  core.check_only(3, options, allowed[name] or {}, name)
  core.check_range(3, options.every, 1, 1000000, "every")
  if options.activity then core.check_name(3, options.activity, activities, "activity") end
  return {trigger = name, every = name == "steps" and (options.every or 1) or nil, activity = options.activity}
end

function sensors.is_available(sensor)
  check_sensor(sensor)
  return core.app(2, "available", {sensor = sensor}) == true
end

function sensors.read(sensor)
  check_sensor(sensor)
  return core.reading(1, "read", {sensor = sensor})
end

function sensors.watch(sensor, on_event, rate)
  check_sensor(sensor)
  core.check_range(2, rate, 0.1, 100, "rate")
  return core.listen(1, "watch", {sensor = sensor, rate = rate or 10}, on_event)
end

function sensors.on(trigger, on_event, options)
  return core.listen(1, "on", check_trigger(trigger, options), on_event)
end

function sensors.wait_for(trigger, timeout, options)
  local request = check_trigger(trigger, options)
  request.timeout = timeout
  return core.reading(1, "wait", request)
end

function sensors.steps(from, to)
  if from and to and from > to then error("'from' must be an earlier time than 'to'", 2) end
  return core.app(1, "steps", {from = from, to = to})
end

function sensors.record(sensor, options)
  local name = sensor
  check_sensor(name)
  check_measures(name, "record")
  core.check_range(2, options.seconds, 0.1, 3600, "seconds")
  core.check_range(2, options.rate, 0.1, 100, "rate")
  local path = options.save
  if path then
    -- Better now than after the recording.
    local full, reason, code = resolve(path, true)
    if not full then return nil, reason, code end
  end
  local readings, reason, code = core.app(2, "record", {
    sensor = name, seconds = options.seconds or 5, rate = options.rate or 50,
  })
  if not readings then return nil, reason, code end
  -- These have a third time, from the first of them.
  local first = readings[1] and readings[1].time
  for _, reading in ipairs(readings) do
    local time = ((reading.time - first) * 10000 + 0.5) // 1 / 10000
    core.timed(reading).time = time
  end
  if path then
    local columns = {"time"}
    for _, field in ipairs(fields_of(name)) do columns[#columns + 1] = field end
    if not fields[name] then columns[#columns + 1] = "total" end
    if name == "compass" then columns[#columns + 1] = "accuracy" end
    local lines = {}
    local header = ""
    for i, column in ipairs(columns) do header = header .. (i > 1 and "," or "") .. column end
    lines[1] = header .. "\n"
    for i, reading in ipairs(readings) do
      local line = ""
      for j, column in ipairs(columns) do line = line .. (j > 1 and "," or "") .. reading[column] end
      lines[i + 1] = line .. "\n"
    end
    local written, wrong, kind = write(path, lines)
    if not written then return nil, wrong, kind end
  end
  return readings
end

function sensors.graph(sensor, seconds)
  local name = sensor
  check_sensor(name)
  check_measures(name, "graph")
  core.check_range(2, seconds, 1, 60, "seconds")
  return core.graph(1, {
    title = name, unit = units[name][1], smallest = units[name][2],
    series = fields_of(name), seconds = seconds or 10,
    low = name == "compass" and 0 or nil, high = name == "compass" and 360 or nil,
    step = name == "compass" and 90 or nil,
    around = name == "pressure", digits = name == "pressure" and 2 or 1,
    subscribe = function(fn)
      return core.listen(2, "watch", {sensor = name, rate = 30}, fn)
    end,
  })
end

return sensors, core.dispatch, core.idle
