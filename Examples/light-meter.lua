-- A light meter. Point the back of the phone at a sheet of paper and compare
-- places, lamps or times of day. To agree with a real light meter, hold that
-- at the paper, type what it says and tap Adjust.

-- What the camera's brightness is multiplied by. White paper reflects about
-- five times as much light as the medium gray that the camera expects.
local factor = storage.get("light_factor") or 0.2

local measured  -- the newest reading, before the factor

local function describe(lux)
  if lux < 1 then return "moonlight, or darker" end
  if lux < 20 then return "candlelight" end
  if lux < 200 then return "a living room in the evening" end
  if lux < 1000 then return "an office" end
  if lux < 10000 then return "by a window, or a cloudy day" end
  return "outdoors in daylight"
end

local function text_of(lux)
  return (lux < 10 and "%.1f lux" or "%.0f lux"):format(lux)
end

local value = ui.label({text = "Getting ready", align = "center", style = "title", bold = true})
local meaning = ui.label({text = "", align = "center"})
local real = ui.text_field({placeholder = "What a real light meter says", keyboard = "decimal"})

ui.show(ui.screen({
  title = "Light Meter",
  ui.camera({height = 280}),
  value,
  meaning,
  real,
  ui.button({title = "Adjust", on_tap = function()
    local lux = tonumber(real.value)
    if lux and lux > 0 and measured and measured > 0 then
      factor = lux / measured
      storage.set({"light_factor", value = factor})
      real.value = ""
    end
  end}),
}))

-- Only the middle of the picture counts.
assert(camera.watch_brightness({function(reading)
  measured = reading.brightness
  local lux = measured * factor
  value.text = text_of(lux)
  meaning.text = "Like " .. describe(lux)
end, rate = 3, area = {x = 0.3, y = 0.3, width = 0.4, height = 0.4}}))
