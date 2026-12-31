/*
** shortcuts.c
** The 'shortcuts' library: the input a shortcut passed to the script, and
** running other shortcuts through the host (luart_set_host).
**
** The input is set by the host (luart_set_shortcut_input). What a script
** gives back to its shortcut is what it returns, which the host converts
** (see LuaInterpreter.executeReturningText), so there is no output function.
*/

#include "luart_libs.h"


/* shortcuts.input() */
static int shortcuts_input (lua_State *L) {
  size_t len;
  const char *text = luart_shortcut_input(L, &len);
  if (text == NULL)
    lua_pushnil(L);
  else
    lua_pushlstring(L, text, len);
  return 1;
}


static int decode (lua_State *L) {
  return luart_json_decode(L);
}


/* shortcuts.input_json() */
static int shortcuts_input_json (lua_State *L) {
  size_t len;
  const char *text = luart_shortcut_input(L, &len);
  if (text == NULL) {
    lua_pushnil(L);
    return 1;
  }
  lua_pushcfunction(L, decode);
  lua_pushlstring(L, text, len);
  if (lua_pcall(L, 1, 1, 0) != LUA_OK) {
    luart_check_stop(L);
    lua_pushfstring(L, "the shortcut's input is not JSON: %s",
                    luaL_tolstring(L, -1, NULL));
    return luart_fail(L, LUART_INVALID_DATA);
  }
  return 1;
}


/* Leaves the text of the input at 'arg' on the stack (or nothing for nil). */
static int input_text (lua_State *L, int arg) {
  switch (lua_type(L, arg)) {
    case LUA_TNONE: case LUA_TNIL:
      return 0;
    case LUA_TSTRING: case LUA_TNUMBER:
      lua_pushstring(L, lua_tostring(L, arg));
      return 1;
    case LUA_TBOOLEAN:
      lua_pushstring(L, lua_toboolean(L, arg) ? "true" : "false");
      return 1;
    case LUA_TTABLE:
      lua_pushcfunction(L, luart_json_encode);
      lua_pushvalue(L, arg);
      lua_call(L, 1, 1);
      return 1;
    default:
      return luaL_typeerror(L, arg, "string, number, boolean or table");
  }
}


/* shortcuts.run(name [, input]) */
static int shortcuts_run (lua_State *L) {
  size_t name_len, input_len = 0;
  const char *name = luaL_checklstring(L, 1, &name_len);
  const char *input = NULL;
  int has_input;
  if (name_len == 0)
    return luaL_argerror(L, 1, "the shortcut's name is empty");
  has_input = input_text(L, 2);
  if (has_input) {
    input = lua_tolstring(L, -1, &input_len);
    if (!luart_valid_utf8(input, input_len))
      return luaL_argerror(L, 2, "input must be valid UTF-8");
  }
  lua_createtable(L, 0, 3);
  lua_pushliteral(L, "shortcuts");
  lua_setfield(L, -2, "service");
  lua_pushliteral(L, "run");
  lua_setfield(L, -2, "call");
  lua_pushvalue(L, 1);
  lua_setfield(L, -2, "name");
  lua_pushboolean(L, has_input);
  lua_setfield(L, -2, "has_input");
  if (!luart_host_request(L, input, input_len))
    return luart_host_failed(L);
  lua_pop(L, 1);  /* bytes */
  if (lua_type(L, -1) != LUA_TSTRING) {
    lua_pop(L, 1);
    lua_pushnil(L);
  }
  return 1;
}


int luart_open_shortcuts (lua_State *L) {
  static const luaL_Reg funcs[] = {
    {"input", shortcuts_input},
    {"input_json", shortcuts_input_json},
    {"run", shortcuts_run},
    {NULL, NULL}
  };
  luaL_newlib(L, funcs);
  return 1;
}
