/*
** notifications.c
** The 'notifications' library: local notifications, scheduled by the host
** (luart_set_host).
**
** Scheduling returns nil, a reason and a code when the user has turned
** notifications off, for example.
*/

#include "luart_libs.h"

#include <errno.h>
#include <stdio.h>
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


/* Sends the request on top and leaves the value; or returns how many values
   the function has to return for the failure. */
static int send (lua_State *L) {
  if (!luart_host_request(L, NULL, 0))
    return luart_host_failed(L);
  lua_pop(L, 1);
  return 0;
}


/* Copies field 'key' of the table at 'from', which has 'type'. */
static void copy (lua_State *L, int from, int to, const char *key, int type) {
  int t = lua_getfield(L, from, key);
  if (t == LUA_TNIL) {
    lua_pop(L, 1);
    return;
  }
  if (type == LUA_TSTRING) lua_tostring(L, -1);
  lua_setfield(L, to, key);
}


/*
** Sets whose ids the request is about: those of the script or module, or with
** "shared" those that all have together.
*/
static void set_scope (lua_State *L, int req, const char *scope) {
  if (scope == NULL || strcmp(scope, "script") == 0) return;
  if (strcmp(scope, "shared") != 0)
    luaL_error(L, "'scope' must be \"script\" or \"shared\"");
  lua_pushstring(L, scope);
  lua_setfield(L, req, "scope");
}


/*
** Adds the button on top of the stack (a title, or a table) to the array at
** 'list', which has 'count' already. Pops it.
*/
static void add_button (lua_State *L, int list, int count) {
  static const struct { const char *name; int type; } fields[] = {
    {"title", LUA_TSTRING}, {"id", LUA_TSTRING}, {"open", LUA_TBOOLEAN},
    {"destructive", LUA_TBOOLEAN}, {"reply", LUA_TBOOLEAN},
    {"placeholder", LUA_TSTRING}, {NULL, 0}
  };
  int given = lua_gettop(L), button, i, reply;
  const char *id;
  lua_createtable(L, 0, 5);
  button = lua_gettop(L);
  if (lua_type(L, given) == LUA_TSTRING) {
    lua_pushvalue(L, given);
    lua_setfield(L, button, "title");
  }
  else if (lua_istable(L, given)) {
    lua_pushnil(L);
    while (lua_next(L, given)) {
      const char *key = lua_type(L, -2) == LUA_TSTRING ? lua_tostring(L, -2)
                                                       : NULL;
      for (i = 0; fields[i].name != NULL; i++)
        if (key != NULL && strcmp(key, fields[i].name) == 0) break;
      if (fields[i].name == NULL)
        luaL_error(L, "a button has no '%s'",
                   luaL_tolstring(L, -2, NULL));
      if (lua_type(L, -1) != fields[i].type)
        luaL_error(L, "'%s' of a button must be a %s, not %s", key,
                   lua_typename(L, fields[i].type), luaL_typename(L, -1));
      lua_setfield(L, button, key);  /* pops the value, keeps the key */
    }
  }
  else
    luaL_error(L, "a button must be a title or a table, not %s",
               luaL_typename(L, given));
  if (lua_getfield(L, button, "title") != LUA_TSTRING ||
      lua_rawlen(L, -1) == 0)
    luaL_error(L, "a button needs a title");
  /* The id is the title unless given. */
  if (lua_getfield(L, button, "id") == LUA_TNIL) {
    lua_pushvalue(L, -2);
    lua_setfield(L, button, "id");
  }
  lua_settop(L, button);
  /* 'reply' becomes what the empty field says. */
  lua_getfield(L, button, "reply");
  reply = lua_toboolean(L, -1);
  lua_pop(L, 1);
  if (lua_getfield(L, button, "placeholder") == LUA_TNIL) {
    lua_pop(L, 1);
    lua_pushliteral(L, "");
  }
  else if (!reply)
    luaL_error(L, "'placeholder' of a button needs 'reply = true'");
  if (!reply) {
    lua_pop(L, 1);
    lua_pushnil(L);
  }
  lua_setfield(L, button, "reply");
  lua_pushnil(L);
  lua_setfield(L, button, "placeholder");
  lua_getfield(L, button, "id");
  id = lua_tostring(L, -1);
  for (i = 1; i <= count; i++) {
    lua_rawgeti(L, list, i);
    lua_getfield(L, -1, "id");
    if (strcmp(lua_tostring(L, -1), id) == 0)
      luaL_error(L, "two buttons have the id '%s'", id);
    lua_pop(L, 2);
  }
  lua_settop(L, button);
  lua_rawseti(L, list, count + 1);
  lua_settop(L, given - 1);
}


