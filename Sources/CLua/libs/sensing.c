/*
** sensing.c
** The libraries for what the phone notices and does: 'sensors', 'sound',
** 'camera', 'vision' and 'location'; 'trigger', which responds to what they
** notice; 'haptics', 'music' and 'speech'; 'timers';
** 'calendar'; 'homekit' and 'smart_home'; and 'secrets' and
** 'app'. Each is a Lua file on top of sensing.lua, compiled in as
** *_script.h. This file gives them the app
** (through luart_set_host), JSON and files, and registers their event
** dispatchers with the runtime (see luart_dispatch).
*/

#include <errno.h>
#include <stdio.h>
#include <string.h>

#include "luart_libs.h"
#include "accessories_script.h"
#include "app_script.h"
#include "bluetooth_script.h"
#include "calendar_script.h"
#include "camera_script.h"
#include "haptics_script.h"
#include "homekit_script.h"
#include "location_script.h"
#include "music_script.h"
#include "secrets_script.h"
#include "sensing_script.h"
#include "sensors_script.h"
#include "smart_home_script.h"
#include "sound_script.h"
#include "speech_script.h"
#include "timers_script.h"
#include "trigger_script.h"
#include "vision_script.h"


/* Returns nil, "<path>: <why>" and the code. */
static int failure (lua_State *L, const char *given, const char *why,
                    const char *code) {
  lua_pushfstring(L, "%s: %s", given, why);
  return luart_fail(L, code);
}


int luart_script_resolve (lua_State *L) {
  const char *given = luaL_checkstring(L, 1), *why = NULL;
  int writing = lua_toboolean(L, 2);
  if (luart_resolve_path(L, given, writing, &why) == NULL)
    return failure(L, given, why, LUART_PERMISSION_DENIED);
  return 1;
}


/* write(path, strings): true, or nil, a reason and a code */
static int s_write (lua_State *L) {
  const char *given = luaL_checkstring(L, 1), *path, *why = NULL;
  lua_Integer i;
  int ok = 1;
  FILE *f;
  luaL_checktype(L, 2, LUA_TTABLE);
  path = luart_resolve_path(L, given, 1, &why);
  if (path == NULL) return failure(L, given, why, LUART_PERMISSION_DENIED);
  f = fopen(path, "wb");
  if (f == NULL) return failure(L, given, strerror(errno), luart_file_code(errno, 1));
  /* Nothing here raises errors: the items are strings. */
  for (i = 1; ok && lua_rawgeti(L, 2, i) == LUA_TSTRING; i++) {
    size_t length;
    const char *s = lua_tolstring(L, -1, &length);
    ok = fwrite(s, 1, length, f) == length;
    lua_pop(L, 1);
  }
  if (fclose(f) != 0) ok = 0;
  if (!ok) return failure(L, given, strerror(errno), luart_file_code(errno, 1));
  lua_pushboolean(L, 1);
  return 1;
}


/* hex(bytes) */
static int s_hex (lua_State *L) {
  static const char digits[] = "0123456789abcdef";
  size_t length, i;
  const unsigned char *s = (const unsigned char *)luaL_checklstring(L, 1, &length);
  luaL_Buffer b;
  luaL_buffinit(L, &b);
  for (i = 0; i < length; i++) {
    luaL_addchar(&b, digits[s[i] >> 4]);
    luaL_addchar(&b, digits[s[i] & 15]);
  }
  luaL_pushresult(&b);
  return 1;
}


static int digit (char c) {
  return c <= '9' ? c - '0' : c - 'a' + 10;
}

/* unhex(digits): the opposite, for what the app sends */
static int s_unhex (lua_State *L) {
  size_t length, i;
  const char *s = luaL_checklstring(L, 1, &length);
  luaL_Buffer b;
  luaL_buffinit(L, &b);
  for (i = 0; i + 1 < length; i += 2)
    luaL_addchar(&b, (char)(digit(s[i]) << 4 | digit(s[i + 1])));
  luaL_pushresult(&b);
  return 1;
}


/* call(f, arg): f(arg), which cannot yield; a coroutine that never went on
   would leave the caller unfinished */
