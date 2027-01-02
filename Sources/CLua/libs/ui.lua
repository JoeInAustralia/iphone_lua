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
--                                   answer's value, or false, a reason and
--                                   its code (nil: the script is to blame)
--   encode(value), decode(text)     JSON
--   now()                           the time, in seconds since 1970
--   base64(bytes)                   Base64 text
--   resolve(path, writing)          the full path, or nil, a reason and a
--                                   code
--   drawing()                       the 'graphics' library and a function that
--                                   shows an image in a canvas widget, or nil
--                                   when that library is not open
--   color(value)                   the text of a color, or nil
--   closest(name, ...)              the key in one of the tables that is most
--                                   like the name, or nil
--   name_arguments(methods, kind)   has the methods of a kind of object take
--                                   their arguments by name
--   clock(elapsed)                  the time since 1970 and the seconds since
--                                   the script began
--   in_module(path)                 the full path when a module with a folder
--                                   of its own gives a relative one
--   stand_in(f)                     what scripts call for f, so that in_module
--                                   can tell who calls
-- It returns the library table, the event dispatcher, the idle function and
-- the function that describes a widget tree for the 'widgets' library.
-- Only the base library may be relied on: scripts can run without the
-- others.

local request, encode, decode, now, base64, resolve, drawing, color_text, closest, name_arguments, clock, in_module, stand_in = ...

local type, pairs, ipairs, next, error, tostring, select, setmetatable, rawequal =
      type, pairs, ipairs, next, error, tostring, select, setmetatable, rawequal
local find = type(string) == "table" and string.find or nil

local ui = {}

-- Calls the app; returns nil, a reason and a code when it could not do it.
-- Raises the errors of the script at 'level' (as for 'error', counted from the
-- caller), or without a position when 'level' is nil.
local function app(level, call, fields, payload)
  local ok, value, code = request(call, fields, payload)
  if ok then return value end
  if code == nil then error(value, level and level + 1 or 0) end
  return nil, value, code
end

-- Gives an event its two times: 'elapsed' is by the app, or now.
local function timed(event, elapsed)
  event.timestamp, event.elapsed = clock(elapsed)
  return event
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

local colors = {}
for _, name in ipairs{"red", "orange", "yellow", "green", "mint", "teal", "cyan",
                      "blue", "indigo", "purple", "pink", "brown", "white",
                      "gray", "black", "clear", "primary", "secondary",
                      "accent"} do
  colors[name] = true
end

local function is_color(v)
  if colors[v] then return true end
  if find == nil then return true end   -- the app checks it
  return find(v, "^#%x%x%x$") ~= nil or find(v, "^#%x%x%x%x$") ~= nil
      or find(v, "^#%x%x%x%x%x%x$") ~= nil or find(v, "^#%x%x%x%x%x%x%x%x$") ~= nil
end

-- A color as the app gets it, for one written as a name, "#FF8800" or
-- {255, 136, 0}; or nil.
local function as_color(v)
  if type(v) ~= "string" and type(v) ~= "table" then return nil end
  v = color_text(v)
  return v and is_color(v) and v or nil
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
  local expected = "a list of tables with 'values' and optional 'title', 'color' and 'style'"
  if type(v) ~= "table" then return nil, expected end
  local copy = {}
  for i, given in ipairs(v) do
    if type(given) ~= "table" then return nil, expected end
    local values, problem = chart_values(given.values)
    if values == nil then return nil, "a list of tables whose 'values' are " .. problem end
    local series = {values = values, style = given.style}
    if copy_texts(given, series, "title") then return nil, "a list of tables whose 'title' is a string" end
    series.color = as_color(given.color)
    if given.color ~= nil and series.color == nil then
      return nil, "a list of tables whose 'color' is a color"
    end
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
    marker.color = as_color(given.color)
    if given.color ~= nil and marker.color == nil then
      return nil, "a list of tables whose 'color' is a color"
    end
    copy[i] = marker
  end
  return copy
end

