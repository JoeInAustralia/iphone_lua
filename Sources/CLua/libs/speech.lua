-- speech.lua
-- The 'speech' library: reading text aloud.
--
-- This file is compiled into the runtime (speech_script.h, made by
-- Scripts/embed-lua.py) and runs once per Lua state, with the same
-- arguments and results as sensors.lua.

local core = ...

-- Calls are in parentheses where they return, so that they are not tail
-- calls: errors count the levels to the line of the script.
local speech = {}

function speech.say(text, options)
  core.check_range(2, options.speed, 0.25, 4, "speed")
  core.check_range(2, options.pitch, 0.5, 2, "pitch")
  core.check_range(2, options.volume, 0, 1, "volume")
  core.app(2, "say", {
    text = text, voice = options.voice, language = options.language, speed = options.speed or 1,
    pitch = options.pitch or 1, volume = options.volume or 1, wait = options.wait ~= false,
  })
end

function speech.stop()
  core.app(2, "stop")
end

function speech.speaking()
  return core.app(2, "speaking") == true
end

function speech.voices(language)
  return (core.app(2, "voices", {language = language}))
end

return speech, core.dispatch, core.idle
