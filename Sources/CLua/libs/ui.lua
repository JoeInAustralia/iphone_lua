-- ui.lua
-- The 'ui' library: native interface controls, as a tree of widgets that
-- the app draws with its own controls.
--
-- Scripts build widgets (tables with properties), put them on screens and
-- show a screen. Whenever an execution (the script itself, or one of its
-- callbacks) ends, the library sends the app the screens that changed, as
-- JSON; the app draws them and sends back events (a button tapped, a text
-- changed), which call the widgets' callbacks.
--
-- This file is compiled into the runtime (ui_script.h, made by
-- Scripts/embed-lua.py) and runs once per Lua state, with:
--   request(call, fields, payload)  calls the app; returns true and its
--                                   answer's value, or false and an error
--   encode(value), decode(text)     JSON
--   now()                           the time, in seconds since 1970
--   base64(bytes)                   Base64 text
--   resolve(path, writing)          the full path, or nil and a message
--   drawing()                       the 'graphics' library and a function that
--                                   shows an image in a canvas widget, or nil
--                                   when that library is not open
-- It returns the library table, the event dispatcher, the idle function and
-- the function that describes a widget tree for the 'widgets' library.
-- Only the base library may be relied on: scripts can run without the
-- others.

local request, encode, decode, now, base64, resolve, drawing = ...

local type, pairs, ipairs, next, error, tostring, select, setmetatable, rawequal =
      type, pairs, ipairs, next, error, tostring, select, setmetatable, rawequal
local find = type(string) == "table" and string.find or nil

local ui = {}

-- Calls the app; raises its errors at 'level' (as for 'error', counted
-- from the caller), or without a position when 'level' is nil.
local function app(level, call, fields, payload)
  local ok, value = request(call, fields, payload)
  if not ok then error(value, level and level + 1 or 0) end
  return value
end

-- Widget records, by widget: {id, type, props, children, parent, rev}.
local records = setmetatable({}, {__mode = "k"})
-- Widgets by id, for events.
local by_id = setmetatable({}, {__mode = "v"})
local next_id = 0

-- What is shown: the base, then the sheets over it. Each layer is
--   {id, root, above, size, locked, on_dismiss}
-- 'root' is a screen or (in the base only) tabs. 'above' holds, for each
-- screen that starts a navigation stack, the list of screens pushed on it;
-- tabs have one such stack for each of their screens.
local layers = {}
local next_layer = 0
local shown = false     -- ui.show was called and ui.close was not
local dirty = false     -- something changed since the app last heard

-- Timers, by id: {fn, repeating, object}.
local timers = {}
local next_timer = 0


