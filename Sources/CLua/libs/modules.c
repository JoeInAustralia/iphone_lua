/*
** modules.c
** Modules with names of their own (see modules.lua), and whose code is
** running: that of such a module, or the script's.
**
** The libraries ask this to give each its own stored values, timers,
** notifications and folder. It depends on where the function was written that
** calls the library, not on who called that one: a function that the script
** passes to a module still works with the script's values.
*/

#include <stdio.h>
#include <string.h>

#include "luart_libs.h"
#include "modules_script.h"
#include "../lua/lobject.h"
#include "../lua/lstate.h"


/*
** Registry key of a table with the owners of functions: by the address of a
** function's prototype, the module's table, or false for the script. It also
** holds the functions themselves, as keys, so that the addresses stay theirs,
** and the modules by the addresses of their globals.
*/
#define OWNERS_KEY "luart.owners"


/* Notes the owner at index 'owner' for a prototype and those inside it. */
static void own_prototype (lua_State *L, int owners, int owner, const Proto *p) {
  int i;
  luaL_checkstack(L, 2, NULL);
  lua_pushvalue(L, owner);
  lua_rawsetp(L, owners, p);
  for (i = 0; i < p->sizep; i++) own_prototype(L, owners, owner, p->p[i]);
}


void luart_own_function (lua_State *L) {
  int function = lua_gettop(L) - 1;
  if (lua_isfunction(L, function) && !lua_iscfunction(L, function)) {
    luaL_getsubtable(L, LUA_REGISTRYINDEX, OWNERS_KEY);
    lua_pushvalue(L, function);
    lua_pushboolean(L, 1);
    lua_rawset(L, function + 2);
    own_prototype(L, function + 2, function + 1,
                  ((const LClosure *)lua_topointer(L, function))->p);
  }
  lua_settop(L, function - 1);
}


/* The table that a function has for its globals, or NULL. */
static const void *globals_of (const LClosure *f) {
  int i;
  for (i = 0; i < f->nupvalues && i < f->p->sizeupvalues; i++) {
    const TString *name = f->p->upvalues[i].name;
    const TValue *value = f->upvals[i]->v.p;
    if (name != NULL && strcmp(getstr(name), "_ENV") == 0 && ttistable(value))
      return hvalue(value);
  }
  return NULL;
}


/*
** The field of the module whose function is running, or NULL: when it is the
** script's, or the module does not have the field. The text lasts as long as
** the runtime.
*/
static const char *module_field (lua_State *L, const char *field) {
  const char *value = NULL;
  const CallInfo *ci;
  int top = lua_gettop(L);
  if (!luart_has_modules(L)) return NULL;
  luaL_checkstack(L, 4, NULL);
  luaL_getsubtable(L, LUA_REGISTRYINDEX, OWNERS_KEY);
  /* Functions without an owner are those of the libraries, or were made with
     'load': then their globals say whose they are, or else whoever called them
     counts. */
  for (ci = L->ci; ci != NULL && ci != &L->base_ci; ci = ci->previous) {
    const LClosure *f;
    if (!isLua(ci)) continue;
    f = clLvalue(s2v(ci->func.p));
    if (lua_rawgetp(L, top + 1, f->p) == LUA_TNIL) {
      lua_pop(L, 1);
      lua_rawgetp(L, top + 1, globals_of(f));
    }
    if (!lua_isnil(L, -1)) {
      if (lua_istable(L, -1)) {
        lua_getfield(L, -1, field);
        value = lua_tostring(L, -1);
      }
      break;
    }
    lua_pop(L, 1);
  }
  lua_settop(L, top);
  return value;
}


const char *luart_module_name (lua_State *L) {
  return module_field(L, "name");
}


const char *luart_module_home (lua_State *L) {
  return module_field(L, "home");
}


/*
** {======================================================
** What a file says about itself
** =======================================================
*/

static int is_space (char c) {
  return c == ' ' || c == '\t' || c == '\r';
}

