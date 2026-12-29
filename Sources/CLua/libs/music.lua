-- music.lua
-- The 'music' library: tunes written as text or as lists of notes, for one
-- instrument or several at once, played by the phone or saved as a file.
--
-- This file is compiled into the runtime (music_script.h, made by
-- Scripts/embed-lua.py) and runs once per Lua state, with the same
-- arguments and results as sensors.lua. The app reads the notes (Music.swift);
-- this only puts what the script gives into one form.

local core, resolve = ...

local type, pairs, ipairs, error, tostring, setmetatable =
      type, pairs, ipairs, error, tostring, setmetatable

-- Calls are in parentheses where they return, so that they are not tail
-- calls: errors count the levels to the line of the script.
local music = {}

-- How one tune is played.
local track_options = {
  instrument = "string", volume = "number", length = "number", octave = "number", transpose = "number",
  start = "number", repeats = "number",
}
-- How everything is played.
local song_options = {tempo = "number", volume = "number", repeats = "number", loop = "boolean"}

local instruments = {"piano", "guitar", "bass", "organ", "strings", "flute", "brass", "bells", "music_box",
                     "marimba", "synth", "drums"}
local drums = {"kick", "snare", "hat", "open_hat", "clap", "high_tom", "tom", "low_tom", "crash", "ride",
               "cowbell", "rim", "shaker"}


-- {======================================================
-- What to play
-- =======================================================

local function is_whole(value) return value % 1 == 0 end

-- Checks the options that songs, tracks and calls share. 'level' counts from
-- the caller of this function.
local function check_values(level, options)
  level = level + 1
  if options.instrument then core.check_name(level, options.instrument, instruments, "instrument") end
  core.check_range(level, options.volume, 0, 1, "'volume'")
  core.check_range(level, options.tempo, 10, 500, "'tempo'")
  core.check_range(level, options.length, 0.01, 64, "'length'")
  core.check_range(level, options.octave, 0, 9, "'octave'")
  core.check_range(level, options.transpose, -96, 96, "'transpose'")
  core.check_range(level, options.start, 0, 10000, "'start'")
  core.check_range(level, options.repeats, 1, 10000, "'repeats'")
  if options.octave and not is_whole(options.octave) then error("'octave' must be a whole number", level) end
  if options.repeats and not is_whole(options.repeats) then error("'repeats' must be a whole number", level) end
end

local function check_note(level, note)
  if type(note) ~= "string" and type(note) ~= "number" then
    error("a note must be a name such as \"C4\" or a number such as 60, not a " .. type(note), level + 1)
  end
  return note
end

-- An item of a list: a string or number as it is, and a table as {notes =
-- list, beats = n, volume = n}.
local function item_of(level, item)
  level = level + 1
  if type(item) ~= "table" then return (check_note(level, item)) end
  local notes, beats = item.note, item.beats
  if notes == nil then
    -- {"C4", 2} is a note and its beats, {"C4", "E4"} a chord.
    notes = item[1]
    if type(item[2]) == "number" then
      beats = beats or item[2]
    elseif item[2] ~= nil then
      notes = item
    end
  end
  for key in pairs(item) do
    if type(key) ~= "number" and key ~= "note" and key ~= "beats" and key ~= "volume" then
      error("a note has no field '" .. tostring(key) .. "' (use note, beats and volume)", level)
    end
  end
  local list = {}
  if type(notes) == "table" then
    for i, note in ipairs(notes) do list[i] = check_note(level, note) end
  else
    list[1] = check_note(level, notes)
  end
  if #list == 0 then error("a chord needs at least one note", level) end
  if beats ~= nil and type(beats) ~= "number" then error("'beats' must be a number, not a " .. type(beats), level) end
  if item.volume ~= nil and type(item.volume) ~= "number" then
    error("'volume' must be a number, not a " .. type(item.volume), level)
  end
  core.check_range(level, beats, 0.01, 1000, "'beats'")
  core.check_range(level, item.volume, 0, 1, "'volume'")
  return {notes = list, beats = beats, volume = item.volume}
end

-- The fields of a track for the app. 'options' says how to play it.
local function track_of(level, tune, options)
  level = level + 1
  local track = {}
  for name in pairs(track_options) do track[name] = options[name] end
  if type(tune) == "string" then
    track.items = {tune}
  elseif type(tune) == "table" then
    local items = {}
    for i, item in ipairs(tune) do items[i] = item_of(level, item) end
    if #items == 0 then error("the tune has no notes", level) end
    track.items = items
  else
    error("a tune must be a string such as \"C4 E4 G4\" or a list of notes, not " ..
          (tune == nil and "nil" or "a " .. type(tune)), level)
  end
  return track
end

-- The request for the app: 'tune' is a string, a list of notes, or a song
-- with 'tracks'. 'more' has the names of further options.
local function song_of(level, tune, options, name, more)
  level = level + 1
  core.check(level, options, "table", name == "save" and 3 or 2, name, true)
  options = options or {}
  local is_song = type(tune) == "table" and tune.tracks ~= nil
  local allowed = {}
  for key, kind in pairs(song_options) do allowed[key] = kind end
  for key, kind in pairs(more or {}) do allowed[key] = kind end
  if not is_song then
    for key, kind in pairs(track_options) do allowed[key] = kind end
  end
  core.check_options(level, options, allowed, name)
  check_values(level, options)

  local song = {tracks = {}}
  if is_song then
    if type(tune.tracks) ~= "table" or #tune.tracks == 0 then
      error("'tracks' must be a list of tracks, as in {tracks = {{tune = \"C4 E4\"}}}", level)
    end
    for key, value in pairs(tune) do
      if key ~= "tracks" then
        if song_options[key] == nil then error("a song has no field '" .. tostring(key) .. "'", level) end
        if type(value) ~= song_options[key] then
          error("'" .. key .. "' must be a " .. song_options[key] .. ", not a " .. type(value), level)
        end
        song[key] = value
      end
    end
    check_values(level, song)
    for i, track in ipairs(tune.tracks) do
      if type(track) ~= "table" then
        error("a track must be a table, as in {tune = \"C4 E4\", instrument = \"flute\"}", level)
      end
      for key, value in pairs(track) do
        if key ~= "tune" then
          if track_options[key] == nil then error("a track has no field '" .. tostring(key) .. "'", level) end
          if type(value) ~= track_options[key] then
            error("'" .. key .. "' must be a " .. track_options[key] .. ", not a " .. type(value), level)
          end
        end
      end
      check_values(level, track)
      song.tracks[i] = track_of(level, track.tune, track)
    end
    for key in pairs(song_options) do
      if options[key] ~= nil then song[key] = options[key] end
    end
  else
    -- One volume is enough, and repeating the tune repeats the song.
    for key in pairs(song_options) do song[key] = options[key] end
    local track = track_of(level, tune, options)
    track.volume, track.repeats = nil, nil
    song.tracks[1] = track
  end
  return song
end

-- }======================================================