-- {======================================================
-- Property types
-- =======================================================

local function is_integer(v)
  return type(v) == "number" and v == v and v % 1 == 0
end

local function list(...)
  local set, names = {}, ""
  for i = 1, select("#", ...) do
    local v = select(i, ...)
    set[v] = true
    names = names .. (i > 1 and ", " or "") .. "'" .. v .. "'"
  end
  return {enum = set, names = names}
end

local colours = {}
for _, name in ipairs{"red", "orange", "yellow", "green", "mint", "teal", "cyan",
                      "blue", "indigo", "purple", "pink", "brown", "white",
                      "gray", "grey", "black", "clear", "primary", "secondary",
                      "accent"} do
  colours[name] = true
end

local function is_colour(v)
  if type(v) ~= "string" then return false end
  if colours[v] then return true end
  if find == nil then return true end   -- the app checks it
  return find(v, "^#%x%x%x$") ~= nil or find(v, "^#%x%x%x%x$") ~= nil
      or find(v, "^#%x%x%x%x%x%x$") ~= nil or find(v, "^#%x%x%x%x%x%x%x%x$") ~= nil
end

local function is_finite(v)
  return type(v) == "number" and v - v == 0
end

-- The latitude and longitude of a table that has them, or nil.
local function position(v)
  if type(v) ~= "table" then return nil end
  local latitude, longitude = v.latitude, v.longitude
  if not is_finite(latitude) or not is_finite(longitude) or latitude < -90 or latitude > 90
     or longitude < -180 or longitude > 180 then return nil end
  return {latitude = latitude, longitude = longitude}
end

-- Copies the named fields of 'from', which must be strings (or numbers),
-- to 'to'. Returns the name of one that is not.
local function copy_texts(from, to, ...)
  for i = 1, select("#", ...) do
    local key = select(i, ...)
    local field = from[key]
    if type(field) == "number" then field = tostring(field) end
    if field ~= nil and type(field) ~= "string" then return key end
    to[key] = field
  end
end

-- Copies tables inside tables.
local function deep_copy(v)
  if type(v) ~= "table" then return v end
  local copy = {}
  for k, field in pairs(v) do copy[k] = deep_copy(field) end
  return copy
end

-- The numbers of a chart, as {y} or {x, y}; or nil and what was expected.
local function chart_values(v)
  local expected = "a list of numbers, or of pairs such as {x, y}"
  if type(v) ~= "table" then return nil, expected end
  local copy = {}
  for i, point in ipairs(v) do
    if type(point) == "table" then
      local x, y = point[1], point[2]
      if not is_finite(y) or not (is_finite(x) or type(x) == "string") then return nil, expected end
      copy[i] = {x, y}
    elseif is_finite(point) then
      copy[i] = {point}
    else
      return nil, expected
    end
  end
  return copy
end

local chart_styles = list("line", "bar", "scatter")

local function chart_series(v)
  local expected = "a list of tables with 'values' and optional 'title', 'colour' and 'style'"
  if type(v) ~= "table" then return nil, expected end
  local copy = {}
  for i, given in ipairs(v) do
    if type(given) ~= "table" then return nil, expected end
    local values, problem = chart_values(given.values)
    if values == nil then return nil, "a list of tables whose 'values' are " .. problem end
    local series = {values = values, style = given.style}
    if copy_texts(given, series, "title") then return nil, "a list of tables whose 'title' is a string" end
    if given.colour ~= nil and not is_colour(given.colour) then
      return nil, "a list of tables whose 'colour' is a colour"
    end
    series.colour = given.colour
    if given.style ~= nil and not chart_styles.enum[given.style] then
      return nil, "a list of tables whose 'style' is one of " .. chart_styles.names
    end
    copy[i] = series
  end
  return copy
end

local function map_markers(v)
  local expected = "a list of tables with a 'latitude' and a 'longitude'"
  if type(v) ~= "table" then return nil, expected end
  local copy = {}
  for i, given in ipairs(v) do
    local marker = position(given)
    if marker == nil then return nil, expected end
    local wrong = copy_texts(given, marker, "title", "icon")
    if wrong then return nil, "a list of tables whose '" .. wrong .. "' is a string" end
    if given.colour ~= nil and not is_colour(given.colour) then
      return nil, "a list of tables whose 'colour' is a colour"
    end
    marker.colour = given.colour
    copy[i] = marker
  end
  return copy
end

-- Converts 'v' for a property of type 't'; returns the value, or nil and
-- what was expected.
local function convert(t, v)
  if t == "bytes" then
    if type(v) == "string" then return v end
    return nil, "a string of image data"
  elseif t == "text" then
    if type(v) == "string" then return v end
    if type(v) == "number" then return tostring(v) end
    return nil, "a string"
  elseif t == "number" then
    if type(v) == "number" and v == v then return v end
    return nil, "a number"
  elseif t == "integer" then
    if is_integer(v) then return v end
    return nil, "a whole number"
  elseif t == "boolean" then
    if type(v) == "boolean" then return v end
    return nil, "a boolean"
  elseif t == "function" then
    if type(v) == "function" then return v end
    return nil, "a function"
  elseif t == "colour" then
    if is_colour(v) then return v end
    return nil, "a colour name such as 'red' or a hex colour such as '#FF8800'"
  elseif t == "items" then
    if type(v) ~= "table" then return nil, "a table of items" end
    local copy = {}
    for i, item in ipairs(v) do
      if type(item) == "number" then item = tostring(item) end
      if type(item) == "table" then
        local row = {}
        for _, key in ipairs{"title", "subtitle", "detail", "icon", "colour", "section"} do
          local field = item[key]
          if field ~= nil then
            if type(field) == "number" then field = tostring(field) end
            if type(field) ~= "string" then
              return nil, "items whose '" .. key .. "' is a string"
            end
            row[key] = field
          end
        end
        if row.title == nil then return nil, "items with a 'title'" end
        copy[i] = row
      elseif type(item) == "string" then
        copy[i] = {title = item}
      else
        return nil, "a list of strings or tables with a 'title'"
      end
    end
    return copy
  elseif t == "strings" then
    if type(v) ~= "table" then return nil, "a list of strings" end
    local copy = {}
    for i, text in ipairs(v) do
      if type(text) == "number" then text = tostring(text) end
      if type(text) ~= "string" then return nil, "a list of strings" end
      copy[i] = text
    end
    return copy
  elseif t == "values" then
    return chart_values(v)
  elseif t == "series" then
    return chart_series(v)
  elseif t == "markers" then
    return map_markers(v)
  elseif t == "position" then
    local place = position(v)
    if place then return place end
    return nil, "a table with a 'latitude' and a 'longitude'"
  elseif type(t) == "table" then
    if t.enum[v] then return v end
    return nil, "one of " .. t.names
  end
  return v
end

-- Property types that are tables. Scripts get copies of them, so that
-- changes go through assignment.
local copied = {strings = true, values = true, series = true, markers = true, position = true}

local align_h = list("leading", "center", "trailing")
local align_v = list("top", "center", "bottom")
local keyboards = list("default", "email", "url", "number", "decimal", "phone")

-- Properties every widget has.
local common = {
  hidden = "boolean", enabled = "boolean", padding = "number",
  grow = "boolean", corner_radius = "number",
  width = "number", height = "number", colour = "colour",
  background = "colour",
}

-- Each kind of widget: its properties, whether it holds other widgets
-- ('only' names the kinds it takes, when not any), and which property its
-- value is (changed by the person using the app).
local kinds = {
  screen = {container = true, props = {title = "text", spacing = "number", align = align_h,
                                       large_title = "boolean", tint = "colour",
                                       icon = "text", tab_title = "text", badge = "text",
                                       close_button = "boolean",
                                       search_placeholder = "text", on_search = "function",
                                       on_refresh = "function"}},
  tabs = {container = true, only = {screen = true}, value = "integer",
          props = {value = "integer", tint = "colour", on_change = "function"}},
  toolbar = {container = true,
             only = {button = true, menu = true, label = true, spacer = true, progress = true},
             props = {place = list("trailing", "leading", "bottom")}},
  menu = {container = true,
          only = {button = true, switch = true, checkbox = true, picker = true, menu = true,
                  section = true, divider = true},
          props = {title = "text", icon = "text"}},
  card = {container = true, props = {spacing = "number", align = align_h}},
  empty = {container = true, props = {title = "text", message = "text", icon = "text"}},
  vstack = {container = true, props = {spacing = "number", align = align_h}},
  hstack = {container = true, props = {spacing = "number", align = align_v}},
  scroll = {container = true, props = {spacing = "number", align = align_h,
                                       horizontal = "boolean"}},
  grid = {container = true, props = {columns = "integer", min_width = "number",
                                     spacing = "number", align = align_h}},
  form = {container = true, props = {}},
  section = {container = true, props = {title = "text", footer = "text"}},
  label = {props = {text = "text", align = align_h, bold = "boolean",
                    italic = "boolean", monospaced = "boolean", lines = "number",
                    style = list("large_title", "title", "title2", "title3", "headline",
                                 "subheadline", "body", "callout", "footnote", "caption")}},
  row = {props = {title = "text", subtitle = "text", detail = "text", icon = "text",
                  chevron = "boolean", on_tap = "function"}},
  button = {props = {title = "text", icon = "text", on_tap = "function", action = "text",
                     size = list("small", "regular", "large"),
                     style = list("plain", "bordered", "prominent", "destructive")}},
  textfield = {value = "text", props = {value = "text", title = "text", placeholder = "text",
                                        secure = "boolean", keyboard = keyboards, lines = "number",
                                        on_change = "function", on_submit = "function"}},
  numberfield = {value = "number", props = {value = "number", title = "text",
                                            placeholder = "text", min = "number",
                                            max = "number", integer = "boolean",
                                            on_change = "function", on_submit = "function"}},
  slider = {value = "number", props = {value = "number", title = "text", min = "number",
                                       max = "number", step = "number",
                                       on_change = "function"}},
  switch = {value = "boolean", props = {value = "boolean", title = "text",
                                        on_change = "function"}},
  checkbox = {value = "boolean", props = {value = "boolean", title = "text",
                                          on_change = "function"}},
  stepper = {value = "number", props = {value = "number", title = "text", min = "number",
                                        max = "number", step = "number",
                                        on_change = "function"}},
  picker = {value = "integer", props = {value = "integer", title = "text", items = "items",
                                        style = list("menu", "segmented", "wheel", "inline"),
                                        on_change = "function"}},
  datepicker = {value = "number", props = {value = "number", title = "text", min = "number",
                                           max = "number", mode = list("date", "time", "datetime"),
                                           style = list("compact", "graphical", "wheel"),
                                           on_change = "function"}},
  colourpicker = {value = "colour", props = {value = "colour", title = "text", opacity = "boolean",
                                             on_change = "function"}},
  list = {props = {items = "items", style = list("inset", "plain"), chevron = "boolean",
                   on_select = "function", on_delete = "function"}},
  image = {props = {symbol = "text", file = "text", data = "bytes", fit = list("fit", "fill"),
 on_touch = "function", on_tap = "function"}},
  chart = {props = {values = "values", labels = "strings", series = "series", style = chart_styles,
                    x_title = "text", y_title = "text", min = "number", max = "number",
                    dates = "boolean"}},
  qrcode = {props = {text = "text", correction = list("low", "medium", "quartile", "high")}},
  canvas = {props = {on_draw = "function", on_touch = "function", frame_rate = "number"}},
  map = {props = {center = "position", distance = "number", markers = "markers",
                  style = list("standard", "satellite", "hybrid"), user_location = "boolean",
                  on_select = "function", on_tap = "function"}},
  video = {revises = "playing",
           props = {file = "text", url = "text", playing = "boolean", loop = "boolean", muted = "boolean",
                    controls = "boolean", on_end = "function"}},
  webview = {props = {html = "text", url = "text", file = "text"}},
  camera = {props = {fit = list("fit", "fill"), on_touch = "function"}},
  progress = {props = {value = "number", title = "text"}},
  spacer = {props = {}},
  divider = {props = {}},
}

-- Starting values.
local defaults = {
  textfield = {value = ""},
  slider = {value = 0, min = 0, max = 1},
  switch = {value = false},
  checkbox = {value = false},
  stepper = {value = 0},
  picker = {value = 1, items = {}},
  list = {items = {}},
  colourpicker = {value = "#007AFF"},
  tabs = {value = 1},
}

local methods = {}
local widget_mt = {}

-- An item as scripts see it: its title alone, or a copy of its fields.
local function plain_item(item)
  if item.subtitle == nil and item.detail == nil and item.icon == nil and item.colour == nil
     and item.section == nil then
    return item.title
  end
  local c = {}
  for k, f in pairs(item) do c[k] = f end
  return c
end

-- The numbers of a chart as scripts give them.
local function plain_values(values)
  for i, point in ipairs(values) do
    if point[2] == nil then values[i] = point[1] end
  end
end

local function record_of(w, level)
  local r = records[w]
  if r == nil then
    error("expected a widget, got " .. (type(w) == "table" and "a table" or type(w)), level + 1)
  end
  return r
end

local function set_property(w, r, key, value, level)
  local kind = kinds[r.type]
  local t = kind.props[key] or common[key]
  if t == nil then
    if type(key) == "string" and methods[key] then
      error("'" .. key .. "' is a method of widgets, not a property", level + 1)
    end
    error(r.type .. " has no property '" .. tostring(key) .. "'", level + 1)
  end
  if value ~= nil then
    local converted, expected = convert(t, value)
    if converted == nil then
      error(r.type .. "." .. key .. " must be " .. expected .. ", got " .. type(value), level + 1)
    end
    value = converted
  end
  if r.type == "canvas" and key == "frame_rate" and value and not (value >= 1 and value <= 60) then
    error("canvas.frame_rate must be between 1 and 60", level + 1)
  elseif r.type == "grid" and key == "columns" and value and not (value >= 1 and value <= 50) then
    error("grid.columns must be between 1 and 50", level + 1)
  end
  r.props[key] = value
  -- What the person can change too has a count of the script's changes.
  if key == (kind.revises or kind.value and "value") then r.rev = r.rev + 1 end
  dirty = true
end

widget_mt.__index = function(w, key)
  local r = records[w]
  if key == "id" then return r.id end
  if key == "type" then return r.type end
  if key == "parent" then return r.parent end
  local m = methods[key]
  if m then return m end
  local v = r.props[key]
  if kinds[r.type].props[key] == "items" and v ~= nil then
    local copy = {}   -- a copy, so that changes go through assignment
    for i, item in ipairs(v) do copy[i] = plain_item(item) end
    return copy
  end
  if copied[kinds[r.type].props[key]] then
    local copy = deep_copy(v)
    if key == "values" and copy then plain_values(copy) end
    if key == "series" and copy then
      for _, series in ipairs(copy) do plain_values(series.values) end
    end
    return copy
  end
  return v
end

widget_mt.__newindex = function(w, key, value)
  if key == "id" or key == "type" or key == "parent" then
    error("widget." .. key .. " cannot be changed", 2)
  end
  set_property(w, records[w], key, value, 2)
end

widget_mt.__tostring = function(w)
  local r = records[w]
  return "ui." .. r.type .. " " .. r.id
end

widget_mt.__name = "ui.widget"
widget_mt.__metatable = "ui.widget"

-- }======================================================


