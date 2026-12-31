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

local function check_level(name, level)
  core.check_name(3, name, triggers, "sound trigger")
  core.check_range(3, level, -120, 0, "level")
  return level or name == "clap" and -30 or -20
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

function sound.watch(on_event, rate)
  core.check_range(2, rate, 0.1, 100, "rate")
  return (core.listen(2, "watch", {rate = rate or 10}, on_event))
end

function sound.on(trigger, on_event, level)
  return (core.listen(2, "on", {trigger = trigger, level = check_level(trigger, level)}, on_event))
end

function sound.wait_for(trigger, timeout, level)
  return (core.app(2, "wait", {trigger = trigger, level = check_level(trigger, level), timeout = timeout}))
end

function sound.record(path, seconds)
  core.check_range(2, seconds, 0.1, 3600, "seconds")
  core.app(2, "record", {path = resolved(path, true), name = path, seconds = seconds or 5})
  return path
end

function sound.start_recording(path)
  core.app(2, "start_recording", {path = resolved(path, true), name = path})
end

-- sound.stop_recording()
function sound.stop_recording()
  return (core.app(2, "stop_recording"))
end

function sound.play(path, wait)
  core.app(2, "play", {path = resolved(path, false), name = path, wait = wait ~= false})
end

local tones = {"soft", "pure", "triangle", "square", "sawtooth"}

-- The pitch is a note, such as "C5" or "F#4", or in hertz.
function sound.beep(pitch, seconds, options)
  if options.tone then core.check_name(2, options.tone, tones, "tone") end
  if type(pitch) == "number" then core.check_range(2, pitch, 20, 20000, "pitch") end
  core.check_range(2, seconds, 0.01, 30, "seconds")
  core.check_range(2, options.volume, 0, 1, "volume")
  core.app(2, "beep", {pitch = pitch, seconds = seconds, tone = options.tone, volume = options.volume,
                       wait = options.wait ~= false})
end

-- sound.stop_playing()
function sound.stop_playing()
  core.app(2, "stop_playing")
end

function sound.graph(seconds)
  core.check_range(2, seconds, 1, 60, "seconds")
  core.graph(2, {
    title = "Loudness", unit = "decibels (0 is the loudest)", low = -80, high = 0,
    series = {"level"}, seconds = seconds or 10,
    subscribe = function(fn) return (core.listen(4, "watch", {rate = 30}, fn)) end,
  })
end

return sound, core.dispatch, core.idle
