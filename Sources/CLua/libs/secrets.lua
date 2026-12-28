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

local function check_name(name, fn)
  core.check(3, name, "string", 1, fn)
  if name == "" then error("the name of a secret must not be empty", 3) end
end

-- secrets.get(name)
function secrets.get(name)
  check_name(name, "get")
  return (core.app(2, "get", {name = name}))
end

-- secrets.set(name, value)
function secrets.set(name, value)
  check_name(name, "set")
  core.check(2, value, "string", 2, "set")
  core.app(2, "set", {name = name, value = value})
end

-- secrets.ask(name [, message])
function secrets.ask(name, message)
  check_name(name, "ask")
  core.check(2, message, "string", 2, "ask", true)
  return (core.app(2, "ask", {name = name, message = message}))
end

-- secrets.remove(name)
function secrets.remove(name)
  check_name(name, "remove")
  return core.app(2, "remove", {name = name}) == true
end

-- secrets.names()
function secrets.names()
  return (core.app(2, "names"))
end

return secrets, core.dispatch, core.idle