static int is_lower (char c) { return c >= 'a' && c <= 'z'; }
static int is_digit (char c) { return c >= '0' && c <= '9'; }


/* joe.tides: at least two parts, of a-z, 0-9, _ and -, starting with letters */
static int valid_name (const char *s, size_t n) {
  size_t i;
  int parts = 1, starts = 1;
  if (n > LUART_MODULE_NAME) return 0;
  for (i = 0; i < n; i++) {
    if (starts) {
      if (!is_lower(s[i])) return 0;
      starts = 0;
    }
    else if (s[i] == '.') { parts++; starts = 1; }
    else if (!is_lower(s[i]) && !is_digit(s[i]) && s[i] != '_' && s[i] != '-') return 0;
  }
  return parts >= 2 && !starts;
}


/* 1.2.0: numbers with dots between them */
static int valid_version (const char *s, size_t n) {
  size_t i;
  if (n == 0 || n > LUART_MODULE_VERSION || !is_digit(s[n - 1])) return 0;
  for (i = 0; i < n; i++)
    if (!is_digit(s[i]) && !(s[i] == '.' && i > 0 && s[i - 1] != '.')) return 0;
  return 1;
}


/* The value of 'key' in a line of a comment, without the spaces around it. */
static const char *value_of (const char *s, const char *end, const char *key,
                             size_t *length) {
  size_t n = strlen(key);
  if ((size_t)(end - s) < n || memcmp(s, key, n) != 0) return NULL;
  s += n;
  while (s < end && is_space(*s)) s++;
  if (end - s >= 2 && memcmp(end - 2, "]]", 2) == 0) end -= 2;
  while (end > s && is_space(end[-1])) end--;
  *length = (size_t)(end - s);
  return s;
}


void luart_module_header (const char *s, size_t length, luart_module_info *info) {
  const char *stop = s + length, *value;
  int is_block = 0, has_name = 0, has_version = 0;
  size_t n;
  memset(info, 0, sizeof(*info));
  if (length >= 3 && memcmp(s, "\xEF\xBB\xBF", 3) == 0) s += 3;
  if (s < stop && *s == '#') {
    while (s < stop && *s != '\n') s++;
  }
  while (s < stop) {
    const char *end = (const char *)memchr(s, '\n', (size_t)(stop - s));
    const char *next = end != NULL ? end + 1 : stop;
    const char *line = s;
    if (end == NULL) end = stop;
    while (line < end && is_space(*line)) line++;
    if (!is_block && line < end) {
      if (end - line < 2 || line[0] != '-' || line[1] != '-') break;
      if (end - line >= 4 && line[2] == '[' && line[3] == '[') {
        is_block = 1;
        line += 4;
      }
      while (line < end && *line == '-') line++;
      while (line < end && is_space(*line)) line++;
    }
    if (!has_name && (value = value_of(line, end, "module:", &n)) != NULL) {
      if (valid_name(value, n)) {
        memcpy(info->name, value, n);
        has_name = 1;
      }
      /* Several words are a remark, not a name that went wrong. */
      else if (n == 0 || memchr(value, ' ', n) == NULL)
        info->problem = "the name after \"module:\" must be like joe.tides, in small letters "
                        "and with a dot; without one, the file shares the globals and "
                        "stored values of the script";
    }
    else if (!has_version && (value = value_of(line, end, "version:", &n)) != NULL) {
      has_version = 1;
      if (valid_version(value, n)) memcpy(info->version, value, n);
      else has_version = -1;
    }
    if (is_block) {
      const char *p;
      for (p = s; p + 1 < end; p++)
        if (p[0] == ']' && p[1] == ']') is_block = 0;
    }
    s = next;
  }
  if (!has_name) info->version[0] = '\0';
  else {
    info->problem = has_version < 0
      ? "the version must be numbers with dots between them, such as 1.2" : NULL;
  }
}


