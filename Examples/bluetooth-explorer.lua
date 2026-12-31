-- Shows the Bluetooth devices around you. Tap one to see what it has: values
-- that it sends by itself change as they come.

local rows, nearby = {}, ui.section({title = "Nearby"})
local open  -- the device that is connected

-- Bytes as text when they are readable, otherwise as numbers.
local function shown(value)
  if value == nil then return "?" end
  if type(value) ~= "string" then return tostring(value) end
  if value:find("^[%g ]+$") then return value end
  return (value:gsub(".", function(byte) return ("%02X "):format(byte:byte()) end))
end

local function show(device)
  if open then open:disconnect() end
  open = device
  local ok, reason = device:connect()
  if not ok then
    ui.alert({"No connection", message = reason})
    return
  end
  local form, sections = ui.form(), {}
  for _, about in ipairs(device:characteristics()) do
    if not sections[about.service] then
      sections[about.service] = ui.section({title = about.service})
      form:add(sections[about.service])
    end
    -- The service too, as two of them can have the same name.
    local name = about.service .. "/" .. about.name
    local row = ui.row({title = about.name, detail = about.writable and "can be written" or "waiting"})
    sections[about.service]:add(row)
    if about.readable then
      local value, reason = device:read(name)
      row.detail = reason or shown(value)
    end
    if about.watchable then
      device:on_value({name, on_event = function(event) row.detail = shown(event.value) end})
    end
  end
  ui.push(ui.screen({title = device.name or "Device", form}))
end

ui.show(ui.screen({title = "Bluetooth", ui.form({nearby})}))

bluetooth.watch({function(event)
  local device = event.device
  local signal = device.signal and device.signal .. " dBm" or ""
  local row = rows[device.id]
  if row then
    row.title, row.detail = device.name, signal
  else
    row = ui.row({title = device.name, detail = signal, on_tap = function() show(device) end})
    rows[device.id] = row
    nearby:add(row)
  end
end, repeats = true})
