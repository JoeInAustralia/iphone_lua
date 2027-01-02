-- Makes a bump map of fine texture, such as fabric, bark or a painting, from
-- photos with the light from different sides. Fix the phone in place, looking
-- straight at the surface, darken the room and take one small lamp. Hold the
-- lamp about as high above the surface as it is to the side of it.

local sides = {
  {name = "the top", angle = 0},
  {name = "the top right", angle = 60},
  {name = "the bottom right", angle = 120},
  {name = "the bottom", angle = 180},
  {name = "the bottom left", angle = 240},
  {name = "the top left", angle = 300},
}

local photos, lights = {}, {}
local files

local status = ui.label({text = "", align = "center"})
local live = ui.camera({height = 300})
local result = ui.image({height = 300, hidden = true})
local button

local function ask()
  status.text = ("Photo %d of %d: light from %s"):format(#photos + 1, #sides, sides[#photos + 1].name)
end

local function work_out()
  status.text = "Working it out"
  local surface, reason = camera.relief({photos = photos, lights = lights})
  photos, lights = {}, {}
  button.title = "Start again"
  if not surface then
    status.text = reason
    return
  end
  files = {assert(surface:save_height_map("bump.png")), assert(surface:save_normal_map("bump-normal.png"))}
  status.text = "Saved as bump.png and bump-normal.png"
  result.file = files[1]
  result.hidden, live.hidden = false, true
end

button = ui.button({title = "Take photo", style = "prominent", on_tap = function()
  if live.hidden or button.title == "Start again" then
    result.hidden, live.hidden = true, false
    button.title = "Take photo"
    ask()
    return
  end
  local side = sides[#photos + 1]
  -- A moment for the phone to stop shaking from the tap.
  local photo, reason = camera.take_photo({"relief" .. #photos + 1 .. ".jpg", delay = 2})
  if not photo then
    status.text = reason
    return
  end
  photos[#photos + 1] = photo
  lights[#lights + 1] = {angle = side.angle, height = 45}
  if #photos < #sides then ask() else work_out() end
end})

camera.set({flash = "off"})
ask()
assert(ui.show(ui.screen({
  title = "Bump Map",
  live,
  result,
  status,
  button,
  ui.button({title = "Share", on_tap = function()
    if files then ui.share({files = files}) end
  end}),
})))
