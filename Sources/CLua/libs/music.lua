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

-- What cannot be done is returned as nil, a reason and a code; see core.app
-- for the levels of errors.
local music = {}

-- How one tune is played.
local track_options = {
  volume = "number", length = "number", octave = "number", transpose = "number",
  start = "number", repeats = "number",
}
-- How everything is played.
local song_options = {tempo = "number", volume = "number", repeats = "number", loop = "boolean"}

local instruments = {"piano", "guitar", "bass", "organ", "strings", "flute", "brass", "bells", "music_box",
                     "marimba", "synth", "drums"}
-- What music.instrument made, for the app.
local made = setmetatable({}, {__mode = "k"})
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
  core.check_range(level, options.volume, 0, 1, "volume")
  core.check_range(level, options.tempo, 10, 500, "tempo")
  core.check_range(level, options.length, 0.01, 64, "length")
  core.check_range(level, options.octave, 0, 9, "octave")
  core.check_range(level, options.transpose, -96, 96, "transpose")
  core.check_range(level, options.start, 0, 10000, "start")
  core.check_range(level, options.repeats, 1, 10000, "repeats")
  if options.octave and not is_whole(options.octave) then error("'octave' must be a whole number", level) end
  if options.repeats and not is_whole(options.repeats) then error("'repeats' must be a whole number", level) end
end

local function check_instrument(level, value)
  if value == nil or made[value] then return end
  if type(value) ~= "string" then
    error("'instrument' must be a name or what music.instrument gives, not a " .. type(value), level + 1)
  end
  core.check_name(level + 1, value, instruments, "instrument")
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
  core.check_range(level, beats, 0.01, 1000, "beats")
  core.check_range(level, item.volume, 0, 1, "volume")
  return {notes = list, beats = beats, volume = item.volume}
end

-- The fields of a track for the app. 'options' says how to play it.
local function track_of(level, tune, options)
  level = level + 1
  local track = {}
  for name in pairs(track_options) do track[name] = options[name] end
  track.instrument = made[options.instrument or false] or options.instrument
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
-- with 'tracks'.
local function song_of(level, tune, options)
  level = level + 1
  if tune == nil then
    error("there is no tune: give one, as in music.play(\"C4 E4 G4\"), or 'tracks'", level)
  end
  local is_song = type(tune) == "table" and tune.tracks ~= nil
  if is_song then
    for key in pairs(options) do
      if key == "instrument" or track_options[key] and not song_options[key] then
        error("'" .. key .. "' goes in each of a song's tracks", level)
      end
    end
  else
    check_instrument(level, options.instrument)
  end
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
        if key ~= "tune" and key ~= "instrument" then
          if track_options[key] == nil then error("a track has no field '" .. tostring(key) .. "'", level) end
          if type(value) ~= track_options[key] then
            error("'" .. key .. "' must be a " .. track_options[key] .. ", not a " .. type(value), level)
          end
        end
      end
      check_instrument(level, track.instrument)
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
  return core.act(1, "stop", {id = facts_of(self, "stop").id})
end

-- playback:is_playing()
function methods:is_playing()
  local known = facts_of(self, "is_playing")
  local seconds = core.app(2, "position", {id = known.id})
  return seconds ~= nil and (known.loops or seconds < known.seconds)
end

function methods:playing()
  error("playback:playing is now playback:is_playing", 2)
end

-- playback:beat()
function methods:beat()
  local known = facts_of(self, "beat")
  local seconds = core.app(2, "position", {id = known.id})
  if seconds == nil or not known.loops and seconds >= known.seconds then return nil end
  return seconds / known.seconds * known.beats % known.beats
end

function music.play(tune, options)
  local song = song_of(2, tune, options)
  song.wait = options.wait ~= false
  local known, reason, code = core.app(2, "play", song)
  if not known then return nil, reason, code end
  known.loops = song.loop == true
  local playback = setmetatable({}, meta)
  facts[playback] = known
  return playback
end

-- music.stop()
function music.stop()
  return core.act(1, "stop")
end

function music.save(tune, path, options)
  local song = song_of(2, tune, options)
  if song.loop then error("music that never ends cannot be saved; use 'repeats'", 2) end
  local full, reason, code = resolve(path, true)
  if not full then return nil, reason, code end
  song.path, song.name = full, path
  return core.app(1, "save", song)
end

function music.length(tune, options)
  return core.app(1, "length", song_of(2, tune, options))
end

-- }======================================================


