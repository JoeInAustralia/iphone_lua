-- widgets.lua
-- The 'widgets' library: what the app's Home Screen widgets show.
--
-- A script hands over all the contents at once, as a list of entries, each
-- with the time it starts to show. The app keeps them, and iOS draws them
-- when their time comes, long after the script has ended. So nothing in
-- them can call back into the script: a button names an 'action' instead,
-- and tapping it runs the script again, with widgets.action() giving that
-- text.
--
-- This file is compiled into the runtime (widgets_script.h, made by
-- Scripts/embed-lua.py) and runs once per Lua state, with:
--   request(call, fields, payload)  calls the app; returns true and its
--                                   answer's value, or false, a reason and
--                                   its code (nil: the script is to blame)
--   encode(value)                   JSON
--   describe(widget)                a 'ui' widget as plain tables, or nil
--                                   and why it cannot be used; nil without
--                                   the 'ui' library
--   color(value)                    the text of a color, or nil
--   fail(reason, code)              returns nil, the reason and the code
-- Only the base library may be relied on.

local request, encode, describe, color, fail = ...

local type, pairs, ipairs, error, tostring = type, pairs, ipairs, error, tostring

local widgets = {}

local max_entries = 200
local sizes = {small = true, medium = true, large = true}

local function is_number(v)
  return type(v) == "number" and v == v and v ~= 1/0 and v ~= -1/0
end

-- Converts an entry: {contents, small = ..., medium = ..., large = ...,
-- at = ..., tap = ..., background = ...}. Returns the entry, or nil and what
-- is wrong.
local function convert(entry)
  if describe == nil then return nil, "the 'ui' library is not open" end
  if type(entry) ~= "table" then
    return nil, "expected a table such as {ui.label({...})}, got " .. type(entry)
  end
  if type(entry.type) == "string" and entry.id ~= nil then
    entry = {entry}   -- a widget by itself
  end
  local result, found = {}, false
  for key, value in pairs(entry) do
    if key == 1 or key == "contents" or sizes[key] then
      local tree, problem = describe(value)
      if tree == nil then return nil, problem end
      result[sizes[key] and key or "view"] = tree
      found = true
    elseif key == "at" then
      if not is_number(value) then
        return nil, "'at' must be a time in seconds since 1970, as date.parse and os.time give"
      end
      result.at = value
    elseif key == "tap" then
      if type(value) ~= "string" or value == "" then
        return nil, "'tap' must be a script's name or a web address, got " .. type(value)
      end
      result.tap = value
    elseif key == "background" then
      result.background = color(value)
      if result.background == nil then return nil, "'background' must be a color, got " .. type(value) end
    elseif type(key) == "number" then
      return nil, "put the contents in one stack, such as ui.vstack({...})"
    else
      return nil, "there is no '" .. tostring(key) .. "'"
    end
  end
  if not found then return nil, "there is nothing to show" end
  return result
end

local function send(entries, options)
  local ok, problem, code = request("update", nil, encode({
    entries = entries, refresh = options.refresh, script = options.script}))
  if ok then return true end
  if code == nil then error(problem, 2) end
  return fail(problem, code)
end

local function check_options(name, options)
  if options.refresh and not (is_number(options.refresh) and options.refresh > 0) then
    error(name .. ": 'refresh' must be a number of seconds, more than 0", 3)
  end
  if options.script == "" then error(name .. ": 'script' is empty", 3) end
end

-- widgets.show: one set of contents, until the script runs again.
function widgets.show(contents, options)
  check_options("widgets.show", options)
  local converted, problem = convert({
    contents, small = options.small, medium = options.medium, large = options.large, tap = options.tap,
    background = options.background})
  if converted == nil then error("widgets.show: " .. problem, 2) end
  return send({converted}, options)
end

-- widgets.timeline: 'entries' is a list such as {{contents, at = time}, ...}.
function widgets.timeline(entries, options)
  check_options("widgets.timeline", options)
  local list = {}
  for i, entry in ipairs(entries) do
    if i > max_entries then
      error("widgets.timeline: at most " .. max_entries .. " entries", 2)
    end
    local converted, problem = convert(entry)
    if converted ~= nil and converted.at == nil then
      converted, problem = nil, "'at' is missing, the time to show it"
    end
    if converted == nil then error("widgets.timeline: entry " .. i .. ": " .. problem, 2) end
    list[i] = converted
  end
  if list[1] == nil then error("widgets.timeline: there are no entries", 2) end
  return send(list, options)
end

-- widgets.action(): the 'action' of the widget's button that was tapped to
-- run the script, or nil.
function widgets.action()
  local ok, value = request("action")
  if ok and type(value) == "string" then return value end
  return nil
end

return widgets