int luart_module_older (const char *a, const char *b) {
  while (*a != '\0' || *b != '\0') {
    unsigned long x = 0, y = 0;
    for (; is_digit(*a); a++) x = x * 10 + (unsigned long)(*a - '0');
    for (; is_digit(*b); b++) y = y * 10 + (unsigned long)(*b - '0');
    if (x != y) return x < y;
    if (*a == '.') a++;
    if (*b == '.') b++;
  }
  return 0;
}


/* Reads what the file says about itself; the comment at its start is enough. */
static void file_header (const char *filename, luart_module_info *info) {
  char start[4096];
  size_t n = 0;
  FILE *f = fopen(filename, "rb");
  if (f != NULL) {
    n = fread(start, 1, sizeof(start), f);
    fclose(f);
  }
  luart_module_header(start, n, info);
}

/* }====================================================== */


/*
** {======================================================
** For modules.lua
** =======================================================
*/

/* header(source, filename): name, version, problem; nil for each that is not
   there */
static int m_header (lua_State *L) {
  luart_module_info info;
  size_t length;
  if (lua_isstring(L, 1)) {
    const char *source = lua_tolstring(L, 1, &length);
    luart_module_header(source, length, &info);
  }
  else file_header(luaL_checkstring(L, 2), &info);
  lua_pushstring(L, info.name[0] != '\0' ? info.name : NULL);
  lua_pushstring(L, info.version[0] != '\0' ? info.version : NULL);
  lua_pushstring(L, info.problem);
  return 3;
}


/* own(f, module) */
static int m_own (lua_State *L) {
  lua_settop(L, 2);
  if (lua_istable(L, 2)) {
    luart_note_modules(L);
    luaL_getsubtable(L, LUA_REGISTRYINDEX, OWNERS_KEY);
    lua_getfield(L, 2, "env");
    lua_pushvalue(L, 2);
    lua_rawsetp(L, 3, lua_topointer(L, 4));
    lua_settop(L, 2);
  }
  luart_own_function(L);
  return 0;
}


/* declared(name, path): the file, or nil and a message. Looks for joe.tides in
   tides.lua, which may be in any folder under any prefix. */
static int m_declared (lua_State *L) {
  const char *name = luaL_checkstring(L, 1), *path = luaL_checkstring(L, 2);
  const char *last = strrchr(name, '.');
  if (last == NULL || !valid_name(name, strlen(name))) {
    lua_pushnil(L);
    lua_pushliteral(L, "no module with this name (names such as joe.tides have a dot)");
    return 2;
  }
  while (*path != '\0') {
    const char *end = strchr(path, ';');
    size_t n = end != NULL ? (size_t)(end - path) : strlen(path);
    luart_module_info info;
    lua_settop(L, 2);
    lua_pushlstring(L, path, n);
    luaL_gsub(L, lua_tostring(L, -1), "?", last + 1);
    file_header(lua_tostring(L, -1), &info);
    if (strcmp(info.name, name) == 0) return 1;
    path += n + (end != NULL);
  }
  lua_pushnil(L);
  lua_pushfstring(L, "no %s.lua that says \"-- module: %s\"", last + 1, name);
  return 2;
}


/* folder(filename) */
static int m_folder (lua_State *L) {
  const char *filename = luaL_checkstring(L, 1), *end = strrchr(filename, '/');
  if (filename[0] != '/') return 0;
  lua_pushlstring(L, filename, end == filename ? 1 : (size_t)(end - filename));
  return 1;
}


static int m_older (lua_State *L) {
  lua_pushboolean(L, luart_module_older(luaL_checkstring(L, 1), luaL_checkstring(L, 2)));
  return 1;
}


static int m_tell (lua_State *L) {
  luaL_checkstring(L, 1);
  lua_settop(L, 1);
  luart_tell(L);
  return 0;
}


