-- Measures the shape of something and saves it as a height map and a normal
-- map, for 3D programs. The Face ID camera suits small things: tap Measure,
-- then hold the screen 25 to 50 cm in front of them until the phone beeps.

local seconds = 5  -- to get the phone in place, for the Face ID camera

local sides = {"front", "back"}
local sensor = ui.picker({title = "Sensor", items = {"Face ID", "LiDAR"}, style = "segmented"})
local status = ui.label({text = "Nothing measured yet", align = "center"})
local picture = ui.image({height = 320, hidden = true})
local files

local function measure()
  local side = sides[sensor.value]
  status.text = "Hold the phone still"
  local surface, reason = camera.depth({camera = side, frames = 45, delay = side == "front" and seconds or 1})
  if not surface then
    status.text = reason
    return
  end
  if side == "front" then sound.beep() end
  files = {
    assert(surface:save_height_map({"height.png", smooth = 1})),
    assert(surface:save_normal_map({"normal.png", smooth = 1})),
  }
  -- 3D programs need this number to give the map its real depth.
  local depth = surface:height_range({smooth = 1}).difference * 1000
  status.text = ("%.1f mm from black to white"):format(depth)
  picture.file = files[1]
  picture.hidden = false
end

assert(ui.show(ui.screen({
  title = "Height Map",
  sensor,
  ui.button({title = "Measure", style = "prominent", on_tap = measure}),
  status,
  picture,
  ui.button({title = "Share", on_tap = function()
    if files then ui.share({files = files}) end
  end}),
})))
