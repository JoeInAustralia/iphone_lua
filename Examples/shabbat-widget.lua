-- A Home Screen widget with the next Shabbat and holiday times.
-- Data from Hebcal.com (CC BY 4.0).
--
-- Run it once in the app, then add the Lua widget to the Home Screen.
-- A daily shortcut can keep the location up to date: Run Lua Script with
-- this script and, as its input, a Dictionary with
--   latitude, longitude   from Get Current Location
--   timezone              such as Australia/Sydney
--   israel                optional, true for the Israel holiday schedule
-- The script remembers the location, so iOS can also refresh the widget
-- by itself. It asks for several weeks at a time, so the widget stays right
-- while the phone is offline.

local weeks = 5

-- Used until a shortcut gives the location.
local place = storage.get("shabbat place") or {
  latitude = -33.87,
  longitude = 151.21,
  timezone = "Australia/Sydney",
  israel = false,
}

local input = shortcuts.input_json()
if type(input) == "table" then
  for name in pairs(place) do
    local value = input[name]
    if value ~= nil and value ~= json.null and value ~= "" then
      place[name] = value
    end
  end
  storage.set({"shabbat place", value = place})
end

local now = date.now()

local function day(time)
  return date.format({time, format = "%Y-%m-%d"})
end

-- Candle lighting, havdalah, holidays and Torah portions. Starting three
-- days back finds a Shabbat or holiday that has already begun.
local response, reason = http.get({"https://www.hebcal.com/hebcal",
  timeout = 10,
  query = {
    v = 1, cfg = "json", c = "on", M = "on", maj = "on", s = "on",
    i = place.israel == true and "on" or "off",
    latitude = place.latitude,
    longitude = place.longitude,
    tzid = place.timezone,
    start = day(date.add({now, days = -3})),
    ["end"] = day(date.add({now, weeks = weeks})),
  },
})
if not response then error("Could not reach Hebcal: " .. reason, 0) end
if not response.ok then error("Hebcal gave status " .. response.status, 0) end
local data = assert(response:json())

-- Each time of rest: when candles are lit, and when it ends. A holiday
-- next to Shabbat makes one longer one, with candles lit more than once.
local rests = {}
local current
local names = {}   -- by day: the holiday or the Torah portion
for _, item in ipairs(data.items) do
  local date_only = item.date:sub(1, 10)
  if item.category == "candles" then
    current = current or {candles = date.parse(item.date)}
  elseif item.category == "havdalah" and current then
    current.havdalah = date.parse(item.date)
    rests[#rests + 1] = current
    current = nil
  elseif item.category == "holiday" and item.yomtov then
    names[date_only] = item.title
  elseif item.category == "parashat" then
    names[date_only] = names[date_only] or item.title
  end
end

local function clock(time)
  return (date.format({time, format = "%a %I:%M %p"}):gsub(" 0", " "))
end

local function contents(rest, resting)
  -- Named after its last day, which is Shabbat in most weeks.
  local name = names[day(rest.havdalah)] or "Shabbat"
  return ui.vstack({
    spacing = 6,
    ui.label({text = name, style = "headline", lines = 2}),
    ui.label({text = (date.format({rest.havdalah, format = "%d %B"}):gsub("^0", "")),
             style = "caption", color = "secondary"}),
    ui.spacer(),
    ui.hstack({
      ui.image({symbol = "flame.fill", color = "orange", width = 16, height = 16}),
      ui.label({text = clock(rest.candles), style = "subheadline", bold = not resting}),
    }),
    ui.hstack({
      ui.image({symbol = "moon.stars.fill", color = "indigo", width = 16, height = 16}),
      ui.label({text = clock(rest.havdalah), style = "subheadline", bold = resting}),
    }),
  })
end

-- Each time of rest shows from the end of the one before it, and again
-- when the candles are lit, with the other time in bold.
local entries = {}
local from = 0
for _, rest in ipairs(rests) do
  if rest.havdalah > now then
    entries[#entries + 1] = {at = from, contents(rest, false)}
    entries[#entries + 1] = {at = rest.candles, contents(rest, true)}
  end
  from = rest.havdalah
end

-- Only seen when nothing has refreshed the widget for weeks.
entries[#entries + 1] = {
  at = from,
  ui.label({text = "Tap to update the Shabbat times", style = "caption"}),
  tap = "shabbat-widget.lua",
}

widgets.timeline({entries = entries, refresh = 24 * 3600})
print("The widget has times until " .. date.format({from, format = "%d %B %Y"}))
