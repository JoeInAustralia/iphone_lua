-- Tablets: asks every evening whether you have taken your tablets, and asks
-- again after ten minutes when you have not. Run it once in the app to start.
--
-- The buttons run this script again, out of sight. Each time it plans the
-- questions of the next seven days, so it goes on when you ignore one.

local hour, minute = 20, 0
local again = 10 * 60  -- seconds

local function ask(id, options)
  options.id = id
  options.title = "Tablets"
  options.body = "Have you taken them?"
  options.buttons = {"Taken", "Not yet"}
  assert(notifications.schedule(options))
end

local today = os.date("*t")
local first
for day = today.day, today.day + 7 do
  local time = os.time{year = today.year, month = today.month, day = day, hour = hour, min = minute}
  if time > os.time() then
    first = first or time
    -- The same id every time, so that it replaces the one planned before.
    ask("tablets " .. os.date("%Y-%m-%d", time), {at = time})
  end
end

local event = app.event()
if event.button == "Taken" then
  storage.update({"tablets taken", change = function(taken)
    taken = taken or {}
    taken[#taken + 1] = os.date("%Y-%m-%d %H:%M")
    return taken
  end})
elseif event.source == "notification" then
  ask("tablets again", {delay = again})
else
  local taken = storage.get({"tablets taken", default = {}})
  print("Taken " .. #taken .. " times" .. (#taken > 0 and ", last on " .. taken[#taken] or ""))
  print("The next question is on " .. os.date("%A at %H:%M", first))
end
