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
-- It returns the library table, the event dispatcher and the idle function.
-- Only the base library may be relied on: scripts can run without the
-- others.

local request, encode, decode = ...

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

-- The screens shown, the first at the bottom of the navigation stack.
local screens = {}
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

-- Converts 'v' for a property of type 't'; returns the value, or nil and
-- what was expected.
local function convert(t, v)
  if t == "text" then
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
        for _, key in ipairs{"title", "subtitle", "detail", "icon", "colour"} do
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
  elseif type(t) == "table" then
    if t.enum[v] then return v end
    return nil, "one of " .. t.names
  end
  return v
end

local align_h = list("leading", "center", "trailing")
local align_v = list("top", "center", "bottom")
local keyboards = list("default", "email", "url", "number", "decimal", "phone")

-- Properties every widget has.
local common = {
  hidden = "boolean", enabled = "boolean", padding = "number",
  width = "number", height = "number", colour = "colour",
  background = "colour",
}

-- Each kind of widget: its properties, whether it holds other widgets,
-- and which property its value is (changed by the person using the app).
local kinds = {
  screen = {container = true, props = {title = "text", spacing = "number", align = align_h}},
  vstack = {container = true, props = {spacing = "number", align = align_h}},
  hstack = {container = true, props = {spacing = "number", align = align_v}},
  scroll = {container = true, props = {spacing = "number", align = align_h,
                                       horizontal = "boolean"}},
  form = {container = true, props = {}},
  section = {container = true, props = {title = "text", footer = "text"}},
  label = {props = {text = "text", align = align_h, bold = "boolean",
                    italic = "boolean", monospaced = "boolean", lines = "number",
                    style = list("large_title", "title", "title2", "title3", "headline",
                                 "subheadline", "body", "callout", "footnote", "caption")}},
  button = {props = {title = "text", icon = "text", on_tap = "function",
                     style = list("plain", "bordered", "prominent", "destructive")}},
  textfield = {value = "text", props = {value = "text", title = "text", placeholder = "text",
                                        secure = "boolean", keyboard = keyboards,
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
  list = {props = {items = "items", on_select = "function", on_delete = "function"}},
  image = {props = {symbol = "text", file = "text", fit = list("fit", "fill")}},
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
}

local methods = {}
local widget_mt = {}

-- An item as scripts see it: its title alone, or a copy of its fields.
local function plain_item(item)
  if item.subtitle == nil and item.detail == nil and item.icon == nil and item.colour == nil then
    return item.title
  end
  local c = {}
  for k, f in pairs(item) do c[k] = f end
  return c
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
  r.props[key] = value
  if kind.value and key == "value" then r.rev = r.rev + 1 end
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

local function is_on_screen_stack(w)
  for _, s in ipairs(screens) do
    if rawequal(s, w) then return true end
  end
  return false
end

local function attach(parent, child, index, level)
  local pr = record_of(parent, level + 1)
  local cr = record_of(child, level + 1)
  if not kinds[pr.type].container then
    error(pr.type .. " cannot hold other widgets", level + 1)
  end
  if cr.type == "screen" then
    error("a screen cannot go inside another widget", level + 1)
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

local function serialize(w)
  local r = records[w]
  local props = {}
  for k, v in pairs(r.props) do
    props[k] = type(v) == "function" and true or v
  end
  local children = {}
  for i, c in ipairs(r.children) do children[i] = serialize(c) end
  return {id = r.id, type = r.type, rev = r.rev, props = props, children = children}
end

-- Sends the screens to the app, if anything changed.
local function flush(level)
  if not shown or not dirty then return end
  dirty = false
  local list = {}
  for i, s in ipairs(screens) do list[i] = serialize(s) end
  app(level and level + 1, "render", nil, encode({screens = list}))
end

local function as_screen(w, name)
  local r = records[w]
  if r == nil then
    error("bad argument #1 to '" .. name .. "' (widget expected, got " .. type(w) .. ")", 3)
  end
  if r.type == "screen" then return w end
  return new_widget("screen", {w}, 3)
end

-- ui.show(screen): shows a screen in place of every other.
function ui.show(w)
  w = as_screen(w, "show")
  screens = {w}
  shown = true
  dirty = true
  flush(2)
  return w
end

-- ui.push(screen): shows a screen on top, with a back button.
function ui.push(w)
  if not shown then error("call ui.show before ui.push", 2) end
  w = as_screen(w, "push")
  if is_on_screen_stack(w) then error("the screen is already shown", 2) end
  screens[#screens + 1] = w
  dirty = true
  return w
end

-- ui.pop(): goes back to the screen below; returns the one removed.
function ui.pop()
  if #screens < 2 then return nil end
  local top = screens[#screens]
  screens[#screens] = nil
  dirty = true
  return top
end

-- ui.screens(): the screens shown, bottom first.
function ui.screens()
  local copy = {}
  for i, s in ipairs(screens) do copy[i] = s end
  return copy
end

-- ui.close(): closes the interface and ends the program.
function ui.close()
  if not shown then return end
  shown = false
  screens = {}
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
  end
  return v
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
    local depth = event.depth
    if is_integer(depth) and depth >= 1 then
      while #screens > depth do screens[#screens] = nil end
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
  elseif name == "change" or name == "submit" then
    if kinds[r.type].value == nil then return end
    local v = event_value(r, event.value)
    if p.value ~= v then
      p.value = v
      dirty = true
    end
    local fn = name == "change" and p.on_change or p.on_submit
    if fn then return fn(v, w) end
  elseif name == "select" or name == "delete" then
    local fn = name == "select" and p.on_select or p.on_delete
    local index = event.index
    if fn and is_integer(index) then
      local item = item_at(r, index)
      if item ~= nil then return fn(index, item, w) end
    end
  end
end

-- Called by the runtime at the end of every execution.
local function idle()
  flush()
end

-- }======================================================

return ui, dispatch, idle
