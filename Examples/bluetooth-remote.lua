-- Remote control: others find the iPhone as a Bluetooth device. The buttons
-- send lines of text, "tilt" says how the iPhone is held, and what the other
-- side sends is shown. bluetooth-remote.py is the other side, for a Raspberry
-- Pi or a computer.

-- Whole degrees, two numbers of two bytes each: pitch and roll.
local phone = assert(bluetooth.advertise({"Remote", values = {
  {"uart"},
  {"FFE1", value = {0, 0}, format = "<i2i2"},
}}))

local status = ui.label({text = "Nobody listens yet"})
local heard = ui.label({text = "", style = "headline"})

local function button(title, command)
  return ui.button({title = title, on_tap = function()
    phone:write({"uart", value = command .. "\n"})
  end})
end

phone:on_subscription(function(event)
  if event.name == "uart" then
    status.text = event.count > 0 and "Connected" or "Nobody listens"
  end
end)

phone:on_value({"uart", on_event = function(event) heard.text = event.value end})

-- Without the sensor, such as in the Simulator, just the buttons work.
local _, reason = sensors.watch({"tilt", on_event = function(event)
  phone:write({"FFE1", value = {math.floor(event.pitch), math.floor(event.roll)}})
end, rate = 10})
if reason then print(reason) end

ui.show(ui.screen({title = "Remote",
  status,
  button("Forward", "forward"),
  ui.hstack({button("Left", "left"), button("Stop", "stop"), button("Right", "right")}),
  button("Back", "back"),
  heard,
}))
