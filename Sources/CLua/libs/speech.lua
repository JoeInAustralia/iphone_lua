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

local options_of_say = {
  voice = "string", language = "string", speed = "number", pitch = "number", volume = "number", wait = "boolean",
}

-- speech.say(text [, options])
function speech.say(text, options)
  core.check(2, text, "string", 1, "say")
  core.check(2, options, "table", 2, "say", true)
  options = options or {}
  core.check_options(2, options, options_of_say, "say")
  core.check_range(2, options.speed, 0.25, 4, "option 'speed'")
  core.check_range(2, options.pitch, 0.5, 2, "option 'pitch'")
  core.check_range(2, options.volume, 0, 1, "option 'volume'")
  core.app(2, "say", {
    text = text, voice = options.voice, language = options.language, speed = options.speed or 1,
    pitch = options.pitch or 1, volume = options.volume or 1, wait = options.wait ~= false,
  })
end

-- speech.stop()
function speech.stop()
  core.app(2, "stop")
end

-- speech.speaking()
function speech.speaking()
  return core.app(2, "speaking") == true
end

-- speech.voices([language])
function speech.voices(language)
  core.check(2, language, "string", 1, "voices", true)
  return (core.app(2, "voices", {language = language}))
end

return speech, core.dispatch, core.idle
