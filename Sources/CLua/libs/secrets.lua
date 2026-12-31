-- secrets.lua
-- The 'secrets' library: passwords and keys, kept in the keychain.
--
-- This file is compiled into the runtime (secrets_script.h, made by
-- Scripts/embed-lua.py) and runs once per Lua state, with the same
-- arguments and results as sensors.lua.

local core = ...

local error = error

-- Calls are in parentheses where they return, so that they are not tail
-- calls: errors count the levels to the line of the script.
local secrets = {}

local function check_name(name)
  if name == "" then error("the name of a secret must not be empty", 3) end
end

function secrets.get(name)
  check_name(name)
  return (core.app(2, "get", {name = name}))
end

function secrets.set(name, value, confirm)
  check_name(name)
  core.app(2, "set", {name = name, value = value, confirm = confirm})
end

function secrets.ask(name, message, confirm)
  check_name(name)
  return (core.app(2, "ask", {name = name, message = message, confirm = confirm}))
end

function secrets.remove(name)
  check_name(name)
  return core.app(2, "remove", {name = name}) == true
end

function secrets.names()
  return (core.app(2, "names"))
end

return secrets, core.dispatch, core.idle
