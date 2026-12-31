-- A panel for the wall: switches for the lights and sockets of your home, and
-- what its sensors say. It follows changes made elsewhere, such as in the
-- Home app or by hand, for as long as it stays on the screen.

-- What to show of the sensors, and how to say it.
local sensors = {
  temperature = function(value) return ("%.1f °C"):format(value) end,
  humidity = function(value) return ("%.0f%%"):format(value) end,
  contact = function(closed) return closed and "Closed" or "Open" end,
  motion = function(moving) return moving and "Movement" or "Quiet" end,
  current_lock = function(state) return state:gsub("^%l", string.upper) end,
}

local rooms, order = {}, {}

local function add(room, widget)
  room = room or "Elsewhere"
  if not rooms[room] then
    rooms[room] = ui.section({title = room})
    order[#order + 1] = room
  end
  rooms[room]:add(widget)
end

local latest = ui.label({text = "No changes yet", color = "secondary"})

local function note(event)
  latest.text = ("%s  %s: %s is %s"):format(os.date("%H:%M:%S"), event.accessory.name, event.name, tostring(event.value))
end

for _, accessory in ipairs(assert(homekit.accessories())) do
  for _, part in ipairs(accessory.services) do
    for _, about in ipairs(part:characteristics()) do
      local name, say = about.name, sensors[about.name]
      if name == "on" and about.writable and about.watchable then
        local switch
        switch = ui.switch({title = part.name, value = part:get("on") == true, on_change = function(w)
          -- Puts the switch back when the accessory does not answer.
          if not part:set({on = w.value}) then switch.value = not w.value end
        end})
        part:on_change({"on", on_event = function(event)
          switch.value = event.value
          note(event)
        end})
        add(part.room, switch)
      elseif say and about.watchable then
        local value = part:get(name)
        local row = ui.row({title = part.name, detail = value ~= nil and say(value) or "No answer"})
        part:on_change({name, on_event = function(event)
          row.detail = say(event.value)
          note(event)
        end})
        add(part.room, row)
      end
    end
  end
end

local form = ui.form({ui.section({latest})})
table.sort(order)
for _, room in ipairs(order) do form:add(rooms[room]) end
ui.show(ui.screen({title = "Home", form}))