-- {======================================================
-- Playing
-- =======================================================

local methods = {}
local meta = {__index = methods, __name = "music.playback"}
local facts = setmetatable({}, {__mode = "k"})

local function facts_of(playback, name)
  local known = facts[playback]
  if known == nil then
    error("bad self to '" .. name .. "' (a playback expected; call it with a colon, as in playback:" .. name .. "())", 3)
  end
  return known
end

-- playback:stop(): stopping twice is fine.
function methods:stop()
  core.app(2, "stop", {id = facts_of(self, "stop").id})
end

-- playback:playing()
function methods:playing()
  local known = facts_of(self, "playing")
  local seconds = core.app(2, "position", {id = known.id})
  return seconds ~= nil and (known.loops or seconds < known.seconds)
end

-- playback:beat()
function methods:beat()
  local known = facts_of(self, "beat")
  local seconds = core.app(2, "position", {id = known.id})
  if seconds == nil or not known.loops and seconds >= known.seconds then return nil end
  return seconds / known.seconds * known.beats % known.beats
end

-- music.play(tune [, options])
function music.play(tune, options)
  local song = song_of(2, tune, options, "play", {wait = "boolean"})
  song.wait = options == nil or options.wait ~= false
  local known = core.app(2, "play", song)
  known.loops = song.loop == true
  local playback = setmetatable({}, meta)
  facts[playback] = known
  return playback
end

-- music.stop()
function music.stop()
  core.app(2, "stop")
end

-- music.save(tune, path [, options])
function music.save(tune, path, options)
  core.check(2, path, "string", 2, "save")
  local song = song_of(2, tune, options, "save")
  if song.loop then error("music that never ends cannot be saved; use 'repeats'", 2) end
  local full, message = resolve(path, true)
  if not full then error(message, 2) end
  song.path, song.name = full, path
  core.app(2, "save", song)
  return path
end

-- music.length(tune [, options])
function music.length(tune, options)
  return (core.app(2, "length", song_of(2, tune, options, "length")))
end

-- }======================================================


-- {======================================================
-- Notes
-- =======================================================

-- music.chord(name [, octave])
function music.chord(name, octave)
  core.check(2, name, "string", 1, "chord")
  core.check(2, octave, "number", 2, "chord", true)
  core.check_range(2, octave, 0, 8, "the octave")
  if octave and not is_whole(octave) then error("the octave must be a whole number", 2) end
  return (core.app(2, "chord", {name = name, octave = octave}))
end

-- music.scale(root [, kind [, octaves]])
function music.scale(root, kind, octaves)
  core.check(2, root, "string", 1, "scale")
  core.check(2, kind, "string", 2, "scale", true)
  core.check(2, octaves, "number", 3, "scale", true)
  core.check_range(2, octaves, 1, 8, "the number of octaves")
  if octaves and not is_whole(octaves) then error("the number of octaves must be a whole number", 2) end
  return (core.app(2, "scale", {name = root, kind = kind or "major", octaves = octaves}))
end

-- music.number(note)
function music.number(note)
  core.check(2, note, "string", 1, "number")
  return (core.app(2, "number", {name = note}))
end

-- music.name(number)
function music.name(number)
  core.check(2, number, "number", 1, "name")
  core.check_range(2, number, 12, 127, "the number")
  return (core.app(2, "name", {number = number}))
end

-- music.pitch(note)
function music.pitch(note)
  if type(note) ~= "string" then
    core.check(2, note, "number", 1, "pitch")
    core.check_range(2, note, 12, 127, "the number")
  end
  return (core.app(2, "pitch", {note = note}))
end

local function copy(list)
  local new = {}
  for i, name in ipairs(list) do new[i] = name end
  return new
end

-- music.instruments()
function music.instruments() return copy(instruments) end

-- music.drums()
function music.drums() return copy(drums) end

-- }======================================================

return music, core.dispatch, core.idle