local function map_lines(v)
  local expected = "a list of tables with 'points' and optional 'color' and 'line_width'"
  if type(v) ~= "table" then return nil, expected end
  local copy = {}
  for i, given in ipairs(v) do
    if type(given) ~= "table" then return nil, expected end
    if type(given.points) ~= "table" then
      return nil, "a list of tables whose 'points' are a list of places"
    end
    local points, width = {}, given.line_width
    for j, point in ipairs(given.points) do
      points[j] = position(point)
      if points[j] == nil then
        return nil, "a list of tables whose 'points' each have a 'latitude' and a 'longitude'"
      end
    end
    if width ~= nil and not (is_finite(width) and width > 0) then
      return nil, "a list of tables whose 'line_width' is a number above 0"
    end
    local line = {points = points, line_width = width, color = as_color(given.color)}
    if given.color ~= nil and line.color == nil then
      return nil, "a list of tables whose 'color' is a color"
    end
    copy[i] = line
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
  elseif t == "color" then
    v = as_color(v)
    if v then return v end
    return nil, "a color: a name such as 'red', a hex color such as '#FF8800', or {255, 136, 0}"
  elseif t == "items" then
    if type(v) ~= "table" then return nil, "a table of items" end
    local copy = {}
    for i, item in ipairs(v) do
      if type(item) == "number" then item = tostring(item) end
      if type(item) == "table" then
        local row = {}
        for _, key in ipairs{"title", "subtitle", "detail", "icon", "color", "section"} do
          local field = item[key]
          if field ~= nil then
            if type(field) == "number" then field = tostring(field) end
            if key == "color" then field = as_color(field) end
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
  elseif t == "lines" then
    return map_lines(v)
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
local copied = {strings = true, values = true, series = true, markers = true, lines = true,
                position = true}

local align_h = list("leading", "center", "trailing")
local align_v = list("top", "center", "bottom")
local keyboards = list("default", "email", "url", "number", "decimal", "phone")

-- Properties every widget has.
local common = {
  hidden = "boolean", enabled = "boolean", padding = "number",
  grow = "boolean", corner_radius = "number",
  width = "number", height = "number", color = "color",
  background = "color",
}

