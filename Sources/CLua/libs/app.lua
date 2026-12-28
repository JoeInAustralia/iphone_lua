-- app.lua
-- The 'app' library: how the script was started and where it runs.
--
-- This file is compiled into the runtime (app_script.h, made by
-- Scripts/embed-lua.py) and runs once per Lua state, with the same
-- arguments and results as sensors.lua.

local core = ...

-- Calls are in parentheses where they return, so that they are not tail
-- calls: errors count the levels to the line of the script.
local app = {}

-- app.context()
function app.context()
  return (core.app(2, "context"))
end

-- app.on_screen()
function app.on_screen()
  return core.app(2, "on_screen") == true
end

return app, core.dispatch, core.idle
