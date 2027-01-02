/*
** ui.c
** The 'ui' library: native interface controls. The library itself is Lua
** (ui.lua, compiled in as ui_script.h); this file gives it the app (through
** luart_set_host) and JSON, and registers its event dispatcher and idle
** function with the runtime (see luart_dispatch).
*/

#include <time.h>

#include "luart_libs.h"
#include "ui_script.h"


int luart_script_exchange (lua_State *L) {
  const char *call = luaL_checkstring(L, 1);
  size_t length = 0;
  const char *payload = luaL_optlstring(L, 3, NULL, &length);
  int request;
  lua_settop(L, 3);
  lua_createtable(L, 0, 6);
  request = lua_gettop(L);
  if (lua_istable(L, 2)) {
    lua_pushnil(L);
    while (lua_next(L, 2)) {
      lua_pushvalue(L, -2);
      lua_insert(L, -2);
      lua_settable(L, request);
    }
  }
  lua_pushvalue(L, lua_upvalueindex(1));
  lua_setfield(L, request, "service");
  lua_pushstring(L, call);
  lua_setfield(L, request, "call");
  if (!luart_host_request(L, payload, length)) {
    lua_pushboolean(L, 0);
    lua_insert(L, -3);
    return 3;  /* false, reason, code */
  }
  lua_pushboolean(L, 1);
  lua_insert(L, -3);
  return 3;  /* true, value, bytes */
}


int luart_script_request (lua_State *L) {
  luart_script_exchange(L);
  if (!lua_toboolean(L, -3)) return 3;
  lua_pop(L, 1);  /* bytes */
  return 2;
}


static int ui_now (lua_State *L) {
  lua_pushinteger(L, (lua_Integer)time(NULL));
  return 1;
}


/* base64(bytes) */
static int ui_base64 (lua_State *L) {
  static const char digits[] =
    "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
  size_t len, i;
  const unsigned char *s = (const unsigned char *)luaL_checklstring(L, 1, &len);
  luaL_Buffer b;
  luaL_buffinit(L, &b);
  for (i = 0; i < len; i += 3) {
    unsigned long v = (unsigned long)s[i] << 16;
    if (i + 1 < len) v |= (unsigned long)s[i + 1] << 8;
    if (i + 2 < len) v |= s[i + 2];
    luaL_addchar(&b, digits[(v >> 18) & 63]);
    luaL_addchar(&b, digits[(v >> 12) & 63]);
    luaL_addchar(&b, i + 1 < len ? digits[(v >> 6) & 63] : '=');
    luaL_addchar(&b, i + 2 < len ? digits[v & 63] : '=');
  }
  luaL_pushresult(&b);
  return 1;
}


/*
** drawing(): the 'graphics' library and the function that shows an image in
** a canvas widget; nothing when the library is not open.
*/
static int ui_drawing (lua_State *L) {
  luaL_getsubtable(L, LUA_REGISTRYINDEX, LUA_LOADED_TABLE);
  if (lua_getfield(L, -1, "graphics") == LUA_TNIL) return 0;
  if (lua_getfield(L, LUA_REGISTRYINDEX, LUART_SHOW_IMAGE_KEY) == LUA_TNIL)
    return 0;
  return 2;
}


/* in_module(path) */
static int ui_in_module (lua_State *L) {
  const char *path = luaL_checkstring(L, 1), *home = luart_module_home(L);
  lua_settop(L, 1);
  if (home != NULL && path[0] != '/') lua_pushfstring(L, "%s/%s", home, path);
  return 1;
}


int luart_open_ui (lua_State *L) {
  if (luaL_loadbufferx(L, ui_script, sizeof(ui_script) - 1, "=ui", "t")
      != LUA_OK)
    return lua_error(L);
  lua_pushliteral(L, "ui");
  lua_pushcclosure(L, luart_script_request, 1);
  lua_pushcfunction(L, luart_json_encode);
  lua_pushcfunction(L, luart_json_decode);
  lua_pushcfunction(L, ui_now);
  lua_pushcfunction(L, ui_base64);
  lua_pushcfunction(L, luart_script_resolve);
  lua_pushcfunction(L, ui_drawing);
  lua_pushcfunction(L, luart_script_color);
  lua_pushcfunction(L, luart_script_closest);
  lua_pushcfunction(L, luart_script_name_arguments);
  lua_pushcfunction(L, luart_script_clock);
  lua_pushcfunction(L, ui_in_module);
  lua_pushcfunction(L, luart_script_stand_in);
  lua_call(L, 13, 4);  /* ui, dispatch, idle, describe */
  lua_setfield(L, LUA_REGISTRYINDEX, LUART_DESCRIBE_KEY);
  luart_set_events(L, "ui");
  return 1;
}