static int s_call (lua_State *L) {
  lua_settop(L, 2);
  lua_call(L, 1, 0);
  return 0;
}


/* running(): the thread that calls it
   running(thread): whether that has not ended with an error, for one that
   was running and has not yielded */
static int s_running (lua_State *L) {
  if (lua_isthread(L, 1))
    lua_pushboolean(L, lua_status(lua_tothread(L, 1)) == LUA_OK);
  else
    lua_pushthread(L);
  return 1;
}


static int open_library (lua_State *L, const char *name, const char *chunk,
                         const char *script, size_t length) {
  /* the library's own part */
  if (luaL_loadbufferx(L, script, length, chunk, "t") != LUA_OK)
    return lua_error(L);
  /* core = sensing(name, request, decode, graphics, name_arguments, fail,
     clock) */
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
  lua_pushcfunction(L, luart_script_name_arguments);
  lua_pushcfunction(L, luart_script_fail);
  lua_pushcfunction(L, luart_script_clock);
  lua_call(L, 7, 1);
  if (strcmp(name, "homekit") == 0 || strcmp(name, "smart_home") == 0) {
    if (luaL_loadbufferx(L, accessories_script, sizeof(accessories_script) - 1,
                         "=accessories", "t") != LUA_OK)
      return lua_error(L);
    lua_setfield(L, -2, "accessories");
  }
  lua_pushcfunction(L, luart_script_resolve);
  lua_pushcfunction(L, s_write);
  luaL_getsubtable(L, LUA_REGISTRYINDEX, LUA_LOADED_TABLE);
  lua_getfield(L, -1, "ui");  /* nil when not open */
  lua_insert(L, -2);  /* the table of open libraries */
  lua_pushcfunction(L, s_hex);
  lua_pushcfunction(L, s_unhex);
  lua_pushcfunction(L, s_call);
  lua_pushcfunction(L, s_running);
  if (strcmp(name, "camera") == 0) {
    lua_pushstring(L, name);
    lua_pushcclosure(L, luart_script_exchange, 1);
    luart_open_surfaces(L);
    lua_call(L, 11, 3);
  }
  else
    lua_call(L, 9, 3);  /* library, dispatch, idle */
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


int luart_open_vision (lua_State *L) {
  return open_library(L, "vision", "=vision", vision_script,
                      sizeof(vision_script) - 1);
}


int luart_open_trigger (lua_State *L) {
  return open_library(L, "trigger", "=trigger", trigger_script,
                      sizeof(trigger_script) - 1);
}


int luart_open_bluetooth (lua_State *L) {
  return open_library(L, "bluetooth", "=bluetooth", bluetooth_script,
                      sizeof(bluetooth_script) - 1);
}


int luart_open_homekit (lua_State *L) {
  return open_library(L, "homekit", "=homekit", homekit_script,
                      sizeof(homekit_script) - 1);
}


int luart_open_smart_home (lua_State *L) {
  return open_library(L, "smart_home", "=smart_home", smart_home_script,
                      sizeof(smart_home_script) - 1);
}


int luart_open_app (lua_State *L) {
  return open_library(L, "app", "=app", app_script,
                      sizeof(app_script) - 1);
}


int luart_open_secrets (lua_State *L) {
  return open_library(L, "secrets", "=secrets", secrets_script,
                      sizeof(secrets_script) - 1);
}


int luart_open_haptics (lua_State *L) {
  return open_library(L, "haptics", "=haptics", haptics_script,
                      sizeof(haptics_script) - 1);
}


int luart_open_music (lua_State *L) {
  return open_library(L, "music", "=music", music_script,
                      sizeof(music_script) - 1);
}


int luart_open_speech (lua_State *L) {
  return open_library(L, "speech", "=speech", speech_script,
                      sizeof(speech_script) - 1);
}


int luart_open_location (lua_State *L) {
  return open_library(L, "location", "=location", location_script,
                      sizeof(location_script) - 1);
}


int luart_open_calendar (lua_State *L) {
  return open_library(L, "calendar", "=calendar", calendar_script,
                      sizeof(calendar_script) - 1);
}


int luart_open_timers (lua_State *L) {
  return open_library(L, "timers", "=timers", timers_script,
                      sizeof(timers_script) - 1);
}
