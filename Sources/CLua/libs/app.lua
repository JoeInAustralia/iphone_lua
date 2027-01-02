-- app.lua
-- The 'app' library: how the script was started, where it runs and what
-- it can use there.
--
-- This file is compiled into the runtime (app_script.h, made by
-- Scripts/embed-lua.py) and runs once per Lua state, with the same
-- arguments and results as sensors.lua.

local core = ...

-- What cannot be done is returned as nil, a reason and a code; see core.app
-- for the levels of errors.
local app = {}

-- app.event(): a new table each time, so what the script does to one does not
-- change what the next call returns.
function app.event()
  return core.app(1, "event")
end

-- app.is_on_screen()
function app.is_on_screen()
  return core.app(2, "on_screen") == true
end

-- app.capability(name): the app raises an error for a name it does not know.
function app.capability(name)
  return core.app(1, "capability", {name = name})
end

-- app.is_available(name)
function app.is_available(name)
  local capability = core.app(2, "capability", {name = name})
  return capability.available
end

-- app.elapsed(): on the same clock as the events' 'elapsed'.
function app.elapsed()
  local _, elapsed = core.clock()
  return elapsed
end

return app, core.dispatch, core.idle
