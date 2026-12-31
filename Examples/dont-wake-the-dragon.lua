-- Don't wake the dragon!
-- Clap to begin, then carry the phone across the room. Every jolt wakes the
-- dragon a little; put the phone down gently before it is wide awake.

local awake = 0       -- 0 asleep, 100 wide awake
local state = "ready" -- "ready", "carrying", "won" or "lost"
local started, taken = 0, 0

local words = {
  ready = "Clap to begin",
  carrying = "Carry me to the other side\nand put me down",
  won = "Still asleep. You win!",
  lost = "The dragon is awake!",
}

local function draw()
  local w, h = graphics.width(), graphics.height()
  graphics.clear(state == "lost" and "#7A1F1F" or "#16324F")

  -- The eye opens as the dragon wakes.
  local open = 4 + awake * 0.9
  graphics.ellipse({center = {w / 2, h * 0.36}, radii = {120, open}, color = "#F2C14E"})
  graphics.ellipse({center = {w / 2, h * 0.36}, radii = {12, open * 0.9}, color = "black"})

  graphics.rounded_rect({x = 40, y = h * 0.58, width = w - 80, height = 16, corner_radius = 8, color = "#FFFFFF33"})
  if awake > 1 then
    graphics.rounded_rect({x = 40, y = h * 0.58, width = math.max(16, (w - 80) * awake / 100), height = 16, corner_radius = 8, color = "#F2C14E"})
  end

  graphics.set_text_align({horizontal = "center", vertical = "top"})
  graphics.set_font({"system", size = 26, style = "bold"})
  local y = h * 0.66
  for line in words[state]:gmatch("[^\n]+") do
    graphics.text({line, at = {w / 2, y}, color = "white"})
    y = y + 34
  end
  if state == "won" or state == "lost" then
    graphics.set_font({size = 18})
    graphics.text({("%.1f seconds. Clap to play again"):format(taken), at = {w / 2, y + 10}, color = "white"})
  end
end

local function finish(result, time)
  state = result
  taken = time - started
end

graphics.show({title = "Don't wake the dragon", background = "#16324F", on_draw = draw})

sound.on({"clap", on_event = function(clap)
  if state ~= "carrying" then
    awake, started, state = 0, clap.elapsed, "carrying"
  end
end})

sensors.watch({"acceleration", on_event = function(reading)
  if state ~= "carrying" then return end
  -- Small movements are free, and the dragon slowly dozes off again.
  awake = math.max(0, awake + math.max(0, reading.total - 1.5) * 2 - 0.3)
  if awake >= 100 then
    awake = 100
    finish("lost", reading.elapsed)
  end
end, rate = 30})

sensors.on({"put_down", on_event = function(event)
  if state == "carrying" then finish("won", event.elapsed) end
end})
