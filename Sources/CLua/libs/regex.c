/*
** regex.c
** The 'regex' library: regular expressions (ICU syntax, as used by
** NSRegularExpression), for when Lua patterns are not enough.
**
** Matching is done by the engine the host installs with
** luart_set_regex_engine; this file adapts it to Lua, with string.find
** conventions: byte positions counted from 1, captures as extra results.
*/

#include "luart_libs.h"

#include <stdlib.h>
#include <string.h>


#define RESULT_META "luart.regex.result"


static int result_gc (lua_State *L) {
  luart_regex_result *r = (luart_regex_result *)lua_touserdata(L, 1);
  free(r->ranges);
  free(r->error);
  r->ranges = NULL;
  r->error = NULL;
  return 0;
}


static unsigned check_flags (lua_State *L, int arg) {
  const char *s = luaL_optstring(L, arg, "");
  unsigned flags = 0;
  for (; *s; s++) {
    switch (*s) {
      case 'i': flags |= LUART_REGEX_CASELESS; break;
      case 'm': flags |= LUART_REGEX_MULTILINE; break;
      case 's': flags |= LUART_REGEX_DOTALL; break;
      case 'x': flags |= LUART_REGEX_EXTENDED; break;
      default:
        return (unsigned)luaL_argerror(L, arg, lua_pushfstring(L,
               "unknown flag '%c' (use i, m, s or x)", *s));
    }
  }
  return flags;
}


/* Converts a Lua start position to a byte offset; -1 if past the end. */
static long long start_offset (lua_State *L, int arg, const char *s, size_t len) {
  lua_Integer init = luaL_optinteger(L, arg, 1);
  size_t pos;
  if (init > 0) pos = (size_t)init - 1;
  else if (init == 0) pos = 0;
  else if ((size_t)-init > len) pos = 0;
  else pos = len - (size_t)-init;
  if (pos > len) return -1;
  while (pos < len && ((unsigned char)s[pos] & 0xC0) == 0x80) pos++;
  return (long long)pos;
}


/*
** Runs the engine and pushes the result userdata, which frees the
** engine's buffers when collected.
*/
static luart_regex_result *search (lua_State *L, const char *s, size_t len,
                                   int pattern_arg, unsigned flags,
                                   size_t start, size_t max) {
  size_t plen;
  const char *pattern = luaL_checklstring(L, pattern_arg, &plen);
  luart_regex_fn engine = luart_regex_engine();
  luart_regex_result *r;
  if (engine == NULL) luaL_error(L, "regular expressions are not available");
  if (!luart_valid_utf8(pattern, plen))
    luaL_argerror(L, pattern_arg, "pattern is not valid UTF-8");
  if (!luart_valid_utf8(s, len))
    luaL_error(L, "the string is not valid UTF-8");
  r = (luart_regex_result *)lua_newuserdatauv(L, sizeof(*r), 0);
  memset(r, 0, sizeof(*r));
  luaL_setmetatable(L, RESULT_META);
  engine(pattern, plen, flags, s, len, start, max, r);
  if (r->error != NULL)
    luaL_error(L, "invalid pattern '%s': %s", pattern, r->error);
  if (r->matches > 0 && r->ranges == NULL)
    luaL_error(L, "not enough memory");
  return r;
}


static const size_t *match_ranges (const luart_regex_result *r, size_t i) {
  return r->ranges + i * (r->groups + 1) * 2;
}


static void push_range (lua_State *L, const char *s, const size_t *range) {
  if (range[0] == LUART_REGEX_NONE) lua_pushnil(L);
  else lua_pushlstring(L, s + range[0], range[1] - range[0]);
}


/* Pushes the captures, or the whole match when there are none. */
static int push_captures (lua_State *L, const char *s,
                          const luart_regex_result *r, size_t i,
                          int whole_if_none) {
  const size_t *m = match_ranges(r, i);
  size_t g;
  if (r->groups == 0) {
    if (!whole_if_none) return 0;
    push_range(L, s, m);
    return 1;
  }
  luaL_checkstack(L, (int)r->groups, "too many captures");
  for (g = 1; g <= r->groups; g++) push_range(L, s, m + 2 * g);
  return (int)r->groups;
}


