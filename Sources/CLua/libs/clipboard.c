/*
** clipboard.c
** The 'clipboard' library: the system clipboard's text, through the host
** (luart_set_host).
*/

#include "luart_libs.h"


/* Calls the clipboard service. Pushes value and bytes and returns 0, or
   returns how many values the function has to return for the failure. */
static int call (lua_State *L, const char *name, const char *payload,
                  size_t length) {
  lua_createtable(L, 0, 2);
  lua_pushliteral(L, "clipboard");
  lua_setfield(L, -2, "service");
  lua_pushstring(L, name);
  lua_setfield(L, -2, "call");
  if (!luart_host_request(L, payload, length))
    return luart_host_failed(L);
  return 0;
}


/* clipboard.get() */
static int clipboard_get (lua_State *L) {
  int failed = call(L, "get", NULL, 0);
  if (failed) return failed;
  lua_pop(L, 1);
  if (lua_type(L, -1) != LUA_TSTRING) {
    lua_pop(L, 1);
    lua_pushnil(L);
  }
  return 1;
}


/* clipboard.set(text) */
static int clipboard_set (lua_State *L) {
  size_t len;
  int failed;
  const char *text = luaL_checklstring(L, 1, &len);
  if (!luart_valid_utf8(text, len))
    return luaL_argerror(L, 1, "text must be valid UTF-8");
  failed = call(L, "set", text, len);
  if (failed) return failed;
  lua_pushboolean(L, 1);
  return 1;
}


/* clipboard.clear() */
static int clipboard_clear (lua_State *L) {
  int failed;
  failed = call(L, "clear", NULL, 0);
  if (failed) return failed;
  lua_pushboolean(L, 1);
  return 1;
}


/* clipboard.has_text() */
static int clipboard_has_text (lua_State *L) {
  int failed = call(L, "has_text", NULL, 0);
  if (failed) return failed;
  lua_pop(L, 1);
  lua_pushboolean(L, lua_toboolean(L, -1));
  return 1;
}


int luart_open_clipboard (lua_State *L) {
  static const luaL_Reg funcs[] = {
    {"get", clipboard_get},
    {"set", clipboard_set},
    {"clear", clipboard_clear},
    {"has_text", clipboard_has_text},
    {NULL, NULL}
  };
  luaL_newlib(L, funcs);
  return 1;
}
