-- Find a phone: an arrow points to the other phone, with the distance.
-- Run it on both phones: one hides and the other seeks. Hold the seeking
-- phone upright, its back towards where the other may be.
-- Both need an Ultra Wideband chip: iPhone 11 or later, but not the SE.

local position, status = nil, ""

local picture = ui.canvas({height = 320, on_draw = function()
  local w, h = graphics.width(), graphics.height()
  graphics.clear()
  graphics.set_text_align({horizontal = "center", vertical = "middle"})
  if position and position.angle then
    graphics.push()
    graphics.translate({w / 2, h / 2 - 30})
    graphics.rotate(position.angle)
    graphics.polygon({points = {{0, -110}, {70, 70}, {0, 35}, {-70, 70}}, color = "green"})
    graphics.pop()
  elseif position then
    graphics.circle({center = {w / 2, h / 2 - 30}, radius = 70, color = "gray", line_width = 6})
  end
  graphics.set_font({"system", size = 34, style = "bold"})
  local text = position and position.distance and string.format("%.1f m", position.distance) or ""
  graphics.text({text, at = {w / 2, h - 30}, color = "gray"})
end})
local hint = ui.label({text = "", color = "gray"})

local function show_position(event)
  position = event.distance and event or nil
  if event.reason then
    status = event.reason
  elseif not event.angle then
    status = "Turn slowly until the arrow appears"
  elseif math.abs(event.angle) < 10 then
    status = "Straight ahead"
  else
    status = event.angle > 0 and "To the right" or "To the left"
  end
  hint.text = status
  picture:redraw()
end

local function hide()
  local host, reason = nearby.host({"find a phone",
    on_join = function(phone) hint.text = phone.name .. " is looking for you" end,
    on_leave = function(phone) hint.text = phone.name .. " has gone" end,
  })
  if not host then return ui.alert({"Could not hide", message = reason}) end
  hint.text = "Waiting for someone to seek"
  ui.show(ui.screen({title = "Hiding", ui.empty({icon = "eye.slash", title = "Hide This Phone"}), hint}))
end

local function seek()
  local other, reason = nearby.join("find a phone")
  if not other then return ui.alert({"Could not join", message = reason}) end
  -- iPhone 14 and later need the camera's help for the direction.
  local listener
  listener, reason = other:on_position(show_position)
  if not listener then return ui.alert({"Could not measure", message = reason}) end
  ui.show(ui.screen({title = other.name, picture, hint,
    ui.switch({title = "Use the camera", on_change = function(switch)
      listener:stop()
      listener, reason = other:on_position({show_position, camera = switch.value})
      if not listener then
        ui.alert({"Could not use the camera", message = reason})
        listener = assert(other:on_position(show_position))
      end
    end}),
  }))
end

ui.show(ui.screen({title = "Find a Phone",
  ui.button({title = "Seek", style = "prominent", size = "large", on_tap = seek}),
  ui.button({title = "Hide", size = "large", on_tap = hide}),
}))
