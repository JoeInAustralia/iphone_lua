-- smart_home.lua
-- The 'smart_home' library: the accessories of a smart home system that the
-- app talks to itself, over the home network. Only pairing with a hub names
-- the system; the rest is the same for all of them, and accessories are those
-- of 'homekit' (accessories.lua).
--
-- The app keeps what it needs to reach a hub, and knows a hub that a script
-- has connected to by its id, 'hub'. When something cannot be done, functions
-- return nil, a reason and a code.
--
-- This file is compiled into the runtime (smart_home_script.h, made by
-- Scripts/embed-lua.py) and runs once per Lua state, with the same
-- arguments and results as sensors.lua. Only the base library may be relied
-- on: scripts can run without the others.

local core = ...

local ipairs, error, setmetatable = ipairs, error, setmetatable

local smart_home = {}
local find = core.accessories(core, "smart_home")

local home_methods = {}
local meta = {__index = home_methods, __name = "smart_home.home"}

-- The ids of the hubs, by home.
local hubs = setmetatable({}, {__mode = "k"})

-- The home as it is now, in a list of one; or nil, a reason and a code.
local function current(home, method)
  local hub = hubs[home]
  if hub == nil then
    error("bad self to '" .. method .. "' (a home expected; call it with a colon, as in home:" .. method .. "())", 3)
  end
  local homes, reason, code = core.app(3, "homes", {hub = hub})
  if not homes then return nil, reason, code end
  for _, given in ipairs(homes) do given.hub = hub end
  return homes
end

local function home_object(given)
  local object = setmetatable({id = given.id, name = given.name, type = given.type, rooms = given.rooms}, meta)
  hubs[object] = given.id
  return object
end

-- smart_home.pair: asks the user to allow it on the hub. Nil alone when they
-- cancel.
function smart_home.pair(type, host, timeout)
  core.check_range(2, timeout, 1, 600, "timeout")
  local given, reason, code = core.app(2, "pair", {type = type, host = host, timeout = timeout or 60})
  if not given then return nil, reason, code end
  return home_object(given)
end

function smart_home.connect(name, type)
  local given, reason, code = core.app(2, "connect", {name = name, type = type})
  if not given then return nil, reason, code end
  return home_object(given)
end

function home_methods:find(name, room)
  local homes, reason, code = current(self, "find")
  if not homes then return nil, reason, code end
  return find.accessory(homes, name, room)
end

function home_methods:accessories(room, type)
  local homes, reason, code = current(self, "accessories")
  if not homes then return nil, reason, code end
  return find.accessories(homes, nil, room, type)
end

function home_methods:scenes()
  local homes, reason, code = current(self, "scenes")
  if not homes then return nil, reason, code end
  return find.scenes(homes)
end

function home_methods:run_scene(name)
  local homes, reason, code = current(self, "run_scene")
  if not homes then return nil, reason, code end
  return find.run_scene(homes, name)
end

core.name_arguments(home_methods, "home")

return smart_home, core.dispatch, core.idle
