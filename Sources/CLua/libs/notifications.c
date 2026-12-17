/*
** notifications.c
** The 'notifications' library: local notifications, scheduled by the host
** (luart_set_host).
**
** Scheduling returns nil and a message when the user has turned
** notifications off; other failures raise errors.
*/

#include "luart_libs.h"

#include <string.h>


/* Starts a request table for 'name' on the stack. */
static int start (lua_State *L, const char *name) {
  lua_createtable(L, 0, 4);
  lua_pushliteral(L, "notifications");
  lua_setfield(L, -2, "service");
  lua_pushstring(L, name);
  lua_setfield(L, -2, "call");
  return lua_gettop(L);
}


/* Sends the request on top; raises errors; leaves the value. */
static void send (lua_State *L) {
  if (!luart_host_request(L, NULL, 0))
    lua_error(L);
  lua_pop(L, 1);
}


/* Copies field 'key' of the table at 'from', checked to have 'type'. */
static void copy (lua_State *L, int from, int to, const char *key, int type,
                  const char *expected) {
  int t = lua_getfield(L, from, key);
  if (t == LUA_TNIL) {
    lua_pop(L, 1);
    return;
  }
  if (t != type && !(type == LUA_TSTRING && t == LUA_TNUMBER))
    luaL_error(L, "option '%s' must be %s, not %s", key, expected,
               luaL_typename(L, -1));
  if (type == LUA_TSTRING) lua_tostring(L, -1);
  lua_setfield(L, to, key);
}


/* Schedules the notification described by the table at 'opts'. */
static int schedule (lua_State *L, int opts) {
  int req = start(L, "schedule");
  int has_at, has_after;
  copy(L, opts, req, "id", LUA_TSTRING, "a string");
  copy(L, opts, req, "title", LUA_TSTRING, "a string");
  copy(L, opts, req, "subtitle", LUA_TSTRING, "a string");
  copy(L, opts, req, "body", LUA_TSTRING, "a string");
  copy(L, opts, req, "at", LUA_TNUMBER, "a time (a number, as from os.time or date.now)");
  copy(L, opts, req, "after", LUA_TNUMBER, "a number of seconds");
  copy(L, opts, req, "sound", LUA_TBOOLEAN, "a boolean");
  lua_getfield(L, req, "title");
  lua_getfield(L, req, "body");
  if (lua_isnil(L, -1) && lua_isnil(L, -2))
    luaL_error(L, "a notification needs a title or a body");
  lua_pop(L, 2);
  has_at = lua_getfield(L, req, "at") != LUA_TNIL;
  has_after = lua_getfield(L, req, "after") != LUA_TNIL;
  if (has_at && has_after)
    luaL_error(L, "give 'at' or 'after', not both");
  if (has_after && lua_tonumber(L, -1) < 0)
    luaL_error(L, "option 'after' must not be negative");
  lua_pop(L, 2);
  lua_pushvalue(L, req);
  if (!luart_host_request(L, NULL, 0)) {
    luaL_pushfail(L);
    lua_insert(L, -2);
    return 2;
  }
  lua_pop(L, 1);
  return 1;  /* the id */
}


/* notifications.schedule(options) */
static int notifications_schedule (lua_State *L) {
  luaL_checktype(L, 1, LUA_TTABLE);
  return schedule(L, 1);
}


/* notifications.notify(title [, body]) */
static int notifications_notify (lua_State *L) {
  luaL_checkstring(L, 1);
  luaL_optstring(L, 2, NULL);
  lua_settop(L, 2);
  lua_createtable(L, 0, 2);
  lua_pushvalue(L, 1);
  lua_setfield(L, -2, "title");
  lua_pushvalue(L, 2);
  lua_setfield(L, -2, "body");
  return schedule(L, lua_gettop(L));
}


/* notifications.authorize() */
static int notifications_authorize (lua_State *L) {
  start(L, "authorize");
  send(L);
  lua_pushboolean(L, lua_toboolean(L, -1));
  return 1;
}


/* notifications.cancel(id) */
static int notifications_cancel (lua_State *L) {
  luaL_checkstring(L, 1);
  start(L, "cancel");
  lua_pushvalue(L, 1);
  lua_setfield(L, -2, "id");
  send(L);
  return 0;
}


/* notifications.cancel_all() */
static int notifications_cancel_all (lua_State *L) {
  start(L, "cancel_all");
  send(L);
  return 0;
}


/* notifications.pending() */
static int notifications_pending (lua_State *L) {
  start(L, "pending");
  send(L);
  if (lua_type(L, -1) != LUA_TTABLE) {
    lua_pop(L, 1);
    lua_newtable(L);
  }
  return 1;
}


int luart_open_notifications (lua_State *L) {
  static const luaL_Reg funcs[] = {
    {"schedule", notifications_schedule},
    {"notify", notifications_notify},
    {"authorize", notifications_authorize},
    {"cancel", notifications_cancel},
    {"cancel_all", notifications_cancel_all},
    {"pending", notifications_pending},
    {NULL, NULL}
  };
  luaL_newlib(L, funcs);
  return 1;
}
