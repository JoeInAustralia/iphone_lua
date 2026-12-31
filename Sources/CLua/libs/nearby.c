/*
** nearby.c
** The 'nearby' library: messages between scripts on phones near each other.
** The library is Lua (nearby.lua, compiled in as nearby_script.h); this
** file gives it the app (through luart_set_host) and JSON, and registers
** its event dispatcher with the runtime (see luart_dispatch).
*/

#include "luart_libs.h"
#include "nearby_script.h"


int luart_open_nearby (lua_State *L) {
  if (luaL_loadbufferx(L, nearby_script, sizeof(nearby_script) - 1,
                       "=nearby", "t") != LUA_OK)
    return lua_error(L);
  lua_pushliteral(L, "nearby");
  lua_pushcclosure(L, luart_script_exchange, 1);
  lua_pushcfunction(L, luart_json_encode);
  lua_pushcfunction(L, luart_json_decode);
  lua_pushcfunction(L, luart_script_name_arguments);
  lua_pushcfunction(L, luart_script_fail);
  lua_pushcfunction(L, luart_script_clock);
  lua_call(L, 6, 3);  /* library, dispatch, idle */
  luart_set_events(L, "nearby");
  return 1;
}
