-- Shows live what the phone recognises in the camera's view. Choose what to
-- look for, and point the camera at it.

local status = ui.label{text = "Getting ready", align = "center"}
local sights = {"text", "classify", "faces", "animals", "bodies", "hands"}
local listener

-- What to say about one thing, whatever it is.
local function describe(thing)
  if thing.text then return thing.text end
  if thing.fingers then return ("%s hand, %d fingers"):format(thing.side or "a", thing.fingers) end
  if thing.eyes then return ("face, turned %.0f°"):format(thing.yaw) end
  if thing.joints then
    local count = 0
    for _ in pairs(thing.joints) do count = count + 1 end
    return ("person, %d joints"):format(count)
  end
  return ("%s, %.0f%% sure"):format(thing.name or "hand", thing.confidence * 100)
end

local function look_for(sight)
  if listener then listener:stop() end
  -- The phone can need some seconds the first time it looks for something.
  status.text = "Getting ready"
  listener = vision.watch(sight, function(found)
    local lines = {}
    for i = 1, math.min(#found, 6) do lines[i] = describe(found[i]) end
    status.text = #lines > 0 and table.concat(lines, "\n") or "Nothing found"
  end, {rate = 4})
end

ui.show(ui.screen{
  title = "Look Around",
  ui.camera{height = 380},
  ui.picker{title = "Look for", items = {"Text", "Things", "Faces", "Animals", "People", "Hands"}, value = 1,
            on_change = function(index) look_for(sights[index]) end},
  status,
})
look_for("text")
