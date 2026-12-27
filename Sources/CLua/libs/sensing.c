/*
** sensing.c
** The 'sensors', 'sound' and 'camera' libraries: the phone's motion,
** magnetic field, microphone and camera; and 'trigger', which responds to
** what they notice. The libraries are Lua (sensors.lua, sound.lua, camera.lua
** and trigger.lua, on top of sensing.lua, compiled in as *_script.h); this
** file gives them the app
** (through luart_set_host), JSON and files, and registers their event
** dispatchers with the runtime (see luart_dispatch).
*/

#include <errno.h>
#include <stdio.h>
#include <string.h>

#include "luart_libs.h"
#include "camera_script.h"
#include "sensing_script.h"
#include "sensors_script.h"
#include "sound_script.h"
#include "trigger_script.h"


/* Returns nil and "<path>: <why>". */
static int failure (lua_State *L, const char *given, const char *why) {
  lua_pushnil(L);
  lua_pushfstring(L, "%s: %s", given, why);
  return 2;
}


/* resolve(path, writing): the full path, or nil and a message */
static int s_resolve (lua_State *L) {
  const char *given = luaL_checkstring(L, 1), *why = NULL;
  if (luart_resolve_path(L, given, lua_toboolean(L, 2), &why) == NULL)
    return failure(L, given, why);
  return 1;
}


/* write(path, strings): true, or nil and a message */
static int s_write (lua_State *L) {
  const char *given = luaL_checkstring(L, 1), *path, *why = NULL;
  lua_Integer i;
  int ok = 1;
  FILE *f;
  luaL_checktype(L, 2, LUA_TTABLE);
  path = luart_resolve_path(L, given, 1, &why);
  if (path == NULL) return failure(L, given, why);
  f = fopen(path, "wb");
  if (f == NULL) return failure(L, given, strerror(errno));
  /* Nothing here raises errors: the items are strings. */
  for (i = 1; ok && lua_rawgeti(L, 2, i) == LUA_TSTRING; i++) {
    size_t length;
    const char *s = lua_tolstring(L, -1, &length);
    ok = fwrite(s, 1, length, f) == length;
    lua_pop(L, 1);
  }
  if (fclose(f) != 0) ok = 0;
  if (!ok) return failure(L, given, strerror(errno));
  lua_pushboolean(L, 1);
  return 1;
}


static int open_library (lua_State *L, const char *name, const char *chunk,
                         const char *script, size_t length) {
  /* the library's own part */
  if (luaL_loadbufferx(L, script, length, chunk, "t") != LUA_OK)
    return lua_error(L);
  /* core = sensing(name, request, decode, graphics) */
  if (luaL_loadbufferx(L, sensing_script, sizeof(sensing_script) - 1,
                       "=sensing", "t") != LUA_OK)
    return lua_error(L);
  lua_pushstring(L, name);
  lua_pushstring(L, name);
  lua_pushcclosure(L, luart_script_request, 1);
  lua_pushcfunction(L, luart_json_decode);
  luaL_getsubtable(L, LUA_REGISTRYINDEX, LUA_LOADED_TABLE);
  lua_getfield(L, -1, "graphics");  /* nil when not open */
  lua_remove(L, -2);
  lua_call(L, 4, 1);
  lua_pushcfunction(L, s_resolve);
  lua_pushcfunction(L, s_write);
  luaL_getsubtable(L, LUA_REGISTRYINDEX, LUA_LOADED_TABLE);
  lua_getfield(L, -1, "ui");  /* nil when not open */
  lua_insert(L, -2);  /* the table of open libraries comes last */
  lua_call(L, 5, 3);  /* library, dispatch, idle */
  luart_set_events(L, name);
  return 1;
}


int luart_open_sensors (lua_State *L) {
  return open_library(L, "sensors", "=sensors", sensors_script,
                      sizeof(sensors_script) - 1);
}


int luart_open_sound (lua_State *L) {
  return open_library(L, "sound", "=sound", sound_script,
                      sizeof(sound_script) - 1);
}


int luart_open_camera (lua_State *L) {
  return open_library(L, "camera", "=camera", camera_script,
                      sizeof(camera_script) - 1);
}


int luart_open_trigger (lua_State *L) {
  return open_library(L, "trigger", "=trigger", trigger_script,
                      sizeof(trigger_script) - 1);
}
