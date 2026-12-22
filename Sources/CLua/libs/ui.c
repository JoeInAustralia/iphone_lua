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


/*
** request(call, fields, payload): calls the app's 'ui' service. Returns
** true and the answer's value, or false and the error message.
*/
static int ui_request (lua_State *L) {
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
  lua_pushliteral(L, "ui");
  lua_setfield(L, request, "service");
  lua_pushstring(L, call);
  lua_setfield(L, request, "call");
  if (!luart_host_request(L, payload, length)) {
    lua_pushboolean(L, 0);
    lua_insert(L, -2);
    return 2;
  }
  lua_pop(L, 1);  /* bytes */
  lua_pushboolean(L, 1);
  lua_insert(L, -2);
  return 2;
}


static int ui_now (lua_State *L) {
  lua_pushinteger(L, (lua_Integer)time(NULL));
  return 1;
}


int luart_open_ui (lua_State *L) {
  if (luaL_loadbufferx(L, ui_script, sizeof(ui_script) - 1, "=ui", "t")
      != LUA_OK)
    return lua_error(L);
  lua_pushcfunction(L, ui_request);
  lua_pushcfunction(L, luart_json_encode);
  lua_pushcfunction(L, luart_json_decode);
  lua_pushcfunction(L, ui_now);
  lua_call(L, 4, 3);  /* ui, dispatch, idle */
  lua_setfield(L, LUA_REGISTRYINDEX, LUART_IDLE_KEY);
  lua_setfield(L, LUA_REGISTRYINDEX, LUART_DISPATCH_KEY);
  return 1;
}