-- Each kind of widget: its properties, whether it holds other widgets
-- ('only' names the kinds it takes, when not any), and which property its
-- value is (changed by the person using the app).
local kinds = {
  screen = {container = true, props = {title = "text", spacing = "number", align = align_h,
                                       large_title = "boolean", tint = "color",
                                       icon = "text", tab_title = "text", badge = "text",
                                       close_button = "boolean",
                                       search_placeholder = "text", on_search = "function",
                                       on_refresh = "function"}},
  tabs = {container = true, only = {screen = true}, value = "integer",
          props = {value = "integer", tint = "color", on_change = "function"}},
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
  text_field = {value = "text", props = {value = "text", title = "text", placeholder = "text",
                                        secure = "boolean", keyboard = keyboards, lines = "number",
                                        on_change = "function", on_submit = "function"}},
  number_field = {value = "number", props = {value = "number", title = "text",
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
  date_picker = {value = "number", props = {value = "number", title = "text", min = "number",
                                           max = "number", mode = list("date", "time", "datetime"),
                                           style = list("compact", "graphical", "wheel"),
                                           on_change = "function"}},
  color_picker = {value = "color", props = {value = "color", title = "text", opacity = "boolean",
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
  map = {props = {center = "position", distance = "number", markers = "markers", lines = "lines",
                  style = list("standard", "satellite", "hybrid"), user_location = "boolean",
                  on_select = "function", on_tap = "function"}},
  video = {revises = "playing",
           props = {file = "text", url = "text", playing = "boolean", loop = "boolean", muted = "boolean",
                    controls = "boolean", on_end = "function"}},
  webview = {props = {html = "text", url = "text", file = "text", on_message = "function"}},
  camera = {props = {fit = list("fit", "fill"), on_touch = "function"}},
  progress = {props = {value = "number", title = "text"}},
  spacer = {props = {}},
  divider = {props = {}},
}

-- Starting values.
local defaults = {
  text_field = {value = ""},
  slider = {value = 0, min = 0, max = 1},
  switch = {value = false},
  checkbox = {value = false},
  stepper = {value = 0},
  picker = {value = 1, items = {}},
  list = {items = {}},
  color_picker = {value = "#007AFF"},
  tabs = {value = 1},
}

local methods = {}
local widget_mt = {}

-- An item as scripts see it: its title alone, or a copy of its fields.
local function plain_item(item)
  if item.subtitle == nil and item.detail == nil and item.icon == nil and item.color == nil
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
    local other = closest(key, kind.props, common)
    error(r.type .. " has no property '" .. tostring(key) .. "'" ..
          (other and ". Did you mean '" .. other .. "'?" or ""), level + 1)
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
  -- The app reads the file later, from the script's folder.
  if key == "file" and value then value = in_module(value) end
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

-- What a constructor's single value would be, to show how to give it.
local function example(kind_name)
  local props = kinds[kind_name].props
  if kinds[kind_name].container then return "...widgets..." end
  return (props.title and "title" or props.text and "text" or props.symbol and "symbol" or
          props.value and "value" or "width") .. " = ..."
end

local function new_widget(kind_name, props, level)
  local kind = kinds[kind_name]
  next_id = next_id + 1
  local w = setmetatable({}, widget_mt)
  local r = {id = next_id, type = kind_name, props = {}, children = {}, rev = 0}
  records[w] = r
  by_id[r.id] = w
  for k, v in pairs(defaults[kind_name] or {}) do r.props[k] = v end
  if kind_name == "date_picker" then r.props.value = now() end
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
  ui[name] = stand_in(function(props, ...)
    if props ~= nil and (type(props) ~= "table" or records[props]) or ... ~= nil then
      error("ui." .. name .. " takes its values in one table: ui." .. name .. "({" .. example(name) .. "})", 2)
    end
    local w = new_widget(name, props, 2)
    return w   -- not a tail call, which would hide this frame from 'level'
  end)
end

-- widget:add({child, ...}): adds widgets at the end.
function methods.add(w, ...)
  for i = 1, select("#", ...) do
    attach(w, (select(i, ...)), nil, 2)
  end
  return w
end

function methods.insert(w, widget, index)
  attach(w, widget, index, 2)
  return w
end

-- widget:remove(child or index): takes a widget out; returns it.
function methods.remove(w, widget)
  local r = record_of(w, 2)
  local child = widget
  if is_integer(widget) then
    child = r.children[widget]
    if child == nil then return nil end
  else
    local cr = record_of(widget, 2)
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

-- widget:set({...}): changes several properties.
function methods.set(w, props, ...)
  local r = record_of(w, 2)
  if type(props) ~= "table" or records[props] or ... ~= nil then
    error("widget:set takes the properties by name: widget:set({" .. example(r.type) .. "})", 2)
  end
  for k, v in pairs(props) do set_property(w, r, k, v, 2) end
  return w
end
methods.set = stand_in(methods.set)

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
    return "a button in a Home Screen widget needs an 'action', the text that app.event().button "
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
    return nil, "expected something made with ui, such as ui.vstack({...}), got "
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

-- Sends what is shown to the app, if anything changed. Returns true, or nil, a
-- reason and a code.
local function flush(level)
  send_pictures()
  if not shown or not dirty then return true end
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
  local _, reason, code = app(level and level + 1, "render", nil, encode({layers = list}))
  if code then return nil, reason, code end
  return true
end

local function as_screen(w, name)
  local r = records[w]
  if r.type == "tabs" and name ~= "show" then
    error("tabs can only be shown with ui.show", 3)
  end
  if r.type == "screen" or r.type == "tabs" then return w end
  return new_widget("screen", {w}, 3)
end

-- ui.show(screen or tabs): shows a screen in place of every other.
function ui.show(screen)
  local w = as_screen(screen, "show")
  layers = {new_layer(0, w)}
  shown = true
  dirty = true
  local ok, reason, code = flush(2)
  if not ok then
    shown, layers = false, {}
    return nil, reason, code
  end
  return w
end

-- ui.push(screen): shows a screen on top, with a back button.
function ui.push(screen)
  if not shown then error("call ui.show before ui.push", 2) end
  local w = as_screen(screen, "push")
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
function ui.sheet(screen, options)
  if not shown then error("call ui.show before ui.sheet", 2) end
  local w = as_screen(screen, "sheet")
  if is_shown(w) then error("the screen is already shown", 2) end
  if options.size and options.size ~= "medium" and options.size ~= "large" then
    error("ui.sheet: 'size' must be 'medium' or 'large'", 2)
  end
  next_layer = next_layer + 1
  local layer = new_layer(next_layer, w)
  for key, value in pairs(options) do layer[key] = value end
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

local function dialog(fields)
  local ok, reason, code = flush(3)
  if not ok then return nil, reason, code end
  return app(2, "dialog", fields)
end

-- ui.alert: shows a message and waits for a button; returns the button's
-- text.
function ui.alert(title, message, buttons)
  local names = {}
  if type(buttons) == "string" then buttons = {buttons} end
  for i, button in ipairs(buttons or {}) do
    if type(button) ~= "string" and type(button) ~= "number" then
      error("ui.alert: 'buttons' must be a list of strings", 2)
    end
    names[i] = tostring(button)
  end
  if names[1] == nil then names[1] = "OK" end
  local index, reason, code = dialog({kind = "alert", title = title, message = message, buttons = names})
  if code then return nil, reason, code end
  return names[index] or names[#names]
end

-- ui.confirm: asks a yes-or-no question.
function ui.confirm(title, message, action)
  local index, reason, code = dialog({kind = "confirm", title = title, message = message,
                                      buttons = {"Cancel", action or "OK"}})
  if code then return nil, reason, code end
  return index == 2
end

-- ui.prompt: asks for text; returns it, or nil when cancelled.
function ui.prompt(title, message, text, placeholder)
  local answer, reason, code = dialog({kind = "prompt", title = title, message = message, text = text or "",
                                       placeholder = placeholder or "", buttons = {"Cancel", "OK"}})
  if code then return nil, reason, code end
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

local function start_timer(seconds, call, repeating, name)
  if not (seconds >= 0) then error("'" .. name .. "' must not be negative", 3) end
  if repeating and seconds < 0.01 then seconds = 0.01 end
  next_timer = next_timer + 1
  local t = setmetatable({}, timer_mt)
  timers[next_timer] = {fn = call, repeating = repeating, object = t}
  local _, reason, code = app(3, "timer", {id = next_timer, seconds = seconds, repeats = repeating})
  if code then
    timers[next_timer] = nil
    return nil, reason, code
  end
  return t
end

-- ui.after: calls 'call' once, later, while the interface is open.
function ui.after(delay, call)
  local timer, reason, code = start_timer(delay, call, false, "delay")
  if not timer then return nil, reason, code end
  return timer
end

-- ui.every: calls 'call' repeatedly while the interface is open.
function ui.every(interval, call)
  local timer, reason, code = start_timer(interval, call, true, "interval")
  if not timer then return nil, reason, code end
  return timer
end

-- }======================================================


-- {======================================================
-- Sharing and choosing
-- =======================================================

-- A list of strings among the arguments of a function, or nothing.
local function check_strings(value, name)
  if value == nil then return {} end
  local strings, expected = convert("strings", value)
  if strings == nil then error("'" .. name .. "' must be " .. expected, 3) end
  return strings
end

-- ui.share: offers things to other apps. Returns true, or nil when the person
-- cancelled.
function ui.share(text, options)
  local files, reason, code = {options.file}, nil, nil
  for _, path in ipairs(check_strings(options.files, "files")) do files[#files + 1] = path end
  for i, path in ipairs(files) do
    files[i], reason, code = resolve(path, false)
    if not files[i] then return nil, reason, code end
  end
  if text == nil and options.url == nil and options.image == nil and files[1] == nil then
    error("ui.share needs a text, a url, a file or an image", 2)
  end
  local ok
  ok, reason, code = flush(2)
  if not ok then return nil, reason, code end
  ok, reason, code = app(2, "share", {text = text, url = options.url, files = files,
                                      has_image = options.image ~= nil}, options.image)
  if code then return nil, reason, code end
  return ok or nil
end

-- Lets the person choose files, which are copied to a folder of the
-- script's. Returns the path of the copy, or a list of them for 'multiple';
-- nil when cancelled. The library's functions end with it.
local function pick(call, options, fields)
  local folder = options.folder or "Picked"
  -- Asked about something in it, since the script's own folder can be used too.
  local allowed, reason, code = resolve(folder .. "/file", true)
  if not allowed then return nil, reason, code end
  fields.folder = resolve(folder, false)
  fields.multiple = options.multiple == true
  local ok
  ok, reason, code = flush(2)
  if not ok then return nil, reason, code end
  local names
  names, reason, code = app(2, call, fields)
  if code then return nil, reason, code end
  if names == nil then return nil end
  for i, name in ipairs(names) do
    names[i] = folder == "." and name or folder .. "/" .. name
  end
  if options.multiple then return names end
  return names[1]
end

local photo_kinds = list("photo", "video", "any")

function ui.photo_picker(options)
  local kind = options.type or "photo"
  if not photo_kinds.enum[kind] then error("ui.photo_picker: 'type' must be one of " .. photo_kinds.names, 2) end
  return pick("pick_photos", options, {kind = kind})
end

function ui.file_picker(options)
  return pick("pick_files", options, {types = check_strings(options.types, "types")})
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
  r.image:draw(function() fn(timed({dt = dt, widget = w})) end)
  show_picture(r)
end

local function canvas_record(w, name)
  local r = record_of(w, 3)
  if r.type ~= "canvas" then error("only a canvas has '" .. name .. "'", 3) end
  if drawing() == nil then error("ui.canvas needs the 'graphics' library", 3) end
  return r
end

-- canvas:draw: graphics functions draw on the canvas while 'draw' runs.
function methods.draw(w, draw)
  local r = canvas_record(w, "draw")
  if r.image == nil then
    r.waiting = r.waiting or {}
    r.waiting[#r.waiting + 1] = draw
  else
    r.image:draw(function() draw(w) end)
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
  r.image = graphics.new_image({size = {width, height}, scale = scale})
  r.size = {width, height, scale}
  if old and r.props.on_draw == nil then
    r.image:draw(function() graphics.draw_image({old, at = {0, 0}}) end)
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
  elseif t == "color" then
    return as_color(v) or r.props.value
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
  return fn(timed({id = id, phase = event.phase, x = x, y = y,
                   dx = known and x - known.x or 0, dy = known and y - known.y or 0,
                   picture_x = event.picture_x, picture_y = event.picture_y,
                   taps = event.taps, radius = event.radius, widget = w}, event.time))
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
    if place and p.on_tap then return p.on_tap(timed({place = place, widget = w})) end
  elseif name == "message" then
    if p.on_message then
      -- JSON, or nothing when the page sent no value.
      local message = event.json and decode(event.json)
      return p.on_message(timed({message = message, widget = w}))
    end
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
    if fn then return fn(w) end
  elseif name == "search" then
    if p.on_search then
      return p.on_search(timed({text = type(event.value) == "string" and event.value or "", widget = w}))
    end
  elseif name == "refresh" then
    if p.on_refresh then return p.on_refresh(w) end
  elseif name == "select" or name == "delete" then
    local fn = name == "select" and p.on_select or p.on_delete
    local index = event.index
    if fn and is_integer(index) then
      local details, what = {index = index, widget = w}, r.type == "map" and "marker" or "item"
      if what == "marker" then
        details.marker = deep_copy((p.markers or {})[index])
      else
        details.item = item_at(r, index)
      end
      if details[what] ~= nil then return fn(timed(details)) end
    end
  end
end

-- Called by the runtime at the end of every execution.
local function idle()
  local ok, reason = flush()
  if not ok then error(reason, 0) end
end

-- }======================================================

name_arguments(methods, "widget")

return ui, dispatch, idle, describe