-- {======================================================
-- Tree
-- =======================================================

local function detach(child)
  local r = records[child]
  local parent = r.parent
  if parent == nil then return end
  local siblings = records[parent].children
  for i = 1, #siblings do
    if rawequal(siblings[i], child) then
      for j = i, #siblings do siblings[j] = siblings[j + 1] end
      break
    end
  end
  r.parent = nil
  dirty = true
end

-- The names of the kinds in a set, for messages.
local function kind_names(set)
  local names, found = "", false
  for _, name in ipairs{"screen", "button", "label", "switch", "checkbox", "picker", "progress",
                        "menu", "section", "divider", "spacer"} do
    if set[name] then
      names = names .. (found and ", " or "") .. name
      found = true
    end
  end
  return names
end

local function attach(parent, child, index, level)
  local pr = record_of(parent, level + 1)
  local cr = record_of(child, level + 1)
  if not kinds[pr.type].container then
    error(pr.type .. " cannot hold other widgets", level + 1)
  end
  local only = kinds[pr.type].only
  if cr.type == "screen" and pr.type ~= "tabs" then
    error("a screen cannot go inside another widget", level + 1)
  elseif cr.type == "tabs" then
    error("tabs cannot go inside another widget; show them with ui.show", level + 1)
  elseif cr.type == "toolbar" and pr.type ~= "screen" then
    error("a toolbar can only go directly in a screen", level + 1)
  elseif only and not only[cr.type] then
    error(pr.type .. " cannot hold a " .. cr.type .. " (only " .. kind_names(only) .. ")", level + 1)
  end
  local p = parent
  while p ~= nil do
    if rawequal(p, child) then
      error("a widget cannot go inside itself", level + 1)
    end
    p = records[p].parent
  end
  detach(child)
  local children = pr.children
  local n = #children
  if index == nil or index > n + 1 then index = n + 1 end
  if index < 1 then index = 1 end
  for j = n, index, -1 do children[j + 1] = children[j] end
  children[index] = child
  cr.parent = parent
  dirty = true
end

local function new_widget(kind_name, props, level)
  local kind = kinds[kind_name]
  if props ~= nil and type(props) ~= "table" then
    error("ui." .. kind_name .. " expects a table of properties, got " .. type(props), level + 1)
  end
  next_id = next_id + 1
  local w = setmetatable({}, widget_mt)
  local r = {id = next_id, type = kind_name, props = {}, children = {}, rev = 0}
  records[w] = r
  by_id[r.id] = w
  for k, v in pairs(defaults[kind_name] or {}) do r.props[k] = v end
  if kind_name == "datepicker" then r.props.value = now() end
  if props then
    for k, v in pairs(props) do
      if not is_integer(k) then set_property(w, r, k, v, level + 1) end
    end
    local i = 1
    while props[i] ~= nil do
      if not kind.container then
        error("ui." .. kind_name .. " cannot hold other widgets", level + 1)
      end
      local child = props[i]
      if records[child] == nil then
        error("item " .. i .. " of ui." .. kind_name .. " is not a widget", level + 1)
      end
      attach(w, child, nil, level + 1)
      i = i + 1
    end
  end
  return w
end

for name in pairs(kinds) do
  ui[name] = function(props)
    local w = new_widget(name, props, 2)
    return w   -- not a tail call, which would hide this frame from 'level'
  end
end

-- widget:add(child, ...): adds widgets at the end.
function methods.add(w, ...)
  for i = 1, select("#", ...) do
    attach(w, (select(i, ...)), nil, 2)
  end
  return w
end

-- widget:insert(index, child)
function methods.insert(w, index, child)
  if not is_integer(index) then
    error("bad argument #1 to 'insert' (integer expected, got " .. type(index) .. ")", 2)
  end
  attach(w, child, index, 2)
  return w
end

-- widget:remove(child or index): takes a widget out; returns it.
function methods.remove(w, which)
  local r = record_of(w, 2)
  local child = which
  if is_integer(which) then
    child = r.children[which]
    if child == nil then return nil end
  else
    local cr = record_of(which, 2)
    if not rawequal(cr.parent, w) then return nil end
  end
  detach(child)
  return child
end

-- widget:clear(): takes every widget out.
function methods.clear(w)
  local r = record_of(w, 2)
  while r.children[1] ~= nil do detach(r.children[1]) end
  return w
end

-- widget:children(): a list of the widgets inside.
function methods.children(w)
  local r = record_of(w, 2)
  local copy = {}
  for i, c in ipairs(r.children) do copy[i] = c end
  return copy
end

-- widget:set{...}: changes several properties.
function methods.set(w, props)
  local r = record_of(w, 2)
  if type(props) ~= "table" then
    error("bad argument #1 to 'set' (table expected, got " .. type(props) .. ")", 2)
  end
  for k, v in pairs(props) do set_property(w, r, k, v, 2) end
  return w
end

-- }======================================================


