/*
** zip.c
** The 'zip' library: makes, reads and unpacks zip archives. The app does the
** work, through the host (luart_set_host, ZipArchive.swift); this file finds
** out which files the script may use. A file that an archive holds is
** written only where 'files' could write it, so none leads outside the
** permitted directories or changes a script that is there.
*/

#include "luart_libs.h"


/* Pushes a request, with the full path of 'given' as its field 'path'. */
static void new_request (lua_State *L, const char *call, const char *path) {
  lua_newtable(L);
  lua_pushliteral(L, "zip");
  lua_setfield(L, -2, "service");
  lua_pushstring(L, call);
  lua_setfield(L, -2, "call");
  lua_pushstring(L, path);
  lua_setfield(L, -2, "path");
}


static int refuse (lua_State *L, const char *given, const char *why) {
  lua_pushfstring(L, "%s: %s", given, why);
  return luart_fail(L, LUART_PERMISSION_DENIED);
}


#define RESOLVE(var, given, writing) \
  const char *var##_why = NULL; \
  const char *var = luart_resolve_path(L, given, writing, &var##_why); \
  if (var == NULL) return refuse(L, given, var##_why)


/* Asks the app; the value and the bytes are then on the stack. */
#define REQUEST() \
  if (!luart_host_request(L, NULL, 0)) return luart_host_failed(L)


/* zip.list(path) */
static int zip_list (lua_State *L) {
  const char *given = luaL_checkstring(L, 1);
  RESOLVE(path, given, 0);
  new_request(L, "list", path);
  REQUEST();
  lua_pop(L, 1);
  return 1;
}


/* zip.read(path, file) */
static int zip_read (lua_State *L) {
  const char *given = luaL_checkstring(L, 1);
  const char *file = luaL_checkstring(L, 2);
  RESOLVE(path, given, 0);
  new_request(L, "read", path);
  lua_pushstring(L, file);
  lua_setfield(L, -2, "file");
  REQUEST();
  if (lua_isnil(L, -1)) lua_pushliteral(L, "");  /* an empty file */
  return 1;
}


/* zip.create(path, files, overwrite) */
static int zip_create (lua_State *L) {
  const char *given = luaL_checkstring(L, 1);
  lua_Integer i, n;
  int items;
  lua_settop(L, 3);
  luaL_checktype(L, 2, LUA_TTABLE);
  n = (lua_Integer)lua_rawlen(L, 2);
  if (n == 0) return luaL_argerror(L, 2, "it names no files");
  lua_newtable(L);
  items = lua_gettop(L);
  for (i = 1; i <= n; i++) {
    const char *name;
    if (lua_rawgeti(L, 2, i) != LUA_TSTRING)
      return luaL_argerror(L, 2, "it must be a list of paths");
    name = lua_tostring(L, -1);
    {
      RESOLVE(source, name, 0);
      lua_createtable(L, 0, 2);
      lua_pushstring(L, name);
      lua_setfield(L, -2, "name");
      lua_pushstring(L, source);
      lua_setfield(L, -2, "path");
      lua_rawseti(L, items, i);
    }
    lua_settop(L, items);
  }
  {
    RESOLVE(path, given, 1);
    new_request(L, "create", path);
  }
  lua_pushvalue(L, items);
  lua_setfield(L, -2, "items");
  lua_pushboolean(L, lua_toboolean(L, 3));
  lua_setfield(L, -2, "overwrite");
  REQUEST();
  lua_pushvalue(L, 1);
  return 1;
}


/* zip.extract(path, to, overwrite) */
static int zip_extract (lua_State *L) {
  const char *given = luaL_checkstring(L, 1);
  const char *to = luaL_checkstring(L, 2);
  lua_Integer i, n;
  int request, list, targets;
  lua_settop(L, 3);
  RESOLVE(path, given, 0);
  {
    /* May files be written there? */
    const char *any = lua_pushfstring(L, "%s/.zip", to), *why = NULL;
    if (luart_resolve_path(L, any, 1, &why) == NULL) return refuse(L, to, why);
  }
  new_request(L, "list", path);
  REQUEST();
  lua_pop(L, 1);
  list = lua_gettop(L);
  n = (lua_Integer)lua_rawlen(L, list);
  new_request(L, "extract", path);
  request = lua_gettop(L);
  {
    RESOLVE(folder, to, 0);
    lua_setfield(L, request, "folder");
    (void)folder;
  }
  lua_pushboolean(L, lua_toboolean(L, 3));
  lua_setfield(L, request, "overwrite");
  lua_createtable(L, (int)n, 0);
  targets = lua_gettop(L);
  for (i = 1; i <= n; i++) {
    const char *target;
    lua_rawgeti(L, list, i);
    lua_getfield(L, -1, "name");
    target = lua_pushfstring(L, "%s/%s", to, lua_tostring(L, -1));
    {
      RESOLVE(full, target, 1);
      lua_rawseti(L, targets, i);
      (void)full;
    }
    lua_settop(L, targets);
  }
  lua_setfield(L, request, "targets");
  REQUEST();
  lua_pushvalue(L, 2);
  return 1;
}


int luart_open_zip (lua_State *L) {
  static const luaL_Reg funcs[] = {
    {"create", zip_create},
    {"list", zip_list},
    {"read", zip_read},
    {"extract", zip_extract},
    {NULL, NULL}
  };
  luaL_newlib(L, funcs);
  return 1;
}
