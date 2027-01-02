-- sound.lua
-- The 'sound' library: the microphone (loudness, pitch, recognizing sounds,
-- triggers such as a clap, recording), playing sound files, and beeps.
--
-- This file is compiled into the runtime (sound_script.h, made by
-- Scripts/embed-lua.py) and runs once per Lua state, with the same
-- arguments and results as sensors.lua.

local core, resolve = ...

local type, pairs, error = type, pairs, error

-- What cannot be done is returned as nil, a reason and a code; see core.app
-- for the levels of errors.
local sound = {}

-- The triggers, with the options that each has.
local triggers = {"clap", "loud", "whistle", "sound"}
local trigger_options = {
  clap = {level = true},
  loud = {level = true},
  whistle = {level = true},
  sound = {name = true, confidence = true, gap = true},
}
local levels = {clap = -30, loud = -20, whistle = -45}

local function check_trigger(name, options)
  core.check_name(3, name, triggers, "sound trigger")
  core.check_only(3, options, trigger_options[name], name)
  core.check_range(3, options.level, -120, 0, "level")
  core.check_range(3, options.confidence, 0, 1, "confidence")
  core.check_range(3, options.gap, 0.5, 3600, "gap")
  if name == "sound" and options.name == nil then
    error("the trigger 'sound' needs a 'name', such as \"dog bark\"", 3)
  end
  local fields = {trigger = name, level = levels[name]}
  for option, value in pairs(options) do fields[option] = value end
  return fields
end

-- sound.authorize()
function sound.authorize()
  return core.test(1, "authorize")
end

-- sound.level()
function sound.level()
  return core.app(1, "level")
end

function sound.watch(on_event, rate)
  core.check_range(2, rate, 0.1, 100, "rate")
  return core.listen(1, "watch", {rate = rate or 10}, on_event)
end

function sound.on(trigger, on_event, options)
  return core.listen(1, "on", check_trigger(trigger, options), on_event)
end

function sound.wait_for(trigger, timeout, options)
  local fields = check_trigger(trigger, options)
  fields.timeout = timeout
  return core.reading(1, "wait", fields)
end

function sound.pitch(level)
  core.check_range(2, level, -120, 0, "level")
  return core.reading(1, "pitch", {level = level})
end

function sound.watch_pitch(on_event, rate, level)
  core.check_range(2, rate, 0.1, 30, "rate")
  core.check_range(2, level, -120, 0, "level")
  return core.listen(1, "watch_pitch", {rate = rate, level = level}, on_event)
end

-- What a file holds, or without one, what the microphone hears.
function sound.classify(path, seconds, confidence)
  core.check_range(2, seconds, 1, 60, "seconds")
  core.check_range(2, confidence, 0, 1, "confidence")
  local full
  if path then
    if seconds then error("'seconds' is for the microphone, not for a file", 2) end
    local reason, code
    full, reason, code = resolve(path, false)
    if not full then return nil, reason, code end
  end
  return core.app(1, "classify", {path = full, name = path, seconds = seconds, confidence = confidence})
end

function sound.watch_sounds(on_event, confidence)
  core.check_range(2, confidence, 0, 1, "confidence")
  return core.listen(1, "watch_sounds", {confidence = confidence}, on_event)
end

-- sound.names()
function sound.names()
  return core.app(1, "names")
end

function sound.record(path, seconds, overwrite)
  core.check_range(2, seconds, 0.1, 3600, "seconds")
  local name, full, code = core.output(2, resolve, path, "recording")
  if not name then return nil, full, code end
  return core.app(1, "record", {path = full, name = name, seconds = seconds or 5, overwrite = overwrite})
end

function sound.start_recording(path, overwrite)
  local name, full, code = core.output(2, resolve, path, "recording")
  if not name then return nil, full, code end
  return core.app(1, "start_recording", {path = full, name = name, overwrite = overwrite})
end

-- sound.recording(): {path = , elapsed = } while there is one, or nil.
function sound.recording()
  return core.app(1, "recording")
end

-- sound.stop_recording()
function sound.stop_recording()
  return core.app(1, "stop_recording")
end

function sound.play(path, wait)
  local full, reason, code = resolve(path, false)
  if not full then return nil, reason, code end
  return core.act(1, "play", {path = full, name = path, wait = wait ~= false})
end

local tones = {"soft", "pure", "triangle", "square", "sawtooth"}

-- The pitch is a note, such as "C5" or "F#4", or in hertz.
function sound.beep(pitch, seconds, options)
  if options.tone then core.check_name(2, options.tone, tones, "tone") end
  if type(pitch) == "number" then core.check_range(2, pitch, 20, 20000, "pitch") end
  core.check_range(2, seconds, 0.01, 30, "seconds")
  core.check_range(2, options.volume, 0, 1, "volume")
  return core.act(1, "beep", {pitch = pitch, seconds = seconds, tone = options.tone, volume = options.volume,
                               wait = options.wait ~= false})
end

-- sound.stop_playing()
function sound.stop_playing()
  return core.act(1, "stop_playing")
end

function sound.graph(seconds)
  core.check_range(2, seconds, 1, 60, "seconds")
  return core.graph(1, {
    title = "Loudness", unit = "decibels (0 is the loudest)", low = -80, high = 0,
    series = {"level"}, seconds = seconds or 10,
    subscribe = function(fn) return core.listen(2, "watch", {rate = 30}, fn) end,
  })
end

return sound, core.dispatch, core.idle
