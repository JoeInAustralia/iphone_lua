-- A camera that takes a photo when you tap, clap, move or show it a code.
-- Lean the phone against something, choose what sets it off, and wait.

local count = 0
local listeners = {}

local status = ui.label{text = "Tap, or switch on a trigger", align = "center"}
local last = ui.image{height = 160, hidden = true}

local function take(why)
  local photo = camera.take_photo()
  count = count + 1
  status.text = ("Photo %d: %s"):format(count, why)
  last.file = photo
  last.hidden = false
end

-- What each switch listens for while it is on.
local starts = {
  Clap = function()
    return sound.on("clap", function() take("a clap") end)
  end,
  Movement = function()
    return camera.on("movement", function(event)
      take(("movement in %.0f%% of the picture"):format(event.amount * 100))
    end, {sensitivity = 0.6, gap = 4})
  end,
  Code = function()
    return camera.on("barcode", function(code) take(code.text) end)
  end,
}

local function trigger(name)
  return ui.switch{title = name, on_change = function(on)
    if on then
      listeners[name] = starts[name]()
    elseif listeners[name] then
      listeners[name]:stop()
      listeners[name] = nil
    end
  end}
end

ui.show(ui.screen{
  title = "Camera",
  ui.camera{height = 320},
  status,
  ui.button{title = "Take photo", style = "prominent", on_tap = function() take("a tap") end},
  trigger("Clap"),
  trigger("Movement"),
  trigger("Code"),
  last,
})