/*
** Checks the second argument of 'require', {version = "1.2"}, and copies the
** version to 'wanted' ("" when there is none). Returns what is wrong with it,
** or NULL.
*/
static const char *check_options (lua_State *L, int arg, char *wanted) {
  static const char usage[] =
    "the second argument of 'require' must be like {version = \"1.2\"}";
  size_t length;
  const char *version;
  wanted[0] = '\0';
  if (lua_isnoneornil(L, arg)) return NULL;
  if (!lua_istable(L, arg)) return usage;
  lua_pushnil(L);
  while (lua_next(L, arg)) {
    if (lua_type(L, -2) != LUA_TSTRING || strcmp(lua_tostring(L, -2), "version") != 0 ||
        lua_type(L, -1) != LUA_TSTRING) {
      lua_pop(L, 2);
      return usage;
    }
    version = lua_tolstring(L, -1, &length);
    if (!valid_version(version, length)) {
      lua_pop(L, 2);
      return usage;
    }
    memcpy(wanted, version, length + 1);
    lua_pop(L, 1);
  }
  return NULL;
}


/*
** calling(f): a function that returns what f returns after true, or raises the
** error that f returns after false. Like Lua's 'require', it is in C, so a tail
** call does not hide the line that the error is about.
*/
static int call_checked (lua_State *L) {
  lua_settop(L, 2);
  lua_pushvalue(L, lua_upvalueindex(1));
  lua_insert(L, 1);
  lua_call(L, 2, 3);
  if (!lua_toboolean(L, 1)) return luaL_error(L, "%s", lua_tostring(L, 2));
  return 2;
}

static int m_calling (lua_State *L) {
  lua_settop(L, 1);
  lua_pushcclosure(L, call_checked, 1);
  return 1;
}


/* wanted(options): the version, or nil; then what is wrong */
static int m_wanted (lua_State *L) {
  char wanted[LUART_MODULE_VERSION + 1];
  const char *problem;
  lua_settop(L, 1);
  problem = check_options(L, 1, wanted);
  lua_pushstring(L, wanted[0] != '\0' ? wanted : NULL);
  lua_pushstring(L, problem);
  return 2;
}


/*
** The script's 'require'. It runs Lua's own in this frame, so that its errors
** are at the line of the script. Upvalues: Lua's one (the 'package' table),
** its function, and the one that modules.lua returns.
*/
static int script_require (lua_State *L) {
  char wanted[LUART_MODULE_VERSION + 1];
  const char *name = luaL_checkstring(L, 1);
  const char *problem = check_options(L, 2, wanted);
  int n;
  if (problem != NULL) return luaL_error(L, "%s", problem);
  n = lua_tocfunction(L, lua_upvalueindex(2))(L);
  if (wanted[0] != '\0') {
    lua_pushvalue(L, lua_upvalueindex(3));
    lua_pushstring(L, name);  /* still at index 1 */
    lua_pushstring(L, wanted);
    lua_call(L, 2, 1);
    if (!lua_isnil(L, -1)) return luaL_error(L, "%s", lua_tostring(L, -1));
    lua_pop(L, 1);
  }
  return n;
}


void luart_open_modules (lua_State *L, lua_CFunction provide) {
  static const luaL_Reg functions[] = {
    {"header", m_header}, {"own", m_own}, {"declared", m_declared},
    {"folder", m_folder}, {"older", m_older}, {"tell", m_tell},
    {"wanted", m_wanted}, {"calling", m_calling}, {NULL, NULL}
  };
  int top = lua_gettop(L);
  if (luaL_loadbufferx(L, modules_script, sizeof(modules_script) - 1,
                       "=modules", "t") != LUA_OK)
    lua_error(L);
  luaL_newlib(L, functions);
  lua_pushcfunction(L, provide);
  lua_setfield(L, -2, "provide");
  lua_call(L, 1, 1);
  lua_getglobal(L, "require");
  lua_getupvalue(L, -1, 1);
  lua_pushvalue(L, -2);
  lua_pushvalue(L, top + 1);
  lua_pushcclosure(L, script_require, 3);
  lua_setglobal(L, "require");
  lua_settop(L, top);
}

/* }====================================================== */
