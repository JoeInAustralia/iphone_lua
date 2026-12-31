-- vision.lua
-- The 'vision' library: what is in a picture or in front of the camera
-- (text, objects, faces, animals, bodies and hands), and triggers for
-- things that come into view.
--
-- This file is compiled into the runtime (vision_script.h, made by
-- Scripts/embed-lua.py) and runs once per Lua state, with the same
-- arguments and results as sensors.lua.

local core, resolve = ...

local type, ipairs, pairs, error = type, ipairs, pairs, error

-- What cannot be done is returned as nil, a reason and a code; see core.app
-- for the levels of errors.
local vision = {}

-- What can be watched: the names of the functions that look for it.
local sights = {"text", "classify", "faces", "animals", "bodies", "hands"}

-- The triggers, with the options that each has beside 'gap' and 'area'
-- (what the whole picture shows has no place in it).
local triggers = {"text", "object", "face", "animal", "body", "hand"}
local trigger_options = {
  text = {gap = true, area = true, text = true, languages = true, fast = true},
  object = {gap = true, name = true, confidence = true},
  face = {gap = true, area = true, count = true},
  animal = {gap = true, area = true, name = true, count = true},
  body = {gap = true, area = true, count = true},
  hand = {gap = true, area = true, side = true, fingers = true, count = true},
}


-- {======================================================
-- Checks. Called by the library's functions, whose caller gets the errors.
-- =======================================================

-- Checks what 'text' and 'classify' can be told.
local function check_reading(level, options)
  core.check_range(level + 1, options.confidence, 0, 1, "confidence")
  for _, language in ipairs(options.languages or {}) do
    if type(language) ~= "string" then
      error("'languages' must hold strings, such as \"fr\", not " .. type(language), level + 1)
    end
  end
end

local function check_trigger(name, options)
  core.check_name(3, name, triggers, "vision trigger")
  core.check_only(3, options, trigger_options[name], name)
  check_reading(3, options)
  core.check_range(3, options.gap, 0.5, 3600, "gap")
  core.check_range(3, options.count, 1, 100, "count")
  core.check_range(3, options.fingers, 0, 5, "fingers")
  if name == "object" and options.name == nil then
    error("the trigger 'object' needs a 'name', such as \"cup\"", 3)
  end
  if name == "animal" and options.name then core.check_name(3, options.name, {"cat", "dog"}, "animal") end
  if options.side then core.check_name(3, options.side, {"left", "right"}, "side") end
  local fields = {trigger = name}
  for option, value in pairs(options) do fields[option] = value end
  fields.area = core.check_area(3, options.area)
  return fields
end

-- }======================================================


-- Looks for something in a file, an image of 'graphics', or what the camera
-- sees when there is no picture.
local function look(level, sight, picture, options)
  check_reading(level + 1, options)
  local fields = {sight = sight, languages = options.languages, fast = options.fast, confidence = options.confidence}
  local bytes
  if type(picture) == "userdata" then
    bytes = picture:encode()
    fields.has_image = true
  elseif picture then
    local full, reason, code = resolve(picture, false)
    if not full then return nil, reason, code end
    fields.path, fields.name = full, picture
  end
  return core.app(level, "look", fields, bytes)
end

function vision.text(picture, options)
  local lines, reason, code = look(2, "text", picture, options)
  if not lines then return nil, reason, code end
  local text = ""
  for i, line in ipairs(lines) do text = text .. (i > 1 and "\n" or "") .. line.text end
  return text, lines
end

function vision.classify(picture, options)
  return look(1, "classify", picture, options)
end

function vision.faces(picture, options)
  return look(1, "faces", picture, options)
end

function vision.animals(picture, options)
  return look(1, "animals", picture, options)
end

function vision.bodies(picture, options)
  return look(1, "bodies", picture, options)
end

function vision.hands(picture, options)
  return look(1, "hands", picture, options)
end

-- vision.names()
function vision.names()
  return core.app(1, "names")
end

-- vision.languages()
function vision.languages()
  return core.app(1, "languages")
end

function vision.on(trigger, on_event, options)
  return core.listen(1, "on", check_trigger(trigger, options), on_event)
end

function vision.wait_for(trigger, timeout, options)
  local fields = check_trigger(trigger, options)
  fields.timeout = timeout
  return core.reading(1, "wait", fields)
end

function vision.watch(sight, on_event, options)
  core.check_name(2, sight, sights, "way to look:")
  local text = sight == "text"
  core.check_only(2, options, {rate = true, languages = text, fast = text, confidence = not text}, sight)
  check_reading(2, options)
  core.check_range(2, options.rate, 0.1, 30, "rate")
  return core.listen(1, "watch", {sight = sight, rate = options.rate, languages = options.languages,
                                  fast = options.fast, confidence = options.confidence}, on_event)
end

return vision, core.dispatch, core.idle
