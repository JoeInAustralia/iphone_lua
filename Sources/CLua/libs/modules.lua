-- modules.lua
-- What 'require' does here: modules that say who they are get a space of
-- their own.
--
-- A file whose first comment has a line such as "-- module: joe.tides" is
-- loaded with its own globals, once for each run. The functions in it have
-- their own stored values, timers and notifications, and relative paths and
-- 'require' start in the module's folder (luart_module_name, luart_home). Any
-- other file belongs to whatever loads it: the script or such a module.
--
-- This file is compiled into the runtime (modules_script.h, made by
-- Scripts/embed-lua.py) and runs once per Lua state, after everything else is
-- set up, with these functions from modules.c:
--   header(source, filename)  the name and version that a file gives, and
--                             what is wrong with them
--   own(f, module)            notes whose function f is, with all in it;
--                             false for the script
--   provide(name)             the source of a module from the app and a file
--                             name for it, or nil and a message
--   declared(name, path)      a file in the path that says it is this module
--   folder(filename)          the folder of a file with a full path, or nil
--   older(version, other)     whether a version is before another
--   wanted(options)           the version in {version = "1.2"}, and what is wrong
--                             with that
--   calling(f)                a function that returns what f does after true, or
--                             raises the error that f returns after false
--   tell(text)                shows a message in the console
-- It returns a function that says what is wrong with the version of a module
-- that the script has loaded.

local core = ...
local package = package
local load, loadfile, assert, error, select, type, pairs, setmetatable, tostring =
      load, loadfile, assert, error, select, type, pairs, setmetatable, tostring
local searchpath, preloaded = package.searchpath, package.searchers[1]

-- What every module starts with: the globals as they are before the script
-- can change them. The libraries themselves are the same tables for all.
local standard, libraries = {}, {}
for name, value in pairs(_G) do standard[name] = value end
for name, value in pairs(package.loaded) do libraries[name] = value end

-- The modules with names of their own, by these.
local declared = {}
-- Who loads modules: the script, or one of the above.
local script = {env = _G, modules = {}}

local new_module

-- Runs a module that has a name, unless that was done before.
local function start(module, ...)
  if module.value ~= nil then return module.value end
  if module.is_starting then
    error("module '" .. module.name .. "' needs itself to start: " ..
          "one of the modules that it loads loads it", 0)
  end
  module.is_starting = true
  -- After an error, the next 'require' tries again.
  local ending <close> = setmetatable({}, {__close = function()
    module.is_starting = false
    if module.value == nil then declared[module.name] = nil end
  end})
  local value = module.run(...)
  if value == nil then value = module.loaded[(...)] end
  if value == nil then value = true end
  module.value = value
  return value
end

-- Returns the function that loads the module 'name' for 'space', from a file
-- or from source text.
local function prepare(space, name, filename, source)
  local id, version, problem = core.header(source, filename)
  if problem then core.tell(filename .. ": " .. problem) end
  local owner = space
  if id and id ~= space.name then
    owner = declared[id] or new_module(id, version, filename)
    space.modules[name] = owner
  end
  -- A file that says it is the module that loads it is a part of that, unless
  -- it is the one that the module began with.
  if not owner.run or (owner == space and owner.filename ~= filename) then
    local f, message
    if source then f, message = load(source, "@" .. filename, "t", owner.env)
    else f, message = loadfile(filename, "t", owner.env) end
    if not f then
      error("error loading module '" .. name .. "'" ..
            (source and "" or " from file '" .. filename .. "'") .. ":\n\t" .. message, 0)
    end
    core.own(f, owner ~= script and owner)
    if owner == space then return f end
    owner.run = f
    declared[id] = owner
  end
  return function(...) return start(owner, ...) end
end

-- The places where modules are looked for, one after the other. Each returns
-- the function that loads it and where it was found, or a message.
local places = {
  function(space, name)
    local source, filename = core.provide(name)
    if not source then return filename end
    return prepare(space, name, filename, source), filename
  end,
  function(space, name, path)
    local filename, message = searchpath(name, path)
    if not filename then return message end
    return prepare(space, name, filename), filename
  end,
  function(space, name, path)
    local filename, message = core.declared(name, path)
    if not filename then return message end
    return prepare(space, name, filename), filename
  end,
}

package.searchers = {preloaded}
for i = 1, #places do
  package.searchers[i + 1] = function(name) return places[i](script, name, package.path) end
end

-- What is wrong with the version of a loaded module, or nil.
local function version_problem(space, name, wanted)
  local module = space.modules[name]
  local version = module and module.version
  if not version then
    return "module '" .. name .. "' does not say which version it is, but " .. wanted .. " or later is needed"
  elseif core.older(version, wanted) then
    return "module '" .. name .. "' is version " .. version .. ", but " .. wanted .. " or later is needed"
  end
end

function new_module(id, version, filename)
  local home = core.folder(filename)
  local module = {name = id, version = version, filename = filename, home = home, modules = {},
                  loaded = setmetatable({}, {__index = libraries})}
  local env = {}
  module.env = env
  for name, value in pairs(standard) do env[name] = value end
  local own = {loaded = module.loaded, preload = {}, config = package.config, searchpath = searchpath,
               loadlib = package.loadlib, cpath = "",
               path = (home and home .. "/?.lua;" .. home .. "/?/init.lua;" or "") .. tostring(package.path)}
  env._G, env.package = env, own
  module.loaded._G, module.loaded.package = env, own

  function env.load(chunk, chunkname, mode, ...)
    if select("#", ...) > 0 then return load(chunk, chunkname, mode, (...)) end
    return load(chunk, chunkname, mode, env)
  end

  function env.loadfile(name, mode, ...)
    local f, message
    if select("#", ...) > 0 then f, message = loadfile(name, mode, (...))
    else f, message = loadfile(name, mode, env) end
    if f then core.own(f, module) end
    return f, message
  end

  function env.dofile(name)
    local f = assert(env.loadfile(name))
    return f()
  end

  env.require = core.calling(function(name, options)
    if type(name) ~= "string" then
      return false, "bad argument #1 to 'require' (string expected, got " .. type(name) .. ")"
    end
    local wanted, mistake = core.wanted(options)
    if mistake then return false, mistake end
    local value, filename = module.loaded[name], nil
    if value == nil then
      local loader, message = own.preload[name], ""
      if loader then
        filename = ":preload:"
      else
        for i = 1, #places do
          loader, filename = places[i](module, name, own.path)
          if type(loader) == "function" then break end
          message, loader = message .. "\n\t" .. tostring(loader), nil
        end
        if not loader then return false, "module '" .. name .. "' not found:" .. message end
      end
      value = loader(name, filename)
      if value == nil then value = module.loaded[name] end
      if value == nil then value = true end
      module.loaded[name] = value
    end
    local problem = wanted and version_problem(module, name, wanted)
    if problem then return false, problem end
    return true, value, filename
  end)

  return module
end

return function(name, wanted) return version_problem(script, name, wanted) end
