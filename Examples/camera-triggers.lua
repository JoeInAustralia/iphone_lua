-- A camera that takes a photo when you tap, clap, ask Siri, move or show it
-- a code. Lean the phone against something, choose what sets it off, and wait.

local count = 0

local status = ui.label({text = "Tap, or switch on a trigger", align = "center"})
local last = ui.image({height = 160, hidden = true})

-- What the camera does at every trigger, whatever it was.
trigger.on(function(event)
  local why = event.source
  if why == "movement" then
    why = ("movement in %.0f%% of the picture"):format(event.amount * 100)
  elseif why == "barcode" then
    why = event.text
  end
  local photo = assert(camera.take_photo())
  count = count + 1
  status.text = ("Photo %d: %s"):format(count, why)
  last.file = photo
  last.hidden = false
end)

-- A switch that decides whether something counts as a trigger.
local function choice(title, options)
  local listener
  return ui.switch({title = title, on_change = function(w)
    if w.value then listener = assert(trigger.use(options)) else listener:stop() end
  end})
end

ui.show(ui.screen({
  title = "Camera",
  ui.camera({height = 320}),
  status,
  ui.button({title = "Take photo", style = "prominent", on_tap = function() trigger.fire("a tap") end}),
  choice("Siri: Trigger LuaScript", "siri"),
  choice("Clap", "clap"),
  choice("Movement", {"movement", sensitivity = 0.6, gap = 4}),
  choice("Code", "barcode"),
  last,
}))
