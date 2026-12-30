-- An explorer's instruments: a compass, and what else the phone can tell.
-- Turn around, climb some stairs, cover the top of the screen, and nod or
-- shake your head if you wear AirPods that can feel it.

local ink, faint, red = "#F4EFE1", "#9FB3A5", "#E4572E"
local compass, height, pressure
local activity, battery = "?", "?"
local covered, nods, shakes = 0, 0, 0

local function round(value, places)
  return value and ("%." .. places .. "f"):format(value) or "?"
end

local function draw_compass(x, y, radius)
  graphics.set_text_align("center", "middle")
  graphics.circle(x, y, radius, faint, 2)
  graphics.push()
  -- The dial turns the other way, so that N stays in the north.
  graphics.rotate(math.rad(compass and -compass.heading or 0), x, y)
  for angle = 0, 345, 15 do
    graphics.push()
    graphics.rotate(math.rad(angle), x, y)
    graphics.line(x, y - radius, x, y - radius + (angle % 90 == 0 and 14 or 7), ink, 2)
    graphics.pop()
  end
  graphics.set_font(26, "system", "bold")
  for i, name in ipairs{"N", "E", "S", "W"} do
    graphics.push()
    graphics.rotate(math.rad((i - 1) * 90), x, y)
    graphics.text(name, x, y - radius + 34, i == 1 and red or ink)
    graphics.pop()
  end
  graphics.pop()
  graphics.polygon({{x, y - radius - 14}, {x - 8, y - radius - 2}, {x + 8, y - radius - 2}}, red)
  graphics.set_font(44, "system", "bold")
  graphics.text(compass and round(compass.heading, 0) .. "°" or "?", x, y, ink)
  graphics.set_font(14)
  graphics.text(compass and "from " .. compass.north .. " north" or "no compass", x, y + 32, faint)
end

local function draw()
  local w, h = graphics.width(), graphics.height()
  graphics.clear("#1F3B34")
  local radius = math.min(w * 0.36, h * 0.24)
  draw_compass(w / 2, 90 + radius, radius)
  local y = 130 + 2 * radius
  local step = math.min(44, (h - y - 20) / 6)
  for _, row in ipairs{
    {"Climbed", round(height, 1) .. " m"},
    {"Air pressure", round(pressure, 1) .. " hPa"},
    {"You are", activity},
    {"Battery", battery},
    {"Covered", covered .. " times"},
    {"Nods and shakes", nods .. " and " .. shakes},
  } do
    graphics.set_font(18)
    graphics.set_text_align("left", "top")
    graphics.text(row[1], 28, y, faint)
    graphics.set_font(20, "system", "bold")
    graphics.set_text_align("right", "top")
    graphics.text(row[2], w - 28, y, ink)
    y = y + step
  end
end

graphics.show{title = "Explorer", background = "#1F3B34", on_draw = draw}

-- Not every device has every sensor.
local function watch(sensor, fn, rate)
  if not sensors.available(sensor) then return end
  local ok, problem = pcall(sensors.watch, sensor, fn, rate)
  if not ok then print(problem) end
end

local function on(sensor, trigger, fn)
  if not sensors.available(sensor) then return end
  local ok, problem = pcall(sensors.on, trigger, fn)
  if not ok then print(problem) end
end

watch("compass", function(reading) compass = reading end, 30)
watch("height", function(reading) height = reading.height end)
watch("pressure", function(reading) pressure = reading.pressure end)
watch("activity", function(reading) activity = reading.activity end)
watch("battery", function(reading)
  battery = (reading.level and round(reading.level, 0) .. "%, " or "") .. reading.state
end)
on("proximity", "covered", function()
  covered = covered + 1
  -- The screen is dark now, so this says that it counted.
  if haptics.available() then haptics.play("light") end
end)
on("head", "nod", function() nods = nods + 1 end)
on("head", "head_shake", function() shakes = shakes + 1 end)
