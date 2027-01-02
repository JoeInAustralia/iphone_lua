-- What a script can use on this phone, and if not, why.
--
-- Run it in the app for a list. In a shortcut, with Run Lua Script, it gives
-- the list as text: compare the two to see what works out of sight.
-- Checking asks for no permission and switches nothing on.

local groups = {
  {"Around the phone", {"bluetooth", "bluetooth_advertising", "nearby", "nearby_distance",
                        "local_network", "internet", "web_server", "homekit", "smart_home"}},
  {"Camera and sound", {"camera", "torch", "front_depth", "back_depth", "photo_library", "vision",
                        "microphone", "speaker"}},
  {"Sensors", {"motion", "magnetic_field", "compass", "pressure", "battery", "proximity", "activity",
               "head", "live_sensors", "live_steps", "step_history"}},
  {"Place", {"location", "location_updates", "addresses"}},
  {"The app and iOS", {"interface", "haptics", "notifications", "timers", "widgets", "shortcuts",
                       "triggers", "clipboard", "face_id", "file_writing"}},
}

local function mark(found)
  if not found.available then return "no" end
  return found.reason and "maybe" or "yes"
end

if not app.is_on_screen() then
  local lines = {}
  for _, group in ipairs(groups) do
    for _, name in ipairs(group[2]) do
      local found = app.capability(name)
      lines[#lines + 1] = name .. ": " .. mark(found) .. (found.reason and ", " .. found.reason or "")
    end
  end
  return table.concat(lines, "\n")
end

local icons = {yes = "checkmark.circle.fill", maybe = "questionmark.circle", no = "xmark.circle"}

local function sections()
  local list = {}
  for _, group in ipairs(groups) do
    local section = {title = group[1]}
    for _, name in ipairs(group[2]) do
      local found = app.capability(name)
      section[#section + 1] = ui.row({title = name, subtitle = found.reason, icon = icons[mark(found)]})
    end
    list[#list + 1] = ui.section(section)
  end
  return list
end

ui.show(ui.screen({title = "What can it do?", ui.form(sections())}))