/* The option 'buttons', a list. */
static void copy_buttons (lua_State *L, int opts, int req) {
  int list, given, n, i;
  if (lua_getfield(L, opts, "buttons") == LUA_TNIL) {
    lua_pop(L, 1);
    return;
  }
  given = lua_gettop(L);
  if (!lua_istable(L, given))
    luaL_error(L, "'buttons' must be a list of buttons, not %s",
               luaL_typename(L, given));
  n = (int)luaL_len(L, given);
  if (n > 4) luaL_error(L, "a notification has at most 4 buttons, not %d", n);
  /* One button without the list around it is an easy mistake. */
  if (n == 0 && lua_getfield(L, given, "title") != LUA_TNIL)
    luaL_error(L, "'buttons' must be a list: put the button in braces");
  lua_settop(L, given);
  if (n > 0) {
    lua_createtable(L, n, 0);
    list = lua_gettop(L);
    for (i = 0; i < n; i++) {
      lua_geti(L, given, i + 1);
      add_button(L, list, i);
    }
    lua_setfield(L, req, "buttons");
  }
  lua_settop(L, given - 1);
}


/*
** The option 'image', a file. When it cannot be read, returns how many values
** the function has to return for the failure.
*/
static int copy_image (lua_State *L, int opts, int req) {
  int top = lua_gettop(L);
  if (lua_getfield(L, opts, "image") != LUA_TNIL) {
    const char *given, *path, *why = NULL;
    const char *code = LUART_PERMISSION_DENIED;
    FILE *f;
    if (lua_type(L, -1) != LUA_TSTRING)
      luaL_error(L, "'image' must be the path of a file, not %s",
                 luaL_typename(L, -1));
    given = lua_tostring(L, -1);
    path = luart_resolve_path(L, given, 0, &why);
    if (path != NULL) {
      lua_pushstring(L, path);
      lua_setfield(L, req, "image");
      f = fopen(path, "rb");
      if (f != NULL) fclose(f);
      else { code = luart_file_code(errno, 0); why = strerror(errno); }
    }
    if (why != NULL) {
      lua_pushfstring(L, "%s: %s", given, why);
      return luart_fail(L, code);
    }
  }
  lua_settop(L, top);
  return 0;
}


/* Schedules the notification described by the table at 'opts'. */
static int schedule (lua_State *L, int opts) {
  int req = start(L, "schedule");
  int has_at, has_delay, failed;
  copy(L, opts, req, "id", LUA_TSTRING);
  copy(L, opts, req, "title", LUA_TSTRING);
  copy(L, opts, req, "subtitle", LUA_TSTRING);
  copy(L, opts, req, "body", LUA_TSTRING);
  copy(L, opts, req, "at", LUA_TNUMBER);
  copy(L, opts, req, "delay", LUA_TNUMBER);
  copy(L, opts, req, "sound", LUA_TBOOLEAN);
  copy(L, opts, req, "run", LUA_TBOOLEAN);
  copy_buttons(L, opts, req);
  lua_getfield(L, req, "title");
  lua_getfield(L, req, "body");
  if (lua_isnil(L, -1) && lua_isnil(L, -2))
    luaL_error(L, "a notification needs a title or a body");
  lua_pop(L, 2);
  has_at = lua_getfield(L, req, "at") != LUA_TNIL;
  has_delay = lua_getfield(L, req, "delay") != LUA_TNIL;
  if (has_at && has_delay)
    luaL_error(L, "give 'at' or 'delay', not both");
  if (has_delay && lua_tonumber(L, -1) < 0)
    luaL_error(L, "'delay' must not be negative");
  lua_pop(L, 2);
  lua_getfield(L, opts, "scope");
  set_scope(L, req, lua_tostring(L, -1));
  lua_pop(L, 1);
  failed = copy_image(L, opts, req);
  if (failed) return failed;
  lua_pushvalue(L, req);
  if (!luart_host_request(L, NULL, 0))
    return luart_host_failed(L);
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
  int failed;
  start(L, "authorize");
  failed = send(L);
  if (failed) return failed;
  lua_pushboolean(L, lua_toboolean(L, -1));
  return 1;
}


/* notifications.cancel(id, scope) */
static int notifications_cancel (lua_State *L) {
  const char *scope = luaL_optstring(L, 2, NULL);
  int failed, req;
  luaL_checkstring(L, 1);
  req = start(L, "cancel");
  lua_pushvalue(L, 1);
  lua_setfield(L, req, "id");
  set_scope(L, req, scope);
  failed = send(L);
  if (failed) return failed;
  lua_pushboolean(L, 1);
  return 1;
}


/* notifications.cancel_all(scope) */
static int notifications_cancel_all (lua_State *L) {
  const char *scope = luaL_optstring(L, 1, NULL);
  int failed;
  set_scope(L, start(L, "cancel_all"), scope);
  failed = send(L);
  if (failed) return failed;
  lua_pushboolean(L, 1);
  return 1;
}


/* notifications.pending(scope) */
static int notifications_pending (lua_State *L) {
  const char *scope = luaL_optstring(L, 1, NULL);
  int failed;
  set_scope(L, start(L, "pending"), scope);
  failed = send(L);
  if (failed) return failed;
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
