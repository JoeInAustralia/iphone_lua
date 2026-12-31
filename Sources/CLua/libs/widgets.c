/*
** widgets.c
** The 'widgets' library: what Home Screen widgets show. The library itself
** is Lua (widgets.lua, compiled in as widgets_script.h); this file gives it
** the app (through luart_set_host), JSON and the function that describes
** the widgets made with 'ui'.
*/

#include "luart_libs.h"
#include "widgets_script.h"


int luart_open_widgets (lua_State *L) {
  if (luaL_loadbufferx(L, widgets_script, sizeof(widgets_script) - 1,
                       "=widgets", "t") != LUA_OK)
    return lua_error(L);
  lua_pushliteral(L, "widgets");
  lua_pushcclosure(L, luart_script_request, 1);
  lua_pushcfunction(L, luart_json_encode);
  lua_getfield(L, LUA_REGISTRYINDEX, LUART_DESCRIBE_KEY);  /* nil without ui */
  lua_pushcfunction(L, luart_script_color);
  lua_pushcfunction(L, luart_script_fail);
  lua_call(L, 5, 1);
  return 1;
}