-- {======================================================
-- Screens and the app
-- =======================================================

local function serialize(w, alone)
  local r = records[w]
  local props = {}
  for k, v in pairs(r.props) do
    if type(v) == "function" then
      props[k] = true
    elseif kinds[r.type].props[k] == "bytes" then
      props[k] = base64(v)
    else
      props[k] = v
    end
  end
  local children = {}
  if not alone then
    for i, c in ipairs(r.children) do children[i] = serialize(c) end
  end
  return {id = r.id, type = r.type, rev = r.rev, props = props, children = children}
end

-- What a Home Screen widget can hold.
local home_kinds = {vstack = true, hstack = true, card = true, label = true, row = true,
                    button = true, image = true, progress = true, spacer = true, divider = true}

local function check_home(w)
  local r = records[w]
  if not home_kinds[r.type] then
    return "a Home Screen widget cannot hold a " .. r.type .. " (only vstack, hstack, card, "
        .. "label, row, button, image, progress, spacer and divider)"
  end
  if r.type == "button" and r.props.action == nil then
    return "a button in a Home Screen widget needs an 'action', the text that widgets.action() "
        .. "gives the script when it is tapped"
  end
  for _, c in ipairs(r.children) do
    local problem = check_home(c)
    if problem then return problem end
  end
end

-- For the 'widgets' library: describes a widget and those inside it, or
-- returns nil and why it cannot go on the Home Screen.
local function describe(w)
  if records[w] == nil then
    return nil, "expected something made with ui, such as ui.vstack{...}, got "
        .. (type(w) == "table" and "a plain table" or type(w))
  end
  local problem = check_home(w)
  if problem then return nil, problem end
  return serialize(w)
end

-- The screens that start a layer's navigation stacks: one, or one a tab.
local function roots(layer)
  if records[layer.root].type == "tabs" then return records[layer.root].children end
  return {layer.root}
end

-- The screens pushed on the one that starts a stack.
local function pushed(layer, root)
  local list = layer.above[root]
  if list == nil then
    list = {}
    layer.above[root] = list
  end
  return list
end

-- The navigation stack in use, in the top layer: the screen that starts it
-- (nil when tabs have no screens) and the list of those above.
local function current_stack()
  local layer = layers[#layers]
  if layer == nil then return nil, {} end
  local r = records[layer.root]
  local root = layer.root
  if r.type == "tabs" then
    root = r.children[r.props.value or 1] or r.children[1]
    if root == nil then return nil, {} end
  end
  return root, pushed(layer, root)
end

local function is_shown(w)
  for _, layer in ipairs(layers) do
    for _, root in ipairs(roots(layer)) do
      if rawequal(root, w) then return true end
      for _, s in ipairs(pushed(layer, root)) do
        if rawequal(s, w) then return true end
      end
    end
  end
  return false
end

local function new_layer(id, root)
  return {id = id, root = root, above = setmetatable({}, {__mode = "k"})}
end

-- Sends the pictures of canvases; defined with them, below.
local send_pictures

-- Sends what is shown to the app, if anything changed.
local function flush(level)
  send_pictures()
  if not shown or not dirty then return end
  dirty = false
  local list = {}
  for i, layer in ipairs(layers) do
    local stacks = {}
    for j, root in ipairs(roots(layer)) do
      local stack = {serialize(root)}
      for k, s in ipairs(pushed(layer, root)) do stack[k + 1] = serialize(s) end
      stacks[j] = stack
    end
    local entry = {id = layer.id, stacks = stacks, size = layer.size, locked = layer.locked}
    if records[layer.root].type == "tabs" then entry.tabs = serialize(layer.root, true) end
    list[i] = entry
  end
  app(level and level + 1, "render", nil, encode({layers = list}))
end

local function as_screen(w, name)
  local r = records[w]
  if r == nil then
    error("bad argument #1 to '" .. name .. "' (widget expected, got " .. type(w) .. ")", 3)
  end
  if r.type == "tabs" and name ~= "show" then
    error("tabs can only be shown with ui.show", 3)
  end
  if r.type == "screen" or r.type == "tabs" then return w end
  return new_widget("screen", {w}, 3)
end

-- ui.show(screen or tabs): shows a screen in place of every other.
function ui.show(w)
  w = as_screen(w, "show")
  layers = {new_layer(0, w)}
  shown = true
  dirty = true
  flush(2)
  return w
end

-- ui.push(screen): shows a screen on top, with a back button.
function ui.push(w)
  if not shown then error("call ui.show before ui.push", 2) end
  w = as_screen(w, "push")
  if is_shown(w) then error("the screen is already shown", 2) end
  local root, above = current_stack()
  if root == nil then error("the tabs have no screens", 2) end
  above[#above + 1] = w
  dirty = true
  return w
end

-- ui.pop(): goes back to the screen below; returns the one removed.
function ui.pop()
  local _, above = current_stack()
  local top = above[#above]
  if top == nil then return nil end
  above[#above] = nil
  dirty = true
  return top
end

-- ui.screens(): the screens of the navigation stack in use, bottom first.
function ui.screens()
  local root, above = current_stack()
  local copy = {root}
  for _, s in ipairs(above) do copy[#copy + 1] = s end
  return copy
end

-- ui.sheet(screen, options): slides a screen up over the current one, with
-- its own navigation stack.
function ui.sheet(w, options)
  if not shown then error("call ui.show before ui.sheet", 2) end
  w = as_screen(w, "sheet")
  if is_shown(w) then error("the screen is already shown", 2) end
  if options ~= nil and type(options) ~= "table" then
    error("bad argument #2 to 'sheet' (table expected, got " .. type(options) .. ")", 2)
  end
  next_layer = next_layer + 1
  local layer = new_layer(next_layer, w)
  for key, value in pairs(options or {}) do
    if key == "size" then
      if value ~= "medium" and value ~= "large" then
        error("sheet option 'size' must be 'medium' or 'large'", 2)
      end
    elseif key == "locked" then
      if type(value) ~= "boolean" then
        error("sheet option 'locked' must be a boolean, got " .. type(value), 2)
      end
    elseif key == "on_dismiss" then
      if type(value) ~= "function" then
        error("sheet option 'on_dismiss' must be a function, got " .. type(value), 2)
      end
    else
      error("sheets have no option '" .. tostring(key) .. "'", 2)
    end
    layer[key] = value
  end
  layers[#layers + 1] = layer
  dirty = true
  return w
end

-- Closes the sheets above the first 'count' layers, the top one first.
local function dismiss_above(count)
  while #layers > count do
    local layer = layers[#layers]
    layers[#layers] = nil
    dirty = true
    if layer.on_dismiss then layer.on_dismiss(layer.root) end
  end
end

-- ui.dismiss(): closes the top sheet; returns its first screen.
function ui.dismiss()
  if #layers < 2 then return nil end
  local w = layers[#layers].root
  dismiss_above(#layers - 1)
  return w
end

-- ui.close(): closes the interface and ends the program.
function ui.close()
  if not shown then return end
  shown = false
  layers = {}
  for id in pairs(timers) do timers[id] = nil end
  app(2, "close")
end

-- ui.find(id): the widget with this id, if it still exists.
function ui.find(id)
  return by_id[id]
end

local function text_arg(v, n, name, optional)
  if v == nil and optional then return nil end
  if type(v) == "number" then return tostring(v) end
  if type(v) ~= "string" then
    error("bad argument #" .. n .. " to '" .. name .. "' (string expected, got " ..
          type(v) .. ")", 3)
  end
  return v
end

local function dialog(fields)
  flush(3)
  return app(3, "dialog", fields)
end

-- ui.alert(title, message, buttons): shows a message and waits for a
-- button; returns the button's text.
function ui.alert(title, message, buttons)
  title = text_arg(title, 1, "alert")
  message = text_arg(message, 2, "alert", true)
  local names = {}
  if buttons == nil then
    names[1] = "OK"
  elseif type(buttons) == "table" then
    for i, b in ipairs(buttons) do names[i] = text_arg(b, 3, "alert") end
    if names[1] == nil then names[1] = "OK" end
  else
    names[1] = text_arg(buttons, 3, "alert")
  end
  local index = dialog({kind = "alert", title = title, message = message, buttons = names})
  return names[index] or names[#names]
end

-- ui.confirm(title, message, action): asks a yes-or-no question.
function ui.confirm(title, message, action)
  title = text_arg(title, 1, "confirm")
  message = text_arg(message, 2, "confirm", true)
  action = text_arg(action, 3, "confirm", true) or "OK"
  local index = dialog({kind = "confirm", title = title, message = message,
                        buttons = {"Cancel", action}})
  return index == 2
end

-- ui.prompt(title, message, text, placeholder): asks for text; returns it,
-- or nil when cancelled.
function ui.prompt(title, message, text, placeholder)
  title = text_arg(title, 1, "prompt")
  message = text_arg(message, 2, "prompt", true)
  text = text_arg(text, 3, "prompt", true) or ""
  placeholder = text_arg(placeholder, 4, "prompt", true) or ""
  local answer = dialog({kind = "prompt", title = title, message = message, text = text,
                         placeholder = placeholder, buttons = {"Cancel", "OK"}})
  if type(answer) == "string" then return answer end
  return nil
end

local timer_mt = {__name = "ui.timer", __metatable = "ui.timer", __index = {}}

function timer_mt.__index.cancel(t)
  for id, entry in pairs(timers) do
    if rawequal(entry.object, t) then
      timers[id] = nil
      app(2, "cancel_timer", {id = id})
    end
  end
end

local function start_timer(seconds, fn, repeating, name)
  if type(seconds) ~= "number" or seconds ~= seconds or seconds < 0 then
    error("bad argument #1 to '" .. name .. "' (number of seconds expected)", 3)
  end
  if type(fn) ~= "function" then
    error("bad argument #2 to '" .. name .. "' (function expected, got " .. type(fn) .. ")", 3)
  end
  if repeating and seconds < 0.01 then seconds = 0.01 end
  next_timer = next_timer + 1
  local t = setmetatable({}, timer_mt)
  timers[next_timer] = {fn = fn, repeating = repeating, object = t}
  app(3, "timer", {id = next_timer, seconds = seconds, repeats = repeating})
  return t
end

-- ui.after(seconds, fn): calls fn once, later, while the interface is open.
function ui.after(seconds, fn) return start_timer(seconds, fn, false, "after") end

-- ui.every(seconds, fn): calls fn repeatedly while the interface is open.
function ui.every(seconds, fn) return start_timer(seconds, fn, true, "every") end

-- }======================================================


-- {======================================================
-- Sharing and choosing
-- =======================================================

-- Checks the options of a function; returns them, or an empty table.
local function check_options(options, allowed, name)
  if options == nil then return {} end
  if type(options) ~= "table" then
    error("bad argument #1 to '" .. name .. "' (table expected, got " .. type(options) .. ")", 3)
  end
  for key, value in pairs(options) do
    local expected = allowed[key]
    if expected == nil then error("ui." .. name .. " has no option '" .. tostring(key) .. "'", 3) end
    local converted, message = convert(expected, value)
    if converted == nil then
      error("ui." .. name .. ": '" .. key .. "' must be " .. message .. ", got " .. type(value), 3)
    end
  end
  return options
end

-- The full path of a file to share; errors point at the script.
local function shared_file(path)
  local full, message = resolve(path, false)
  if not full then error(message, 3) end
  return full
end

-- ui.share(text) or ui.share{text =, url =, file =, files =, image =}:
-- offers things to other apps. Returns whether the person shared them.
function ui.share(what)
  if type(what) == "string" or type(what) == "number" then what = {text = tostring(what)} end
  if what == nil then
    error("bad argument #1 to 'share' (string or table expected, got nil)", 2)
  end
  check_options(what, {text = "text", url = "text", file = "text", files = "strings", image = "bytes"}, "share")
  local files = {}
  if what.file then files[1] = shared_file(what.file) end
  for _, path in ipairs(what.files or {}) do files[#files + 1] = shared_file(path) end
  if what.text == nil and what.url == nil and what.image == nil and files[1] == nil then
    error("ui.share needs a text, a url, a file or an image", 2)
  end
  flush(2)
  return app(2, "share", {text = what.text, url = what.url, files = files, has_image = what.image ~= nil},
             what.image) == true
end

-- Lets the person choose files, which are copied to a folder of the
-- script's. Returns the path of the copy, or a list of them for 'multiple';
-- nil when cancelled.
local function pick(call, options, fields)
  local folder = options.folder or "Picked"
  -- Asked about something in it, since the script's own folder can be used too.
  local allowed, message = resolve(folder .. "/file", true)
  if not allowed then error(message, 3) end
  fields.folder = resolve(folder, false)
  fields.multiple = options.multiple == true
  flush(3)
  local names = app(3, call, fields)
  if names == nil then return nil end
  for i, name in ipairs(names) do
    names[i] = folder == "." and name or folder .. "/" .. name
  end
  if options.multiple then return names end
  return names[1]
end

local photo_kinds = list("photo", "video", "any")

-- ui.photopicker{kind =, multiple =, folder =}
function ui.photopicker(options)
  options = check_options(options, {kind = photo_kinds, multiple = "boolean", folder = "text"}, "photopicker")
  return (pick("pick_photos", options, {kind = options.kind or "photo"}))
end

-- ui.filepicker{types =, multiple =, folder =}
function ui.filepicker(options)
  options = check_options(options, {types = "strings", multiple = "boolean", folder = "text"}, "filepicker")
  return (pick("pick_files", options, {types = options.types or {}}))
end

-- }======================================================


-- {======================================================
-- Canvas widgets
-- =======================================================

-- A canvas's picture is an image of the 'graphics' library, made once the
-- app says how large the widget is. Its record has:
--   image      the picture, or nil before then
--   size       its width, height and scale
--   waiting    functions given to canvas:draw before then
--   drawn      when the last frame was drawn, by the app's clock

-- Canvases whose pictures the app has yet to get, by record.
local changed = {}

local function show_picture(r)
  changed[r] = true
end

-- Sends the app the pictures that changed.
function send_pictures()
  if next(changed) == nil then return end
  local _, show_image = drawing()
  for r in pairs(changed) do show_image(r.image, r.id) end
  changed = {}
end

local function draw_frame(r, dt)
  if r.image == nil or r.props.on_draw == nil then return end
  local fn, w = r.props.on_draw, by_id[r.id]
  r.image:draw(function() fn(dt, w) end)
  show_picture(r)
end

local function canvas_record(w, name)
  local r = record_of(w, 3)
  if r.type ~= "canvas" then error("only a canvas has '" .. name .. "'", 3) end
  if drawing() == nil then error("ui.canvas needs the 'graphics' library", 3) end
  return r
end

-- canvas:draw(fn): graphics functions draw on the canvas while fn runs.
function methods.draw(w, fn)
  local r = canvas_record(w, "draw")
  if type(fn) ~= "function" then
    error("bad argument #1 to 'draw' (function expected, got " .. type(fn) .. ")", 2)
  end
  if r.image == nil then
    r.waiting = r.waiting or {}
    r.waiting[#r.waiting + 1] = fn
  else
    r.image:draw(function() fn(w) end)
    show_picture(r)
  end
  return w
end

-- canvas:redraw(): calls on_draw.
function methods.redraw(w)
  draw_frame(canvas_record(w, "redraw"), 0)
  return w
end

-- The app shows the canvas, at this size.
local function resize_canvas(w, r, width, height, scale)
  local graphics = drawing()
  if graphics == nil then error("ui.canvas needs the 'graphics' library", 0) end
  local old, size = r.image, r.size
  if old and size[1] == width and size[2] == height and size[3] == scale then
    show_picture(r)   -- it was off the screen meanwhile
    return
  end
  r.image = graphics.new_image(width, height, scale)
  r.size = {width, height, scale}
  if old and r.props.on_draw == nil then
    r.image:draw(function() graphics.draw_image(old, 0, 0) end)
  end
  if r.props.on_draw then
    draw_frame(r, 0)
  else
    show_picture(r)
  end
  local waiting = r.waiting
  r.waiting = nil
  for _, fn in ipairs(waiting or {}) do w:draw(fn) end
end

-- }======================================================


-- {======================================================
-- Events from the app
-- =======================================================

local function event_value(r, v)
  local t = kinds[r.type].value
  if t == "text" then
    return type(v) == "string" and v or ""
  elseif t == "number" then
    return type(v) == "number" and v or nil
  elseif t == "integer" then
    return is_integer(v) and v or r.props.value
  elseif t == "boolean" then
    return v == true
  elseif t == "colour" then
    return is_colour(v) and v or r.props.value
  end
  return v
end

-- Where each finger on a picture was last, by the number of the touch.
local touches = {}

local function touch(w, fn, event)
  local id, x, y = event.touch, event.x, event.y
  local known = touches[id]
  local ends = event.phase == "ended" or event.phase == "cancelled"
  touches[id] = not ends and {x = x, y = y} or nil
  if fn == nil then return end
  return fn({id = id, phase = event.phase, x = x, y = y,
             dx = known and x - known.x or 0, dy = known and y - known.y or 0,
             picture_x = event.picture_x, picture_y = event.picture_y,
             taps = event.taps, time = event.time, radius = event.radius}, w)
end

local function item_at(r, index)
  local item = (r.props.items or {})[index]
  return item and plain_item(item)
end

-- Called by the runtime with each event's JSON text.
local function dispatch(text)
  local event = decode(text)
  local name = event.event
  if name == "pop" then
    local depth, root = event.depth, by_id[event.root]
    local _, above = current_stack()
    if event.root ~= nil then
      above = nil
      for _, layer in ipairs(layers) do
        above = root and layer.above[root] or above
      end
    end
    if above and is_integer(depth) and depth >= 1 then
      while #above > depth - 1 do above[#above] = nil end
    end
    return
  elseif name == "dismiss" then
    for i = 2, #layers do
      if layers[i].id == event.layer then
        dismiss_above(i - 1)
        return
      end
    end
    return
  elseif name == "timer" then
    local entry = timers[event.id]
    if entry == nil then return end
    if not entry.repeating then timers[event.id] = nil end
    return entry.fn(entry.object)
  end
  local w = by_id[event.id]
  if w == nil then return end
  local r = records[w]
  local p = r.props
  if name == "tap" then
    if p.on_tap then return p.on_tap(w) end
  elseif name == "place" then
    local place = position(event)
    if place and p.on_tap then return p.on_tap(place, w) end
  elseif name == "size" then
    return resize_canvas(w, r, event.width, event.height, event.scale)
  elseif name == "draw" then
    -- After a pause (the app was in the background) time does not jump.
    local dt = r.drawn and event.time - r.drawn or 0
    r.drawn = event.time
    return draw_frame(r, dt < 0 and 0 or dt > 0.25 and 0.25 or dt)
  elseif name == "playing" then
    if p.playing ~= event.value then
      p.playing = event.value == true
      dirty = true
    end
  elseif name == "end" then
    if p.on_end then return p.on_end(w) end
  elseif name == "touch" then
    return touch(w, p.on_touch, event)
  elseif name == "change" or name == "submit" then
    if kinds[r.type].value == nil then return end
    local v = event_value(r, event.value)
    if p.value ~= v then
      p.value = v
      dirty = true
    end
    local fn = name == "change" and p.on_change or p.on_submit
    if fn then return fn(v, w) end
  elseif name == "search" then
    if p.on_search then return p.on_search(type(event.value) == "string" and event.value or "", w) end
  elseif name == "refresh" then
    if p.on_refresh then return p.on_refresh(w) end
  elseif name == "select" or name == "delete" then
    local fn = name == "select" and p.on_select or p.on_delete
    local index = event.index
    if fn and is_integer(index) then
      local item
      if r.type == "map" then
        item = deep_copy((p.markers or {})[index])
      else
        item = item_at(r, index)
      end
      if item ~= nil then return fn(index, item, w) end
    end
  end
end

-- Called by the runtime at the end of every execution.
local function idle()
  flush()
end

-- }======================================================

return ui, dispatch, idle, describe