static int regex_find (lua_State *L) {
  size_t len;
  const char *s = luaL_checklstring(L, 1, &len);
  long long start = start_offset(L, 3, s, len);
  unsigned flags = check_flags(L, 4);
  luart_regex_result *r;
  const size_t *m;
  if (start < 0) { lua_pushnil(L); return 1; }
  r = search(L, s, len, 2, flags, (size_t)start, 1);
  if (r->matches == 0) { lua_pushnil(L); return 1; }
  m = match_ranges(r, 0);
  lua_pushinteger(L, (lua_Integer)m[0] + 1);
  lua_pushinteger(L, (lua_Integer)m[1]);
  return 2 + push_captures(L, s, r, 0, 0);
}


static int regex_match (lua_State *L) {
  size_t len;
  const char *s = luaL_checklstring(L, 1, &len);
  long long start = start_offset(L, 3, s, len);
  unsigned flags = check_flags(L, 4);
  luart_regex_result *r;
  if (start < 0) { lua_pushnil(L); return 1; }
  r = search(L, s, len, 2, flags, (size_t)start, 1);
  if (r->matches == 0) { lua_pushnil(L); return 1; }
  return push_captures(L, s, r, 0, 1);
}


static int regex_test (lua_State *L) {
  size_t len;
  const char *s = luaL_checklstring(L, 1, &len);
  unsigned flags = check_flags(L, 3);
  luart_regex_result *r = search(L, s, len, 2, flags, 0, 1);
  lua_pushboolean(L, r->matches > 0);
  return 1;
}


static int gmatch_next (lua_State *L) {
  const char *s = lua_tostring(L, lua_upvalueindex(1));
  luart_regex_result *r = (luart_regex_result *)lua_touserdata(L, lua_upvalueindex(2));
  lua_Integer i = lua_tointeger(L, lua_upvalueindex(3));
  if ((size_t)i >= r->matches) return 0;
  lua_pushinteger(L, i + 1);
  lua_replace(L, lua_upvalueindex(3));
  return push_captures(L, s, r, (size_t)i, 1);
}


static int regex_gmatch (lua_State *L) {
  size_t len;
  const char *s = luaL_checklstring(L, 1, &len);
  unsigned flags = check_flags(L, 3);
  lua_settop(L, 3);
  search(L, s, len, 2, flags, 0, 0);
  lua_pushvalue(L, 1);
  lua_insert(L, -2);
  lua_pushinteger(L, 0);
  lua_pushcclosure(L, gmatch_next, 3);
  return 1;
}


static void add_template (lua_State *L, luaL_Buffer *b, const char *s,
                          const size_t *m, size_t groups,
                          const char *repl, size_t rlen) {
  size_t i;
  for (i = 0; i < rlen; i++) {
    char c = repl[i];
    size_t g;
    if (c != '$') { luaL_addchar(b, c); continue; }
    i++;
    if (i < rlen && repl[i] == '$') { luaL_addchar(b, '$'); continue; }
    if (i < rlen && repl[i] >= '0' && repl[i] <= '9') g = (size_t)(repl[i] - '0');
    else if (i < rlen && repl[i] == '{') {
      g = 0;
      i++;
      if (i >= rlen || repl[i] < '0' || repl[i] > '9') goto bad;
      while (i < rlen && repl[i] >= '0' && repl[i] <= '9' && g < 100000)
        g = g * 10 + (size_t)(repl[i++] - '0');
      if (i >= rlen || repl[i] != '}') goto bad;
    }
    else goto bad;
    if (g > groups)
      luaL_error(L, "invalid capture $%d in replacement (the pattern has %d)",
                 (int)g, (int)groups);
    if (m[2 * g] != LUART_REGEX_NONE)
      luaL_addlstring(b, s + m[2 * g], m[2 * g + 1] - m[2 * g]);
    continue;
  bad:
    luaL_error(L, "invalid use of '$' in replacement (use $1, ${10} or $$)");
  }
}


