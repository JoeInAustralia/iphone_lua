/*
** network.c
** The libraries 'socket', 'websocket', 'mqtt', 'webserver' and 'bonjour'.
** Each is a Lua file on top of network.lua, compiled in as *_script.h. This
** file gives them the app (through luart_set_host), JSON and files, and
** registers their event dispatchers with the runtime (see luart_dispatch).
*/

#include "luart_libs.h"
#include "bonjour_script.h"
#include "mqtt_script.h"
#include "network_script.h"
#include "socket_script.h"
#include "webserver_script.h"
#include "websocket_script.h"


/*
** fingerprint(text): 64 lower case hex digits, or nil. Programs print them
** with colons, spaces and capitals too.
*/
static int n_fingerprint (lua_State *L) {
  size_t length, i;
  int n = 0;
  char digits[64];
  const char *s = luaL_checklstring(L, 1, &length);
  for (i = 0; i < length; i++) {
    char c = s[i];
    if (c == ':' || c == ' ') continue;
    if (c >= 'A' && c <= 'F') c = (char)(c + ('a' - 'A'));
    if (n == 64 || !((c >= '0' && c <= '9') || (c >= 'a' && c <= 'f')))
      return 0;
    digits[n++] = c;
  }
  if (n != 64) return 0;
  lua_pushlstring(L, digits, 64);
  return 1;
}


static int open_library (lua_State *L, const char *name, const char *chunk,
                         const char *script, size_t length) {
  /* the library's own part */
  if (luaL_loadbufferx(L, script, length, chunk, "t") != LUA_OK)
    return lua_error(L);
  /* core = network(name, exchange, encode, fingerprint, name_arguments,
     fail, clock) */
  if (luaL_loadbufferx(L, network_script, sizeof(network_script) - 1,
                       "=network", "t") != LUA_OK)
    return lua_error(L);
  lua_pushstring(L, name);
  lua_pushstring(L, name);
  lua_pushcclosure(L, luart_script_exchange, 1);
  lua_pushcfunction(L, luart_json_encode);
  lua_pushcfunction(L, n_fingerprint);
  lua_pushcfunction(L, luart_script_name_arguments);
  lua_pushcfunction(L, luart_script_fail);
  lua_pushcfunction(L, luart_script_clock);
  lua_call(L, 7, 1);
  lua_pushcfunction(L, luart_json_decode);
  lua_pushcfunction(L, luart_script_resolve);
  lua_call(L, 3, 3);  /* library, dispatch, idle */
  luart_set_events(L, name);
  return 1;
}


int luart_open_socket (lua_State *L) {
  return open_library(L, "socket", "=socket", socket_script,
                      sizeof(socket_script) - 1);
}


int luart_open_websocket (lua_State *L) {
  return open_library(L, "websocket", "=websocket", websocket_script,
                      sizeof(websocket_script) - 1);
}


int luart_open_mqtt (lua_State *L) {
  return open_library(L, "mqtt", "=mqtt", mqtt_script,
                      sizeof(mqtt_script) - 1);
}


int luart_open_webserver (lua_State *L) {
  return open_library(L, "webserver", "=webserver", webserver_script,
                      sizeof(webserver_script) - 1);
}


int luart_open_bonjour (lua_State *L) {
  return open_library(L, "bonjour", "=bonjour", bonjour_script,
                      sizeof(bonjour_script) - 1);
}
