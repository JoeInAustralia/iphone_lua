-- Keeps a list of the sounds around you, with the time of each. Leave it on
-- a table, and see later what it heard. Whistle to start the list afresh.

local heard = {}       -- the newest first
local last = {}        -- when each sound was last there, by name
local list = ui.list({hidden = true})
local nothing = ui.empty({icon = "ear", title = "Nothing Yet", message = "Make a noise, or wait for one."})

local function show()
  list.items = heard
  list.hidden = #heard == 0
  nothing.hidden = #heard > 0
end

assert(sound.watch_sounds({function(labels)
  local now = app.elapsed()
  for _, label in ipairs(labels) do
    -- A sound that goes on, or comes back at once, is one sound.
    if now - (last[label.name] or -10) > 3 then
      table.insert(heard, 1, {title = label.name, detail = os.date("%H:%M:%S")})
      heard[101] = nil
      show()
    end
    last[label.name] = now
  end
end, confidence = 0.6}))

sound.on({"whistle", on_event = function()
  heard = {}
  show()
end})

ui.show(ui.screen({title = "What Was That?", nothing, list}))