-- {======================================================
-- Notes
-- =======================================================

function music.chord(name, octave)
  core.check_range(2, octave, 0, 8, "octave")
  return core.app(1, "chord", {name = name, octave = octave})
end

function music.scale(root, type, octaves)
  core.check_range(2, octaves, 1, 8, "octaves")
  return core.app(1, "scale", {name = root, type = type or "major", octaves = octaves})
end

function music.number(note)
  return core.app(1, "number", {name = note})
end

function music.name(number)
  core.check_range(2, number, 12, 127, "number")
  return core.app(1, "name", {number = number})
end

function music.pitch(note)
  if type(note) == "number" then core.check_range(2, note, 12, 127, "note") end
  return core.app(1, "pitch", {note = note})
end

local function copy(list)
  local new = {}
  for i, name in ipairs(list) do new[i] = name end
  return new
end

-- music.drums()
function music.drums() return copy(drums) end

-- }======================================================


-- {======================================================
-- Instruments of the script
-- =======================================================

local instrument_meta = {__name = "music.instrument"}

local function is_font(path) return (core.app(3, "is_font", {name = path})) end

function music.instruments(path)
  if path == nil then return copy(instruments) end
  if not is_font(path) then error("'" .. path .. "' is not a SoundFont (.sf2) file", 2) end
  local full, reason, code = resolve(path, false)
  if not full then return nil, reason, code end
  return core.app(1, "presets", {path = full, name = path})
end

-- The options of music.instrument for a SoundFont, and its name; or nil, a
-- reason and a code.
local function font_of(level, path, options)
  level = level + 1
  core.check_range(level, options.program, 0, 127, "program")
  core.check_range(level, options.bank, 0, 16383, "bank")
  local full, reason, code = resolve(path, false)
  if not full then return nil, reason, code end
  local request = {file = path, font = full, name = options.name, program = options.program,
                   bank = options.bank}
  local found
  found, reason, code = core.app(level, "instrument", request)
  if not found then return nil, reason, code end
  request.program, request.bank = found.program, found.bank
  return request, found.name
end

-- The same for recordings: 'files' has their paths, by note or drum.
local function recordings_of(level, files, options)
  level = level + 1
  local loop = options.loop
  if loop ~= nil and type(loop) ~= "boolean" then
    if type(loop) ~= "table" or type(loop[1]) ~= "number" or type(loop[2]) ~= "number" or #loop ~= 2 then
      error("'loop' must be true or where to start and end, in seconds, as in {0.5, 1.2}", level)
    end
    if loop[1] < 0 or loop[1] >= loop[2] then error("'loop' must start before it ends", level) end
  end
  core.check_range(level, options.release, 0, 10, "release")
  local list = {}
  for note, path in pairs(files) do
    if type(path) ~= "string" then
      error("a recording must be the path of a file, as in {C4 = \"low.wav\"}, not a " .. type(path), level)
    end
    if type(note) == "number" then
      core.check_range(level, note, 12, 127, "note")
    elseif note ~= false and type(note) ~= "string" then
      error("recordings need the name of a note or drum, as in {C4 = \"low.wav\"}", level)
    end
    local full, reason, code = resolve(path, false)
    if not full then return nil, reason, code end
    list[#list + 1] = {path = full, file = path, note = note or nil}
  end
  if #list == 0 then error("there are no recordings", level) end
  local request = {recordings = list, loop = loop, release = options.release}
  local _, reason, code = core.app(level, "instrument", request)
  if code then return nil, reason, code end
  return request
end

local for_fonts = {name = true, program = true, bank = true}
local for_recordings = {note = true, loop = true, release = true}

-- music.instrument: from a SoundFont or a recording (path), or from several
-- recordings by note.
function music.instrument(path, recordings, options)
  if (path == nil) == (recordings == nil) then
    error("music.instrument needs " .. (path and "'path' or 'recordings', not both" or "a 'path' or 'recordings'"), 2)
  end
  local font = path and is_font(path)
  for key in pairs(options) do
    if not (font and for_fonts or for_recordings)[key] or key == "note" and recordings then
      error("music.instrument: '" .. key .. "' is only for " ..
            (font and "recordings" or key == "note" and "a single recording" or "SoundFonts (.sf2)"), 2)
    end
  end
  local request, name, code
  if font then
    request, name, code = font_of(2, path, options)
  else
    -- Without a note, the file may say which it is.
    request, name, code = recordings_of(2, recordings or {[options.note or false] = path}, options)
  end
  if not request then return nil, name, code end
  name = name or path or "recordings"
  local instrument = setmetatable({name = name}, instrument_meta)
  made[instrument] = request
  return instrument
end

-- }======================================================

return music, core.dispatch, core.idle
