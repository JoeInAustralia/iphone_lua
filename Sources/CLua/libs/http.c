/*
** http.c
** The 'http' library: web requests, made by the host (luart_set_host).
**
** A request returns a response table, whatever its status; network
** failures (no connection, a bad address, a timeout) return nil and a
** message, as io.open does.
*/

#include "luart_libs.h"

#include <stdlib.h>
#include <string.h>


#define RESPONSE_META "http.response"
#define DEFAULT_TIMEOUT 60


/*
** {======================================================
** URL encoding
** =======================================================
*/

static void add_escaped (luaL_Buffer *b, const char *s, size_t len) {
  static const char hex[] = "0123456789ABCDEF";
  size_t i;
  for (i = 0; i < len; i++) {
    unsigned char c = (unsigned char)s[i];
    if ((c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') ||
        (c >= '0' && c <= '9') || c == '-' || c == '.' || c == '_' || c == '~')
      luaL_addchar(b, (char)c);
    else {
      luaL_addchar(b, '%');
      luaL_addchar(b, hex[c >> 4]);
      luaL_addchar(b, hex[c & 15]);
    }
  }
}


/* Pushes 's', escaped. */
static void push_escaped (lua_State *L, const char *s, size_t len) {
  luaL_Buffer b;
  luaL_buffinit(L, &b);
  add_escaped(&b, s, len);
  luaL_pushresult(&b);
}


static int key_less (const void *a, const void *b) {
  return strcmp(*(const char *const *)a, *(const char *const *)b);
}


/* Appends "key=value", escaped, to the list at 'parts'. */
static void add_part (lua_State *L, int parts, const char *key, int value) {
  size_t len;
  const char *s;
  switch (lua_type(L, value)) {
    case LUA_TSTRING: case LUA_TNUMBER: case LUA_TBOOLEAN: break;
    default:
      luaL_error(L, "cannot encode a %s for '%s'", luaL_typename(L, value), key);
  }
  push_escaped(L, key, strlen(key));
  lua_pushliteral(L, "=");
  s = luaL_tolstring(L, value, &len);
  push_escaped(L, s, len);
  lua_remove(L, -2);
  lua_concat(L, 3);
  lua_rawseti(L, parts, (lua_Integer)lua_rawlen(L, parts) + 1);
}


/*
** Pushes the query string for the table at 'idx': keys sorted, arrays as
** repeated keys ("tag=a&tag=b").
*/
static void push_query (lua_State *L, int idx) {
  luaL_Buffer b;
  int n = 0, i, parts;
  lua_Integer j, count;
  const char **keys;
  idx = lua_absindex(L, idx);
  lua_pushnil(L);
  while (lua_next(L, idx)) {
    if (lua_type(L, -2) != LUA_TSTRING)
      luaL_error(L, "query and form keys must be strings");
    n++;
    lua_pop(L, 1);
  }
  keys = (const char **)lua_newuserdatauv(L, sizeof(char *) * (size_t)(n + 1), 0);
  i = 0;
  lua_pushnil(L);
  while (lua_next(L, idx)) {
    keys[i++] = lua_tostring(L, -2);  /* anchored by the table */
    lua_pop(L, 1);
  }
  qsort(keys, (size_t)n, sizeof(char *), key_less);
  lua_newtable(L);
  parts = lua_gettop(L);
  for (i = 0; i < n; i++) {
    int value;
    lua_getfield(L, idx, keys[i]);
    value = lua_gettop(L);
    if (lua_type(L, value) == LUA_TTABLE) {
      count = luaL_len(L, value);
      for (j = 1; j <= count; j++) {
        lua_geti(L, value, j);
        add_part(L, parts, keys[i], lua_gettop(L));
        lua_pop(L, 1);
      }
    }
    else add_part(L, parts, keys[i], value);
    lua_pop(L, 1);
  }
  count = (lua_Integer)lua_rawlen(L, parts);
  luaL_buffinit(L, &b);
  for (j = 1; j <= count; j++) {
    if (j > 1) luaL_addchar(&b, '&');
    lua_rawgeti(L, parts, j);
    luaL_addvalue(&b);
  }
  luaL_pushresult(&b);
  lua_replace(L, parts - 1);  /* replaces keys */
  lua_settop(L, parts - 1);
}


/* http.urlencode(value) */
static int http_urlencode (lua_State *L) {
  if (lua_type(L, 1) == LUA_TTABLE) {
    lua_settop(L, 1);
    push_query(L, 1);
  }
  else {
    size_t len;
    const char *s = luaL_checklstring(L, 1, &len);
    luaL_Buffer b;
    luaL_buffinit(L, &b);
    add_escaped(&b, s, len);
    luaL_pushresult(&b);
  }
  return 1;
}

/* }====================================================== */


/*
** {======================================================
** Requests
** =======================================================
*/

/* Is there a header named 'name' (any case) in the table at 'idx'? */
static int has_header (lua_State *L, int idx, const char *name) {
  int found = 0;
  lua_pushnil(L);
  while (!found && lua_next(L, idx)) {
    if (lua_type(L, -2) == LUA_TSTRING) {
      const char *k = lua_tostring(L, -2);
      const char *p = name;
      while (*k && *p && ((*k | 0x20) == (*p | 0x20) || *k == *p)) { k++; p++; }
      found = (*k == '\0' && *p == '\0');
    }
    lua_pop(L, 1);
  }
  if (found) lua_pop(L, 1);
  return found;
}


/* Looks up 'key' in the options table at 'idx' and checks its type. */
static int option (lua_State *L, int idx, const char *key, int type,
                   const char *expected) {
  int t = lua_getfield(L, idx, key);
  if (t != LUA_TNIL && t != type)
    luaL_error(L, "option '%s' must be %s, not %s", key, expected,
               luaL_typename(L, -1));
  return t != LUA_TNIL;
}


/* Response:json() */
static int response_json (lua_State *L) {
  luaL_checktype(L, 1, LUA_TTABLE);
  lua_getfield(L, 1, "body");
  if (!lua_isstring(L, -1)) {
    luaL_pushfail(L);
    lua_pushliteral(L, "the response has no body");
    return 2;
  }
  lua_pushcfunction(L, luart_json_decode);
  lua_insert(L, -2);
  if (lua_pcall(L, 1, 1, 0) == LUA_OK) return 1;
  luaL_pushfail(L);
  lua_insert(L, -2);
  return 2;
}


/*
** Pushes the certificate fingerprint at the top of the stack as 64 lower
** case hex digits. Colons and spaces, as other programs print them, are
** left out. Anything else is an error, so that a damaged fingerprint is
** never taken for a missing one.
*/
static void push_fingerprint (lua_State *L) {
  size_t len, i;
  int n = 0;
  char digits[64];
  const char *s = lua_tolstring(L, -1, &len);
  for (i = 0; i < len; i++) {
    char c = s[i];
    if (c == ':' || c == ' ') continue;
    if (c >= 'A' && c <= 'F') c = (char)(c + ('a' - 'A'));
    if (n == 64 || !((c >= '0' && c <= '9') || (c >= 'a' && c <= 'f'))) {
      n = -1;
      break;
    }
    digits[n++] = c;
  }
  if (n != 64)
    luaL_error(L, "option 'trust' must be a certificate's SHA-256 fingerprint "
                  "(64 hex digits), as http.fingerprint returns");
  lua_pushlstring(L, digits, 64);
}


/* Makes the request described by the options table at 'opts'. */
static int request (lua_State *L, int opts) {
  const char *body = NULL, *url;
  size_t body_len = 0;
  int base = lua_gettop(L);
  int s_body = base + 1, s_headers = base + 2, s_req = base + 3;
  lua_pushnil(L);
  lua_newtable(L);
  lua_newtable(L);
  lua_pushliteral(L, "http");
  lua_setfield(L, s_req, "service");
  lua_pushliteral(L, "request");
  lua_setfield(L, s_req, "call");

  /* url, with the query appended */
  if (!option(L, opts, "url", LUA_TSTRING, "a string"))
    return luaL_error(L, "option 'url' is required");
  url = lua_tostring(L, -1);
  if (strncmp(url, "http://", 7) != 0 && strncmp(url, "https://", 8) != 0) {
    luaL_pushfail(L);
    lua_pushfstring(L, "%s: only http and https addresses are supported", url);
    return 2;
  }
  if (option(L, opts, "query", LUA_TTABLE, "a table")) {
    push_query(L, -1);
    if (lua_rawlen(L, -1) > 0) {
      lua_pushvalue(L, -3);  /* url */
      lua_pushstring(L, strchr(url, '?') != NULL ? "&" : "?");
      lua_pushvalue(L, -3);  /* query string */
      lua_concat(L, 3);
      lua_replace(L, -4);    /* replaces url */
    }
    lua_pop(L, 1);
  }
  lua_pop(L, 1);  /* query option */
  lua_setfield(L, s_req, "url");

  /* headers, copied so that defaults can be added */
  if (option(L, opts, "headers", LUA_TTABLE, "a table")) {
    lua_pushnil(L);
    while (lua_next(L, -2)) {
      if (lua_type(L, -2) != LUA_TSTRING || !lua_isstring(L, -1))
        return luaL_error(L, "headers must map names to strings");
      lua_pushvalue(L, -2);
      lua_pushstring(L, lua_tostring(L, -2));
      lua_rawset(L, s_headers);
      lua_pop(L, 1);
    }
  }
  lua_pop(L, 1);

  /* body: a string, a table sent as JSON, or 'form' fields */
  switch (lua_getfield(L, opts, "body")) {
    case LUA_TNIL:
      if (option(L, opts, "form", LUA_TTABLE, "a table")) {
        push_query(L, -1);
        lua_replace(L, s_body);
        if (!has_header(L, s_headers, "content-type")) {
          lua_pushliteral(L, "application/x-www-form-urlencoded");
          lua_setfield(L, s_headers, "Content-Type");
        }
      }
      lua_pop(L, 1);
      break;
    case LUA_TTABLE:
      lua_pushcfunction(L, luart_json_encode);
      lua_insert(L, -2);
      lua_call(L, 1, 1);
      lua_pushvalue(L, -1);
      lua_replace(L, s_body);
      if (!has_header(L, s_headers, "content-type")) {
        lua_pushliteral(L, "application/json");
        lua_setfield(L, s_headers, "Content-Type");
      }
      break;
    case LUA_TSTRING: case LUA_TNUMBER:
      lua_tostring(L, -1);
      lua_pushvalue(L, -1);
      lua_replace(L, s_body);
      break;
    default:
      return luaL_error(L, "option 'body' must be a string or a table, not %s",
                        luaL_typename(L, -1));
  }
  lua_pop(L, 1);  /* body option */
  if (lua_isstring(L, s_body)) body = lua_tolstring(L, s_body, &body_len);
  lua_pushvalue(L, s_headers);
  lua_setfield(L, s_req, "headers");

  /* method */
  if (option(L, opts, "method", LUA_TSTRING, "a string")) {
    luaL_Buffer b;
    const char *m = lua_tostring(L, -1);
    luaL_buffinit(L, &b);
    for (; *m; m++) luaL_addchar(&b, (*m >= 'a' && *m <= 'z') ? (char)(*m - 32) : *m);
    luaL_pushresult(&b);
    lua_remove(L, -2);
  }
  else {
    lua_pop(L, 1);
    lua_pushstring(L, body != NULL ? "POST" : "GET");
  }
  lua_setfield(L, s_req, "method");

  /* timeout */
  if (option(L, opts, "timeout", LUA_TNUMBER, "a number")) {
    if (lua_tonumber(L, -1) <= 0)
      return luaL_error(L, "option 'timeout' must be positive");
  }
  else {
    lua_pop(L, 1);
    lua_pushinteger(L, DEFAULT_TIMEOUT);
  }
  lua_setfield(L, s_req, "timeout");

  /* trust: the only certificate to accept */
  if (option(L, opts, "trust", LUA_TSTRING, "a string")) {
    push_fingerprint(L);
    lua_getfield(L, s_req, "url");
    if (strncmp(lua_tostring(L, -1), "https://", 8) != 0)
      return luaL_error(L, "option 'trust' needs an https address");
    lua_pop(L, 1);
    lua_setfield(L, s_req, "trust");
  }
  lua_pop(L, 1);

  /* send; the body stays anchored at s_body */
  lua_pushvalue(L, s_req);
  if (!luart_host_request(L, body, body_len)) {
    luaL_pushfail(L);
    lua_insert(L, -2);
    return 2;
  }
  /* stack: ..., value, payload */
  if (lua_type(L, -2) != LUA_TTABLE) {
    luaL_pushfail(L);
    lua_pushliteral(L, "the app gave an unreadable answer");
    return 2;
  }
  if (lua_isnil(L, -1)) {
    lua_pop(L, 1);
    lua_pushliteral(L, "");
  }
  lua_setfield(L, -2, "body");
  lua_getfield(L, -1, "status");
  {
    lua_Integer status = lua_tointeger(L, -1);
    lua_pop(L, 1);
    lua_pushboolean(L, status >= 200 && status < 300);
    lua_setfield(L, -2, "ok");
  }
  if (lua_getfield(L, -1, "headers") != LUA_TTABLE) {
    lua_newtable(L);
    lua_setfield(L, -3, "headers");
  }
  lua_pop(L, 1);
  luaL_setmetatable(L, RESPONSE_META);
  return 1;
}


/* Copies the options table at 'idx' (or a new one) to the top. */
static int copy_options (lua_State *L, int idx) {
  lua_newtable(L);
  if (!lua_isnoneornil(L, idx)) {
    luaL_checktype(L, idx, LUA_TTABLE);
    lua_pushnil(L);
    while (lua_next(L, idx)) {
      lua_pushvalue(L, -2);
      lua_insert(L, -2);
      lua_rawset(L, -4);
    }
  }
  return lua_gettop(L);
}


/* http.request(options | url) */
static int http_request (lua_State *L) {
  int opts;
  if (lua_type(L, 1) == LUA_TSTRING) {
    opts = copy_options(L, 2);
    lua_pushvalue(L, 1);
    lua_setfield(L, opts, "url");
  }
  else {
    luaL_checktype(L, 1, LUA_TTABLE);
    opts = 1;
  }
  return request(L, opts);
}


/* http.get(url [, options]) */
static int http_get (lua_State *L) {
  int opts;
  luaL_checkstring(L, 1);
  opts = copy_options(L, 2);
  lua_pushvalue(L, 1);
  lua_setfield(L, opts, "url");
  lua_pushliteral(L, "GET");
  lua_setfield(L, opts, "method");
  return request(L, opts);
}


/* http.post(url, body [, options]) */
static int http_post (lua_State *L) {
  int opts;
  luaL_checkstring(L, 1);
  if (!lua_istable(L, 2)) luaL_checkstring(L, 2);
  opts = copy_options(L, 3);
  lua_pushvalue(L, 1);
  lua_setfield(L, opts, "url");
  lua_pushvalue(L, 2);
  lua_setfield(L, opts, "body");
  lua_pushliteral(L, "POST");
  lua_setfield(L, opts, "method");
  return request(L, opts);
}


/* http.fingerprint(url [, options]) */
static int http_fingerprint (lua_State *L) {
  const char *url = luaL_checkstring(L, 1);
  lua_settop(L, 2);
  if (!lua_isnil(L, 2)) luaL_checktype(L, 2, LUA_TTABLE);
  if (strncmp(url, "https://", 8) != 0) {
    luaL_pushfail(L);
    lua_pushfstring(L, "%s: only https addresses have a certificate", url);
    return 2;
  }
  lua_newtable(L);
  lua_pushliteral(L, "http");
  lua_setfield(L, 3, "service");
  lua_pushliteral(L, "fingerprint");
  lua_setfield(L, 3, "call");
  lua_pushvalue(L, 1);
  lua_setfield(L, 3, "url");
  lua_pushinteger(L, DEFAULT_TIMEOUT);
  if (!lua_isnil(L, 2) && option(L, 2, "timeout", LUA_TNUMBER, "a number")) {
    if (lua_tonumber(L, -1) <= 0)
      return luaL_error(L, "option 'timeout' must be positive");
    lua_replace(L, 4);
  }
  lua_settop(L, 4);
  lua_setfield(L, 3, "timeout");
  if (!luart_host_request(L, NULL, 0)) {
    luaL_pushfail(L);
    lua_insert(L, -2);
    return 2;
  }
  lua_pop(L, 1);  /* payload */
  return 1;
}

/* }====================================================== */


int luart_open_http (lua_State *L) {
  static const luaL_Reg funcs[] = {
    {"request", http_request},
    {"get", http_get},
    {"post", http_post},
    {"fingerprint", http_fingerprint},
    {"urlencode", http_urlencode},
    {NULL, NULL}
  };
  if (luaL_newmetatable(L, RESPONSE_META)) {
    lua_newtable(L);
    lua_pushcfunction(L, response_json);
    lua_setfield(L, -2, "json");
    lua_setfield(L, -2, "__index");
  }
  lua_pop(L, 1);
  luaL_newlib(L, funcs);
  return 1;
}
