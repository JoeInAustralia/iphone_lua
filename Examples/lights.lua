-- The lights of a smart home hub: on a panel in the app, and on buttons in a
-- Home Screen widget.
--
-- Run it in the app. The first time it asks you to press the button of your
-- IKEA Dirigera hub. Then add the Lua widget to the Home Screen; touch and
-- hold it, choose Edit Widget and pick this script. A tap on a light in the
-- widget switches it without opening the app.

-- To choose which lights the widget has, and their order, name them here,
-- such as {"Desk lamp", "Ceiling"}. Otherwise it has as many as fit.
local favorites = {}

local event = app.event()
local on_screen = app.is_on_screen()

local home, reason, code = smart_home.connect()
if code == "not_found" and on_screen then
  home, reason = smart_home.pair({type = "dirigera"})
end

-- The lights, by room. Bulbs that make one lamp together count as one.
local function find_lights()
  local all, err = home:accessories({type = "lightbulb"})
  if not all then return nil, err end
  local found = {}
  for _, light in ipairs(all) do
    if not light.group then found[#found + 1] = light end
  end
  table.sort(found, function(a, b)
    if a.room ~= b.room then return (a.room or "") < (b.room or "") end
    return a.name < b.name
  end)
  return found
end

local lights
if home then lights, reason = find_lights() end

-- {======================================================
-- The widget
-- =======================================================

local function light_button(light)
  return ui.button({
    title = light.name,
    icon = light.on and "lightbulb.fill" or "lightbulb",
    style = light.on and "prominent" or "bordered",
    size = "small",
    grow = true,
    action = "light " .. light.id,
  })
end

-- Rows of buttons, and what applies to all of them below.
local function contents(shown, columns, rows, note)
  local widget = ui.vstack({spacing = 6})
  for row = 0, rows - 1 do
    local line = ui.hstack({spacing = 6})
    for column = 1, columns do
      local light = shown[row * columns + column]
      if light then line:add(light_button(light)) end
    end
    if shown[row * columns + 1] then widget:add(line) end
  end
  widget:add(ui.spacer())
  if note then
    widget:add(ui.label({text = note, style = "caption", color = "secondary", lines = 1}))
  else
    widget:add(ui.button({title = "All off", icon = "moon.fill", size = "small", grow = true, action = "off"}))
  end
  return widget
end

-- What the widget showed last is kept, for when the hub is out of reach.
local function update_widget()
  local shown, note = {}, nil
  if lights then
    for _, light in ipairs(lights) do
      if light.reachable then
        shown[#shown + 1] = {id = light.id, name = light.name, on = light:get("on") == true}
      end
    end
    if #favorites > 0 then
      local by_name, chosen = {}, {}
      for _, light in ipairs(shown) do by_name[light.name:lower()] = light end
      for _, name in ipairs(favorites) do chosen[#chosen + 1] = by_name[name:lower()] end
      shown = chosen
    end
    storage.set({"lights", value = shown})
  else
    shown = storage.get({"lights", default = {}})
    note = "Hub not reached at " .. os.date("%H:%M")
  end
  widgets.show({
    small = contents(shown, 1, 3, note),
    medium = contents(shown, 2, 3, note),
    large = contents(shown, 2, 7, note),
    refresh = 1800,
  })
end

-- }======================================================

if event.source == "widget" and event.button and lights then
  local wanted = event.button:match("^light (.+)")
  for _, light in ipairs(lights) do
    if light.id == wanted then
      light:toggle()
    elseif event.button == "off" and light.reachable then
      light:turn_off()
    end
  end
end

update_widget()
if not on_screen then return end
if not lights then error(reason or "Not paired with a hub", 0) end

-- {======================================================
-- The panel
-- =======================================================

local sections, order = {}, {}
local function section(room)
  room = room or "Elsewhere"
  if not sections[room] then
    sections[room] = ui.section({title = room})
    order[#order + 1] = sections[room]
  end
  return sections[room]
end

local problem = ui.label({text = "", color = "secondary"})
local function check(ok, why)
  problem.text = ok and "" or why
  return ok
end

for _, light in ipairs(lights) do
  local switch
  switch = ui.switch({title = light.name, value = light:get("on") == true, on_change = function(w)
    -- Goes back when the light does not answer.
    if not check(light:set({on = w.value})) then switch.value = not w.value end
  end})
  light:on_change({"on", on_event = function(change) switch.value = change.value end})
  section(light.room):add(switch)

  if light:has("brightness") then
    local moves = 0
    local slider = ui.slider({min = 1, max = 100, step = 1, value = light:get("brightness") or 1, on_change = function(w)
      -- Waits until the finger rests, so as not to flood the hub.
      moves = moves + 1
      local move = moves
      ui.after({delay = 0.25, call = function()
        if move == moves then check(light:set({brightness = w.value})) end
      end})
    end})
    light:on_change({"brightness", on_event = function(change) slider.value = change.value end})
    section(light.room):add(slider)
  end
end

local form = ui.form({})
for _, each in ipairs(order) do form:add(each) end

local scenes = home:scenes()
if scenes and #scenes > 0 then
  local list = ui.section({title = "Scenes"})
  for _, scene in ipairs(scenes) do
    list:add(ui.button({title = scene.name, on_tap = function() check(home:run_scene(scene.name)) end}))
  end
  form:add(list)
end
form:add(ui.section({problem}))

ui.show(ui.screen({title = home.name, form}))

-- }======================================================
