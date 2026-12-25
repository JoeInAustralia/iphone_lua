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
  graphics.ellipse(w / 2, h * 0.36, 120, open, "#F2C14E")
  graphics.ellipse(w / 2, h * 0.36, 12, open * 0.9, "black")

  graphics.rounded_rect(40, h * 0.58, w - 80, 16, 8, "#FFFFFF33")
  if awake > 1 then
    graphics.rounded_rect(40, h * 0.58, math.max(16, (w - 80) * awake / 100), 16, 8, "#F2C14E")
  end

  graphics.set_text_align("center", "top")
  graphics.set_font(26, "system", "bold")
  local y = h * 0.66
  for line in words[state]:gmatch("[^\n]+") do
    graphics.text(line, w / 2, y, "white")
    y = y + 34
  end
  if state == "won" or state == "lost" then
    graphics.set_font(18)
    graphics.text(("%.1f seconds. Clap to play again"):format(taken), w / 2, y + 10, "white")
  end
end

local function finish(result, time)
  state = result
  taken = time - started
end

graphics.show{title = "Don't wake the dragon", background = "#16324F", on_draw = draw}

sound.on("clap", function(clap)
  if state ~= "carrying" then
    awake, started, state = 0, clap.time, "carrying"
  end
end)

sensors.watch("acceleration", function(reading)
  if state ~= "carrying" then return end
  -- Small movements are free, and the dragon slowly dozes off again.
  awake = math.max(0, awake + math.max(0, reading.total - 1.5) * 2 - 0.3)
  if awake >= 100 then
    awake = 100
    finish("lost", reading.time)
  end
end, 30)

sensors.on("put_down", function(event)
  if state == "carrying" then finish("won", event.time) end
end)
