/*
** homekit.c
** The 'homekit' library: the accessories and scenes of the user's homes.
** The library itself is Lua (homekit.lua, compiled in as homekit_script.h);
** this file gives it the app, through luart_set_host.
*/

#include "luart_libs.h"
#include "homekit_script.h"


/*
** request(call, fields): calls the app's 'homekit' service. Returns true
** and the answer's value, or false and the error message.
*/
static int homekit_request (lua_State *L) {
  int request;
  luaL_checkstring(L, 1);
  lua_settop(L, 2);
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
  lua_pushliteral(L, "homekit");
  lua_setfield(L, request, "service");
  lua_pushvalue(L, 1);
  lua_setfield(L, request, "call");
  if (!luart_host_request(L, NULL, 0)) {
    lua_pushboolean(L, 0);
    lua_insert(L, -2);
    return 2;
  }
  lua_pop(L, 1);  /* bytes */
  lua_pushboolean(L, 1);
  lua_insert(L, -2);
  return 2;
}


int luart_open_homekit (lua_State *L) {
  if (luaL_loadbufferx(L, homekit_script, sizeof(homekit_script) - 1,
                       "=homekit", "t") != LUA_OK)
    return lua_error(L);
  lua_pushcfunction(L, homekit_request);
  lua_call(L, 1, 1);
  return 1;
}
