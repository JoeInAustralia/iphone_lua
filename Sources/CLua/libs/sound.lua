-- sound.lua
-- The 'sound' library: the microphone (loudness, triggers such as a clap,
-- recording), playing sound files, and beeps.
--
-- This file is compiled into the runtime (sound_script.h, made by
-- Scripts/embed-lua.py) and runs once per Lua state, with the same
-- arguments and results as sensors.lua.

local core, resolve = ...

local type, error = type, error

-- Calls are in parentheses where they return, so that they are not tail
-- calls: errors count the levels to the line of the script.
local sound = {}

local triggers = {"clap", "loud"}

local function check_trigger(name, options, fn, index)
  core.check(3, name, "string", 1, fn)
  core.check_name(3, name, triggers, "sound trigger")
  core.check(3, options, "table", index, fn, true)
  options = options or {}
  core.check_options(3, options, {level = "number"}, fn)
  core.check_range(3, options.level, -120, 0, "option 'level'")
  return options.level or name == "clap" and -30 or -20
end

local function resolved(path, writing)
  local full, message = resolve(path, writing)
  if not full then error(message, 3) end
  return full
end

-- sound.authorize()
function sound.authorize()
  return core.app(2, "authorize") == true
end

-- sound.level()
function sound.level()
  return (core.app(2, "level"))
end

-- sound.watch(fn [, rate])
function sound.watch(fn, rate)
  core.check(2, fn, "function", 1, "watch")
  core.check(2, rate, "number", 2, "watch", true)
  core.check_range(2, rate, 0.1, 100, "the rate")
  return (core.listen(2, "watch", {rate = rate or 10}, fn))
end

-- sound.on(trigger, fn [, options])
function sound.on(trigger, fn, options)
  local level = check_trigger(trigger, options, "on", 3)
  core.check(2, fn, "function", 2, "on")
  return (core.listen(2, "on", {trigger = trigger, level = level}, fn))
end

-- sound.wait_for(trigger [, seconds [, options]])
function sound.wait_for(trigger, seconds, options)
  local level = check_trigger(trigger, options, "wait_for", 3)
  core.check(2, seconds, "number", 2, "wait_for", true)
  return (core.app(2, "wait", {trigger = trigger, level = level, timeout = seconds}))
end

-- sound.record(path [, seconds])
function sound.record(path, seconds)
  core.check(2, path, "string", 1, "record")
  core.check(2, seconds, "number", 2, "record", true)
  core.check_range(2, seconds, 0.1, 3600, "seconds")
  core.app(2, "record", {path = resolved(path, true), name = path, seconds = seconds or 5})
  return path
end

-- sound.start_recording(path)
function sound.start_recording(path)
  core.check(2, path, "string", 1, "start_recording")
  core.app(2, "start_recording", {path = resolved(path, true), name = path})
end

-- sound.stop_recording()
function sound.stop_recording()
  return (core.app(2, "stop_recording"))
end

-- sound.play(path [, wait])
function sound.play(path, wait)
  core.check(2, path, "string", 1, "play")
  core.check(2, wait, "boolean", 2, "play", true)
  core.app(2, "play", {path = resolved(path, false), name = path, wait = wait ~= false})
end

local tones = {"soft", "pure", "triangle", "square", "sawtooth"}

-- sound.beep([pitch [, seconds [, options]]])
-- The pitch is a note, such as "C5" or "F#4", or in hertz.
function sound.beep(pitch, seconds, options)
  if pitch ~= nil and type(pitch) ~= "number" and type(pitch) ~= "string" then
    error("bad argument #1 to 'beep' (a note such as \"C5\" or a number expected, got " .. type(pitch) .. ")", 2)
  end
  core.check(2, seconds, "number", 2, "beep", true)
  core.check(2, options, "table", 3, "beep", true)
  options = options or {}
  core.check_options(2, options, {tone = "string", volume = "number", wait = "boolean"}, "beep")
  if options.tone then core.check_name(2, options.tone, tones, "tone") end
  if type(pitch) == "number" then core.check_range(2, pitch, 20, 20000, "the pitch") end
  core.check_range(2, seconds, 0.01, 30, "seconds")
  core.check_range(2, options.volume, 0, 1, "option 'volume'")
  core.app(2, "beep", {pitch = pitch, seconds = seconds, tone = options.tone, volume = options.volume,
                       wait = options.wait ~= false})
end

-- sound.stop_playing()
function sound.stop_playing()
  core.app(2, "stop_playing")
end

-- sound.graph([seconds])
function sound.graph(seconds)
  core.check(2, seconds, "number", 1, "graph", true)
  core.check_range(2, seconds, 1, 60, "seconds")
  core.graph(2, {
    title = "Loudness", unit = "decibels (0 is the loudest)", low = -80, high = 0,
    series = {"level"}, seconds = seconds or 10,
    subscribe = function(fn) return (core.listen(4, "watch", {rate = 30}, fn)) end,
  })
end

return sound, core.dispatch, core.idle
