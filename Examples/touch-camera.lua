-- A camera that focuses where you touch the live picture. A double tap goes
-- back to the menu, and a long press takes a photo of what you press on.

local last = ui.image({height = 200, hidden = true})
local status = ui.label({text = "Touch the picture to focus", align = "center"})

local live = ui.camera({
  on_touch = function(touch)
    -- picture_x is missing beside the picture.
    if touch.phase == "began" and touch.picture_x then
      camera.set({focus = {x = touch.picture_x, y = touch.picture_y}})
      status.text = ("Focus at %.0f%%, %.0f%%"):format(touch.picture_x * 100, touch.picture_y * 100)
    end
  end,
})

local menu = ui.screen({
  title = "Menu",
  ui.button({title = "Camera", style = "prominent", on_tap = function()
    ui.push(ui.screen({title = "Camera", live, status}))
  end}),
  last,
})

trigger.on(function(event)
  if #ui.screens() == 1 then return end  -- on the menu
  if event.source == "double_tap" then
    camera.set({focus = "auto"})
    status.text = "Touch the picture to focus"
    ui.pop()
  else
    last.file = assert(camera.take_photo())
    last.hidden = false
    status.text = "Photo taken"
  end
end)
trigger.use("double_tap")
trigger.use("long_press")

ui.show(menu)
