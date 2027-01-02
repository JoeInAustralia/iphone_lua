-- homekit.lua
-- The 'homekit' library: reads and controls the accessories of the user's
-- homes, and runs their scenes.
--
-- HomeKit's own terms are kept: a home has accessories, an accessory has
-- services (a lamp, each socket of a power strip), and a service has
-- characteristics (on, brightness). The app sends the layout of the homes
-- in one piece; values are read and written one at a time. accessories.lua
-- has the accessories.
--
-- Without access to HomeKit (refused, or the app in the background), and when
-- an accessory does not answer, functions return nil, a reason and a code.
--
-- This file is compiled into the runtime (homekit_script.h, made by
-- Scripts/embed-lua.py) and runs once per Lua state, with the same
-- arguments and results as sensors.lua. Only the base library may be relied
-- on: scripts can run without the others.

local core = ...

local ipairs = ipairs

local homekit = {}
local find = core.accessories(core, "homekit")

-- homekit.authorize()
function homekit.authorize()
  return core.test(1, "authorize")
end

-- homekit.homes()
function homekit.homes()
  local homes, reason, code = core.app(2, "homes")
  if not homes then return nil, reason, code end
  local list = {}
  for i, home in ipairs(homes) do
    local scenes = {}
    for j, scene in ipairs(home.scenes) do scenes[j] = scene.name end
    list[i] = {id = home.id, name = home.name, primary = home.primary,
               rooms = home.rooms, scenes = scenes}
  end
  return list
end

function homekit.accessories(options)
  local homes, reason, code = core.app(2, "homes")
  if not homes then return nil, reason, code end
  return find.accessories(homes, options.home, options.room, options.type)
end

function homekit.find(name, room)
  local homes, reason, code = core.app(2, "homes")
  if not homes then return nil, reason, code end
  return find.accessory(homes, name, room)
end

function homekit.scenes(home)
  local homes, reason, code = core.app(2, "homes")
  if not homes then return nil, reason, code end
  return find.scenes(homes, home)
end

function homekit.run_scene(name, home)
  local homes, reason, code = core.app(2, "homes")
  if not homes then return nil, reason, code end
  return find.run_scene(homes, name, home)
end

return homekit, core.dispatch, core.idle