static int regex_gsub (lua_State *L) {
  size_t len, i, last = 0;
  const char *s = luaL_checklstring(L, 1, &len);
  int rt = lua_type(L, 3);
  lua_Integer max = luaL_optinteger(L, 4, 0);
  unsigned flags = check_flags(L, 5);
  luart_regex_result *r;
  luaL_Buffer b;
  luaL_argexpected(L, rt == LUA_TNUMBER || rt == LUA_TSTRING ||
                   rt == LUA_TFUNCTION || rt == LUA_TTABLE, 3,
                   "string/function/table");
  luaL_argcheck(L, max >= 0, 4, "must not be negative");
  lua_settop(L, 5);
  r = search(L, s, len, 2, flags, 0, (size_t)max);
  if (lua_isinteger(L, 4) && max == 0) r->matches = 0;
  luaL_buffinit(L, &b);
  for (i = 0; i < r->matches; i++) {
    const size_t *m = match_ranges(r, i);
    luaL_addlstring(&b, s + last, m[0] - last);
    if (rt == LUA_TSTRING || rt == LUA_TNUMBER) {
      size_t rlen;
      const char *repl = lua_tolstring(L, 3, &rlen);
      add_template(L, &b, s, m, r->groups, repl, rlen);
    }
    else {
      if (rt == LUA_TFUNCTION) {
        int n;
        lua_pushvalue(L, 3);
        n = push_captures(L, s, r, i, 1);
        lua_call(L, n, 1);
      }
      else {
        push_range(L, s, r->groups > 0 ? m + 2 : m);
        lua_gettable(L, 3);
      }
      if (!lua_toboolean(L, -1)) {
        lua_pop(L, 1);
        luaL_addlstring(&b, s + m[0], m[1] - m[0]);
      }
      else if (!lua_isstring(L, -1))
        return luaL_error(L, "invalid replacement value (a %s)", luaL_typename(L, -1));
      else {
        lua_tostring(L, -1);
        luaL_addvalue(&b);
      }
    }
    last = m[1];
  }
  luaL_addlstring(&b, s + last, len - last);
  luaL_pushresult(&b);
  lua_pushinteger(L, (lua_Integer)r->matches);
  return 2;
}


static int regex_split (lua_State *L) {
  size_t len, i, last = 0;
  const char *s = luaL_checklstring(L, 1, &len);
  lua_Integer limit = luaL_optinteger(L, 3, 0);
  unsigned flags = check_flags(L, 4);
  luart_regex_result *r;
  luaL_argcheck(L, limit >= 0, 3, "must not be negative");
  r = search(L, s, len, 2, flags, 0, limit > 0 ? (size_t)limit - 1 : 0);
  if (limit == 1) r->matches = 0;
  lua_createtable(L, (int)r->matches + 1, 0);
  for (i = 0; i < r->matches; i++) {
    const size_t *m = match_ranges(r, i);
    lua_pushlstring(L, s + last, m[0] - last);
    lua_rawseti(L, -2, (lua_Integer)i + 1);
    last = m[1];
  }
  lua_pushlstring(L, s + last, len - last);
  lua_rawseti(L, -2, (lua_Integer)r->matches + 1);
  return 1;
}


static int regex_escape (lua_State *L) {
  size_t len, i;
  const char *s = luaL_checklstring(L, 1, &len);
  luaL_Buffer b;
  luaL_buffinit(L, &b);
  for (i = 0; i < len; i++) {
    unsigned char c = (unsigned char)s[i];
    if (c < 0x80 && c > ' ' && !(c >= '0' && c <= '9') &&
        !(c >= 'a' && c <= 'z') && !(c >= 'A' && c <= 'Z') && c != '_')
      luaL_addchar(&b, '\\');
    luaL_addchar(&b, (char)c);
  }
  luaL_pushresult(&b);
  return 1;
}


int luart_open_regex (lua_State *L) {
  static const luaL_Reg funcs[] = {
    {"find", regex_find},
    {"match", regex_match},
    {"test", regex_test},
    {"gmatch", regex_gmatch},
    {"gsub", regex_gsub},
    {"split", regex_split},
    {"escape", regex_escape},
    {NULL, NULL}
  };
  luaL_newmetatable(L, RESULT_META);
  lua_pushcfunction(L, result_gc);
  lua_setfield(L, -2, "__gc");
  lua_pop(L, 1);
  luaL_newlib(L, funcs);
  return 1;
}
