-- Treasure hunt: a treasure is buried somewhere near you, outdoors. The
-- beeps get higher and faster as you come closer.

local reach = 8  -- metres; the GPS is not much better than this

local function round(x) return math.floor(x + 0.5) end

local directions = {"north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west"}
local function direction(bearing) return directions[round(bearing / 45) % 8 + 1] end

local status = ui.label{text = "Finding out where you are...", style = "title", align = "center"}
local detail = ui.label{text = "", colour = "secondary", align = "center"}
ui.show(ui.screen{title = "Treasure Hunt", ui.spacer{}, status, detail, ui.spacer{}})

local here = location.current(30)
local treasure = location.destination(here, math.random(0, 359), math.random(40, 80))
local distance = location.distance(here, treasure)
local best = distance
local steps = 0
local found = false

local function show()
  status.text = round(distance) .. " m to go"
  detail.text = steps .. " steps, to within " .. round(here.accuracy) .. " m"
end
show()
speech.say("The treasure is " .. round(distance) .. " metres to the "
           .. direction(location.bearing(here, treasure)), {language = "en", wait = false})

local watching, counting
watching = location.watch(function(position)
  here = position
  distance = location.distance(here, treasure)
  show()
  if distance < best - 10 then
    best = distance
    haptics.play("light")  -- getting warmer
  end
  if distance <= reach then
    found = true
    watching:stop()
    if counting then counting:stop() end
    status.text = "You found it!"
    haptics.pattern{{at = 0}, {at = 0.15}, {at = 0.3, seconds = 0.6}}
    for _, note in ipairs{"C5", "E5", "G5", "C6"} do sound.beep(note, 0.2) end
    speech.say("You found it, in " .. steps .. " steps!", {language = "en"})
  end
end)

-- Not every device counts steps, and you may say no.
local ok, listener = pcall(sensors.on, "steps", function(event) steps = event.steps end)
if ok then counting = listener end

local function beep()
  if found then return end
  local nearness = math.max(0, 1 - distance / 100)
  sound.beep(300 + 900 * nearness, 0.12, {wait = false})
  ui.after(2 - 1.7 * nearness, beep)
end
ui.after(3, beep)
