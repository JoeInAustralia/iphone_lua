-- vision.lua
-- The 'vision' library: what is in a picture or in front of the camera
-- (text, objects, faces, animals, bodies and hands), and triggers for
-- things that come into view.
--
-- This file is compiled into the runtime (vision_script.h, made by
-- Scripts/embed-lua.py) and runs once per Lua state, with the same
-- arguments and results as sensors.lua.

local core, resolve = ...

local type, ipairs, pairs, error, tostring = type, ipairs, pairs, error, tostring

-- Calls are in parentheses where they return, so that they are not tail
-- calls: errors count the levels to the line of the script.
local vision = {}

-- What can be watched: the names of the functions that look for it.
local sights = {"text", "classify", "faces", "animals", "bodies", "hands"}

-- The triggers, with the options that each has beside 'area' and 'gap'.
local triggers = {"text", "object", "face", "animal", "body", "hand"}
local trigger_options = {
  text = {text = "string", languages = "table", fast = "boolean"},
  object = {name = "string", confidence = "number"},
  face = {count = "number"},
  animal = {name = "string", count = "number"},
  body = {count = "number"},
  hand = {side = "string", fingers = "number", count = "number"},
}


-- {======================================================
-- Checks. Called by the library's functions, whose caller gets the errors.
-- =======================================================

local function check_whole(value, low, high, what)
  if value == nil then return end
  if value % 1 ~= 0 then error(what .. " must be a whole number, not " .. value, 4) end
  core.check_range(4, value, low, high, what)
end

-- Checks what 'text' and 'classify' can be told.
local function check_reading(level, options)
  core.check_range(level + 1, options.confidence, 0, 1, "option 'confidence'")
  for _, language in ipairs(options.languages or {}) do
    if type(language) ~= "string" then
      error("option 'languages' must hold strings, such as \"fr\", not " .. type(language), level + 1)
    end
  end
end

-- The options that looking for something has.
local function allowed_for(sight)
  if sight == "text" then return {languages = "table", fast = "boolean"} end
  return {confidence = "number"}
end

local function check_trigger(name, options, fn, index)
  core.check(3, name, "string", 1, fn)
  core.check_name(3, name, triggers, "vision trigger")
  core.check(3, options, "table", index, fn, true)
  options = options or {}
  local allowed = {gap = "number"}
  -- What the whole picture shows has no place in it.
  if name ~= "object" then allowed.area = "table" end
  for option, kind in pairs(trigger_options[name]) do allowed[option] = kind end
  core.check_options(3, options, allowed, fn)
  check_reading(3, options)
  core.check_range(3, options.gap, 0.5, 3600, "option 'gap'")
  check_whole(options.count, 1, 100, "option 'count'")
  check_whole(options.fingers, 0, 5, "option 'fingers'")
  if name == "object" and options.name == nil then
    error("the trigger 'object' needs a name, as in {name = \"cup\"}", 3)
  end
  if name == "animal" and options.name then core.check_name(3, options.name, {"cat", "dog"}, "animal") end
  if options.side then core.check_name(3, options.side, {"left", "right"}, "side") end
  local fields = {trigger = name}
  for option, value in pairs(options) do fields[option] = value end
  fields.area = core.check_area(3, options.area, fn)
  return fields
end

-- }======================================================


-- Looks for something in a file, an image of 'graphics', or what the camera
-- sees when there is no picture.
local function look(sight, picture, options, fn)
  if type(picture) == "table" and options == nil then picture, options = nil, picture end
  core.check(3, options, "table", 2, fn, true)
  options = options or {}
  core.check_options(3, options, allowed_for(sight), fn)
  check_reading(3, options)
  local fields = {sight = sight, languages = options.languages, fast = options.fast, confidence = options.confidence}
  local bytes
  if type(picture) == "userdata" and picture.encode then
    bytes = picture:encode("png")
    fields.has_image = true
  elseif type(picture) == "string" then
    local full, message = resolve(picture, false)
    if not full then error(message, 3) end
    fields.path, fields.name = full, picture
  elseif picture ~= nil then
    error("bad argument #1 to '" .. fn .. "' (path or image expected, got " .. type(picture) .. ")", 3)
  end
  return (core.app(3, "look", fields, bytes))
end

-- vision.text([picture [, options]])
function vision.text(picture, options)
  local lines = look("text", picture, options, "text")
  local text = ""
  for i, line in ipairs(lines) do text = text .. (i > 1 and "\n" or "") .. line.text end
  return text, lines
end

-- vision.classify([picture [, options]])
function vision.classify(picture, options)
  return (look("classify", picture, options, "classify"))
end

-- vision.faces([picture [, options]])
function vision.faces(picture, options)
  return (look("faces", picture, options, "faces"))
end

-- vision.animals([picture [, options]])
function vision.animals(picture, options)
  return (look("animals", picture, options, "animals"))
end

-- vision.bodies([picture [, options]])
function vision.bodies(picture, options)
  return (look("bodies", picture, options, "bodies"))
end

-- vision.hands([picture [, options]])
function vision.hands(picture, options)
  return (look("hands", picture, options, "hands"))
end

-- vision.names()
function vision.names()
  return (core.app(2, "names"))
end

-- vision.languages()
function vision.languages()
  return (core.app(2, "languages"))
end

-- vision.on(trigger, fn [, options])
function vision.on(trigger, fn, options)
  local fields = check_trigger(trigger, options, "on", 3)
  core.check(2, fn, "function", 2, "on")
  return (core.listen(2, "on", fields, fn))
end

-- vision.wait_for(trigger [, seconds [, options]])
function vision.wait_for(trigger, seconds, options)
  local fields = check_trigger(trigger, options, "wait_for", 3)
  core.check(2, seconds, "number", 2, "wait_for", true)
  fields.timeout = seconds
  return (core.app(2, "wait", fields))
end

-- vision.watch(sight, fn [, options])
function vision.watch(sight, fn, options)
  core.check(2, sight, "string", 1, "watch")
  core.check_name(2, sight, sights, "way to look:")
  core.check(2, fn, "function", 2, "watch")
  core.check(2, options, "table", 3, "watch", true)
  options = options or {}
  local allowed = allowed_for(sight)
  allowed.rate = "number"
  core.check_options(2, options, allowed, "watch")
  check_reading(2, options)
  core.check_range(2, options.rate, 0.1, 30, "the rate")
  return (core.listen(2, "watch", {sight = sight, rate = options.rate, languages = options.languages,
                                   fast = options.fast, confidence = options.confidence}, fn))
end

return vision, core.dispatch, core.idle
