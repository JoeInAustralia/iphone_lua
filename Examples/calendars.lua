-- One day in many calendars, and when some new years and holidays come next.
-- Choose another day at the top.

local shown = {
  {"hebrew", "Hebrew"}, {"islamic_umm_al_qura", "Islamic"}, {"chinese", "Chinese"},
  {"persian", "Persian"}, {"indian", "Indian"}, {"ethiopic", "Ethiopian"},
  {"coptic", "Coptic"}, {"japanese", "Japanese"}, {"buddhist", "Buddhist"},
}

local days = {
  {"Purim", "hebrew", "Adar", 14},
  {"Passover", "hebrew", "Nisan", 15},
  {"Rosh Hashanah", "hebrew", "Tishri", 1},
  {"Hanukkah", "hebrew", "Kislev", 25},
  {"Ramadan", "islamic_umm_al_qura", "Ramadan", 1},
  {"Chinese New Year", "chinese", 1, 1},
  {"Nowruz", "persian", 1, 1},
}

local function in_calendar(name, time)
  local pattern = name == "japanese" and "d MMMM G y" or name == "chinese" and "d MMMM" or "d MMMM y"
  return calendar.format({name, time = time, style = pattern})
end

local today = ui.section({title = "The same day", footer = "Until sunset, for the Hebrew and Islamic dates."})
local coming = ui.section({title = "Coming up"})

local function show(time)
  today:clear()
  for _, entry in ipairs(shown) do
    today:add(ui.row({title = entry[2], detail = in_calendar(entry[1], time)}))
  end

  local found = {}
  for _, entry in ipairs(days) do
    local name, id, month, day = table.unpack(entry)
    found[#found + 1] = {name = name, time = calendar.next({id, month = month, day = day, after = time})}
  end
  table.sort(found, function(a, b) return a.time < b.time end)
  coming:clear()
  for _, entry in ipairs(found) do
    coming:add(ui.row({title = entry.name, detail = calendar.format({"gregorian", time = entry.time, style = "EEE d MMM y"})}))
  end
end

show(date.now())
ui.show(ui.screen({
  title = "Calendars",
  ui.form({
    ui.section({ui.date_picker({title = "Day", mode = "date", value = date.now(),
                             on_change = function(w) show(w.value) end})}),
    today,
    coming,
  }),
}))
