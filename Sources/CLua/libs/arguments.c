/*
** arguments.c
** Named arguments for the functions of the app's libraries.
**
** Scripts give the arguments in a table: files.write({"notes.txt", data = s}).
** The first may go without its name when it is what the function acts on, and
** then without the table when it is the only one: files.read("notes.txt").
** This checks a call against the function's description, before the function
** does anything, and hands it the arguments one after another. The
** descriptions are those of the documentation: Scripts/embed-arguments.py
** makes arguments_table.h from them.
*/

#include <string.h>

#include "luart_libs.h"
#include "../lua/lopcodes.h"
#include "../lua/lstate.h"

#undef luaL_argerror

/* What an argument may be. */
enum {
  ARG_BOOLEAN = 1, ARG_NUMBER = 2, ARG_INTEGER = 4, ARG_STRING = 8,
  ARG_TABLE = 16, ARG_FUNCTION = 32, ARG_ANY = 64,
  ARG_POINT = 128,      /* {10, 20} or {x = 10, y = 20} */
  ARG_SIZE = 256,       /* {200, 100} or {width = 200, height = 100} */
  ARG_RECTANGLE = 512,  /* {x = , y = , width = , height = } */
  ARG_COLOR = 1024,    /* "red", {255, 0, 0} or {red = , green = , blue = } */
  ARG_POSITION = 2048,  /* a table with a latitude and a longitude */
  ARG_LIST = 4096,
  ARG_OBJECT = 8192     /* something the app made: see 'kind' */
};

#define ARG_SHAPES (ARG_POINT | ARG_SIZE | ARG_RECTANGLE | ARG_COLOR | ARG_POSITION)

enum { ARG_OPTIONAL = 1, ARG_SUBJECT = 2, ARG_VARIADIC = 4 };

typedef struct luart_argument {
  const char *name;
  const char *kind;       /* the kind of object, or several: "a|b" */
  unsigned short types;
  unsigned char flags;
  signed char whole;      /* the argument that this is a part of, or -1 */
  signed char slot;       /* where it goes; -1 is in the table of options */
} luart_argument;

enum {
  ARGS_NAMED,   /* one table; the first may be unnamed */
  ARGS_VALUE,   /* a value of any type, then a table with the others */
  ARGS_LIST     /* one table; all may be unnamed, in order */
};

typedef struct luart_function {
  const char *name;
  const luart_argument *args;
  unsigned char count, how, method;
  unsigned char native;   /* written in C: gets the parts of shapes */
  signed char slots, options;
} luart_function;

#include "arguments_table.h"

#define META "luart.arguments"

/* What the wrapper of a function in C keeps, as its last upvalue. */
typedef struct wrapped {
  const luart_function *f;
  lua_CFunction call;
} wrapped;

typedef struct call {
  lua_State *L;
  const luart_function *f;
  int level;              /* of the script, for errors */
  int given;              /* how many values it was called with */
  int values;             /* where the arguments are in the stack, less 1 */
} call;


static int is_stand_in (const CallInfo *ci) {
  const TValue *f = s2v(ci->func.p);
  return ttisCclosure(f) && luart_stands_in(clCvalue(f)->f);
}


/*
** Pushes the place of the caller at a level, as luaL_where. Does not count the
** functions that stand in for others, nor one of a library that ends by
** returning what such a one returns: Lua would have left it already.
*/
static void where (lua_State *L, int level) {
  lua_Debug ar;
  int i;
  for (i = 1; lua_getstack(L, i, &ar); i++) {
    const CallInfo *ci = ar.i_ci;
    if (is_stand_in(ci)) continue;
    if (ci != L->ci && isLua(ci) && is_stand_in(ci->next) && luart_is_library(ci) &&
        GET_OPCODE(ci->u.l.savedpc[-1]) == OP_TAILCALL) continue;
    if (--level == 0) break;
  }
  luaL_where(L, i);
}



/*
** {======================================================
** Errors
** =======================================================
*/

/* Raises the string on top of the stack, with the function's name. */
static int fail (call *c) {
  lua_State *L = c->L;
  where(L, c->level);
  lua_insert(L, -2);
  lua_pushfstring(L, "%s: ", c->f->name);
  lua_insert(L, -2);
  lua_concat(L, 3);
  return lua_error(L);
}


static void add_expected (luaL_Buffer *b, const luart_argument *a) {
  static const struct { unsigned type; const char *text; } texts[] = {
    {ARG_STRING, "a string"},
    {ARG_NUMBER, "a number"},
    {ARG_INTEGER, "a whole number"},
    {ARG_BOOLEAN, "true or false"},
    {ARG_FUNCTION, "a function"},
    {ARG_POINT, "a point such as {10, 20}"},
    {ARG_SIZE, "a size such as {200, 100}"},
    {ARG_RECTANGLE, "a rectangle such as {x = 0, y = 0, width = 200, height = 100}"},
    {ARG_COLOR, "a color such as \"red\", \"#FF8800\" or {255, 136, 0}"},
    {ARG_POSITION, "a table with a latitude (-90 to 90) and a longitude (-180 to 180)"},
    {ARG_LIST, "a list"},
    {ARG_TABLE, "a table"},
  };
  unsigned left = a->types;
  size_t i;
  int any = 0;
  for (i = 0; i < sizeof(texts) / sizeof(texts[0]); i++) {
    if (!(left & texts[i].type)) continue;
    left &= ~texts[i].type;
    if (any) luaL_addstring(b, left ? ", " : " or ");
    luaL_addstring(b, texts[i].text);
    any = 1;
  }
  if (left & ARG_OBJECT) {
    const char *kind = a->kind;
    for (;;) {
      size_t length = strcspn(kind, "|");
      if (any) luaL_addstring(b, " or ");
      luaL_addstring(b, strchr("aeiou", kind[0]) != NULL ? "an " : "a ");
      luaL_addlstring(b, kind, length);
      any = 1;
      if (kind[length] == '\0') break;
      kind += length + 1;
    }
  }
}


static const char *what (lua_State *L, int index) {
  switch (lua_type(L, index)) {
    case LUA_TNIL: case LUA_TNONE: return "nil";
    case LUA_TBOOLEAN: return lua_toboolean(L, index) ? "true" : "false";
    case LUA_TTABLE:
      if (luaL_getmetafield(L, index, "__name") == LUA_TSTRING) {
        const char *name = lua_tostring(L, -1), *dot = strrchr(name, '.');
        lua_pop(L, 1);  /* the metatable keeps it */
        return lua_pushfstring(L, "a %s", dot ? dot + 1 : name);
      }
      return "a table";
    case LUA_TNUMBER: return lua_pushfstring(L, "%s", luaL_tolstring(L, index, NULL));
    default: return lua_pushfstring(L, "a %s", luaL_typename(L, index));
  }
}


static int wrong_type (call *c, const luart_argument *a, int index) {
  lua_State *L = c->L;
  const char *got;
  luaL_Buffer b;
  index = lua_absindex(L, index);
  got = what(L, index);
  luaL_buffinit(L, &b);
  add_expected(&b, a);
  luaL_pushresult(&b);
  lua_pushfstring(L, "'%s' must be %s, not %s", a->name, lua_tostring(L, -1), got);
  return fail(c);
}


/* How many changes of a letter turn one name into the other, up to 3. */
static int distance (const char *a, const char *b) {
  int row[32], i, j;
  size_t n = strlen(a), m = strlen(b);
  if (n > 30 || m > 30) return 3;
  for (j = 0; j <= (int)m; j++) row[j] = j;
  for (i = 1; i <= (int)n; i++) {
    int corner = row[0];
    row[0] = i;
    for (j = 1; j <= (int)m; j++) {
      int best = corner + (a[i - 1] != b[j - 1]);
      corner = row[j];
      if (row[j] + 1 < best) best = row[j] + 1;
      if (row[j - 1] + 1 < best) best = row[j - 1] + 1;
      row[j] = best;
    }
  }
  return row[m] > 3 ? 3 : row[m];
}


int luart_close_name (const char *given, const char *known) {
  size_t length = strlen(given);
  int d = distance(given, known);
  return d <= (length > 4 ? 2 : 1) ? d : 3;
}


static int unknown (call *c, int key) {
  lua_State *L = c->L;
  const luart_function *f = c->f;
  const char *name;
  int i, best = 3, found = -1;
  luaL_Buffer b;
  if (lua_type(L, key) != LUA_TSTRING) {
    lua_pushfstring(L, "an argument cannot be named by %s",
                    lua_type(L, key) == LUA_TNUMBER ? "a number" : what(L, key));
    return fail(c);
  }
  name = lua_tostring(L, key);
  for (i = c->f->how == ARGS_VALUE; i < f->count; i++) {
    int d = luart_close_name(name, f->args[i].name);
    if (d < best) { best = d; found = i; }
  }
  if (found >= 0) {
    lua_pushfstring(L, "unknown argument '%s'. Did you mean '%s'?", name,
                    f->args[found].name);
    return fail(c);
  }
  luaL_buffinit(L, &b);
  for (i = c->f->how == ARGS_VALUE; i < f->count; i++) {
    if (luaL_bufflen(&b) > 0)
      luaL_addstring(&b, i == f->count - 1 ? " and " : ", ");
    luaL_addstring(&b, f->args[i].name);
  }
  luaL_pushresult(&b);
  lua_pushfstring(L, "unknown argument '%s' (it takes %s)", name, lua_tostring(L, -1));
  return fail(c);
}


/* A value as it is written in code, or "..." */
static void add_value (lua_State *L, luaL_Buffer *b, int index) {
  size_t length, i;
  const char *s;
  int type = lua_type(L, index);
  if (type == LUA_TNUMBER) {
    luaL_tolstring(L, index, NULL);
    luaL_addvalue(b);
    return;
  }
  if (type == LUA_TSTRING) {
    s = lua_tolstring(L, index, &length);
    for (i = 0; i < length && i <= 40; i++)
      if ((unsigned char)s[i] < 32 || s[i] == '"' || s[i] == '\\') break;
    if (i == length) {
      luaL_addchar(b, '"');
      luaL_addstring(b, s);
      luaL_addchar(b, '"');
      return;
    }
  }
  luaL_addstring(b, "...");
}


/* How many values an argument was before the arguments had names. */
static int width (const luart_argument *a) {
  return a->types & (ARG_POINT | ARG_SIZE) ? 2 : a->types & ARG_RECTANGLE ? 4 : 1;
}


/*
** The call was written with values one after another, as before the arguments
** had names: shows how it is written now. 'first' is the first value.
*/
static int old_call (call *c, int first) {
  lua_State *L = c->L;
  const luart_function *f = c->f;
  int i, shown = 0, wanted = 0, values = c->given;
  luaL_Buffer b;
  if (values > 12) values = 12;
  luaL_checkstack(L, 10, NULL);
  luaL_buffinit(L, &b);
  luaL_addstring(&b, f->how == ARGS_LIST ? "takes its values in one table: "
                                         : "takes its values by name: ");
  luaL_addstring(&b, f->name);
  luaL_addchar(&b, '(');
  if (f->how == ARGS_VALUE) {
    add_value(L, &b, first);
    if (f->count > 1) luaL_addstring(&b, ", ");
  }
  if (f->how != ARGS_VALUE || f->count > 1) luaL_addchar(&b, '{');
  if (f->how == ARGS_LIST) {
    for (i = 0; i < values; i++) {
      if (i > 0) luaL_addstring(&b, ", ");
      add_value(L, &b, first + i);
    }
  }
  else {
    i = f->how == ARGS_VALUE;
    values -= i;
    /* those it needs, and then others up to as many as were given */
    {
      int j;
      for (j = i; j < f->count; j++) {
        const luart_argument *a = &f->args[j];
        if (!(a->flags & ARG_OPTIONAL) && !(a->whole >= 0 && f->args[a->whole].flags & ARG_SUBJECT))
          wanted += width(a);
      }
    }
    for (; i < f->count; i++) {
      const luart_argument *a = &f->args[i];
      int needed = !(a->flags & ARG_OPTIONAL) || a->flags & ARG_SUBJECT;
      if (a->whole >= 0 && f->args[a->whole].flags & ARG_SUBJECT) continue;
      if (!needed && (wanted >= values || (i + 1 < f->count && f->args[i + 1].whole == i)))
        continue;
      if (!needed) wanted += width(a);
      if (shown++ > 0) luaL_addstring(&b, ", ");
      if (!(a->flags & ARG_SUBJECT)) {
        luaL_addstring(&b, a->name);
        luaL_addstring(&b, " = ");
      }
      if (width(a) > 1) luaL_addstring(&b, "{...}");
      else if (i == 0) add_value(L, &b, first);
      else luaL_addstring(&b, "...");
    }
  }
  if (f->how != ARGS_VALUE || f->count > 1) luaL_addchar(&b, '}');
  luaL_addchar(&b, ')');
  luaL_pushresult(&b);
  return fail(c);
}

/* }====================================================== */


/*
** {======================================================
** Types
** =======================================================
*/

/* Whether 'name' is one of the kinds. */
static int is_kind (const char *kinds, const char *name) {
  size_t length = strlen(name);
  for (;;) {
    size_t next = strcspn(kinds, "|");
    if (next == length && memcmp(kinds, name, length) == 0) return 1;
    if (kinds[next] == '\0') return 0;
    kinds += next + 1;
  }
}


/* Whether the value was made by the app, such as a widget. */
static int is_object (lua_State *L, int index, const char *kind) {
  int type = lua_type(L, index), found = 0;
  if (type != LUA_TTABLE && type != LUA_TUSERDATA) return 0;
  if (!lua_getmetatable(L, index)) return 0;
  lua_pushliteral(L, "__name");
  if (lua_rawget(L, -2) == LUA_TSTRING) {
    const char *name = lua_tostring(L, -1), *dot = strrchr(name, '.');
    found = kind == NULL || is_kind(kind, dot ? dot + 1 : name);
  }
  lua_pop(L, 2);
  return found;
}


static int is_plain_table (lua_State *L, int index) {
  return lua_type(L, index) == LUA_TTABLE && !is_object(L, index, NULL);
}


/*
** Reads the numbers of a shape, written as {10, 20} (when 'list') or with
** names, of which 'needed' must be there. Returns how many there are, or 0
** when it is no such shape. Other names are fine when all are needed: a touch
** is a point too, and a misspelled name is missed anyway.
*/
static int shape (lua_State *L, int index, const char *const *names, int count,
                  int needed, int list, double *out) {
  int i, found = 0, first;
  index = lua_absindex(L, index);
  if (!lua_istable(L, index)) return 0;
  if (list) {
    list = lua_rawgeti(L, index, 1) != LUA_TNIL;
    lua_pop(L, 1);
  }
  lua_pushnil(L);
  while (lua_next(L, index)) {
    int which = -1;
    if (list) {
      if (lua_isinteger(L, -2)) {
        lua_Integer n = lua_tointeger(L, -2);
        if (n >= 1 && n <= count) which = (int)n - 1;
      }
    }
    else if (lua_type(L, -2) == LUA_TSTRING) {
      const char *key = lua_tostring(L, -2);
      for (i = 0; i < count; i++) if (strcmp(key, names[i]) == 0) which = i;
      if (which < 0 && needed == count) {
        lua_pop(L, 1);
        continue;
      }
    }
    if (which < 0 || lua_type(L, -1) != LUA_TNUMBER) {
      lua_pop(L, 2);
      return 0;
    }
    out[which] = lua_tonumber(L, -1);
    if (out[which] != out[which]) { lua_pop(L, 2); return 0; }
    found |= 1 << which;
    lua_pop(L, 1);
  }
  for (first = 0; found & 1 << first; first++) ;
  return first >= needed && found == (1 << first) - 1 ? first : 0;
}


static const char *const point_names[] = {"x", "y"};
static const char *const size_names[] = {"width", "height"};
static const char *const rectangle_names[] = {"x", "y", "width", "height"};
static const char *const color_names[] = {"red", "green", "blue", "alpha"};


int luart_push_color (lua_State *L, int index) {
  double v[4];
  int i, n[4];
  static const char digits[] = "0123456789ABCDEF";
  char text[10];
  v[3] = 1;
  if (!shape(L, index, color_names, 4, 3, 1, v)) return 0;
  v[3] *= 255;
  for (i = 0; i < 4; i++) n[i] = v[i] <= 0 ? 0 : v[i] >= 255 ? 255 : (int)(v[i] + 0.5);
  text[0] = '#';
  for (i = 0; i < 4; i++) {
    text[1 + i * 2] = digits[n[i] >> 4];
    text[2 + i * 2] = digits[n[i] & 15];
  }
  lua_pushlstring(L, text, n[3] == 255 ? 7 : 9);
  return 1;
}


static int is_position (lua_State *L, int index) {
  double latitude, longitude;
  int ok;
  if (!lua_istable(L, index)) return 0;
  index = lua_absindex(L, index);
  lua_getfield(L, index, "latitude");
  lua_getfield(L, index, "longitude");
  ok = lua_type(L, -2) == LUA_TNUMBER && lua_type(L, -1) == LUA_TNUMBER;
  latitude = lua_tonumber(L, -2);
  longitude = lua_tonumber(L, -1);
  lua_pop(L, 2);
  return ok && latitude >= -90 && latitude <= 90 && longitude >= -180 && longitude <= 180;
}


/* Checks the value at 'index', and replaces it when it is written in another
   way than the function expects. */
static void check_type (call *c, const luart_argument *a, int index) {
  lua_State *L = c->L;
  unsigned types = a->types;
  double v[4];
  if (types & ARG_ANY) return;
  switch (lua_type(L, index)) {
    case LUA_TBOOLEAN:
      if (types & ARG_BOOLEAN) return;
      break;
    case LUA_TNUMBER:
      if (types & ARG_NUMBER) return;
      if (types & ARG_INTEGER) {
        int whole;
        lua_Integer n = lua_tointegerx(L, index, &whole);
        if (whole) {
          lua_pushinteger(L, n);
          lua_replace(L, index);
          return;
        }
      }
      if (types & ARG_STRING) {
        lua_tostring(L, index);
        return;
      }
      break;
    case LUA_TSTRING:
      if (types & (ARG_STRING | ARG_COLOR)) return;
      break;
    case LUA_TFUNCTION:
      if (types & ARG_FUNCTION) return;
      break;
    case LUA_TTABLE:
      if (types & (ARG_TABLE | ARG_LIST)) return;
      if (types & ARG_POSITION && is_position(L, index)) return;
      if (types & ARG_POINT && shape(L, index, point_names, 2, 2, 1, v)) return;
      if (types & ARG_SIZE && shape(L, index, size_names, 2, 2, 1, v)) return;
      if (types & ARG_RECTANGLE && shape(L, index, rectangle_names, 4, 4, 0, v)) return;
      if (types & ARG_COLOR && luart_push_color(L, index)) {
        lua_replace(L, index);
        return;
      }
      break;
    default: break;
  }
  if (types & ARG_OBJECT && is_object(L, index, a->kind)) return;
  wrong_type(c, a, index);
}

/* }====================================================== */


/*
** {======================================================
** Calls
** =======================================================
*/

/* Takes argument 'i' from the top of the stack. */
static void take (call *c, int i) {
  lua_State *L = c->L;
  const luart_argument *a = &c->f->args[i];
  if (!lua_isnil(L, c->values + 1 + i)) {
    lua_pushfstring(L, "'%s' is given twice, by name and without it", a->name);
    fail(c);
  }
  lua_replace(L, c->values + 1 + i);
}


/* Pushes the unknown name to complain about, given that the key below the top
   is unknown: of several names always the same one, whatever the order of the
   table is. */
static void first_unknown (call *c, int index, int from) {
  lua_State *L = c->L;
  const luart_function *f = c->f;
  lua_pushvalue(L, -2);
  if (lua_type(L, -1) != LUA_TSTRING) return;
  lua_pushnil(L);
  while (lua_next(L, index)) {
    lua_pop(L, 1);
    if (lua_type(L, -1) == LUA_TSTRING) {
      const char *key = lua_tostring(L, -1);
      int i;
      for (i = from; i < f->count; i++)
        if (strcmp(key, f->args[i].name) == 0) break;
      if (i == f->count && strcmp(key, lua_tostring(L, -2)) < 0) {
        lua_pushvalue(L, -1);
        lua_replace(L, -3);
      }
    }
  }
}


/* Takes the arguments of the table at 'index'; the first 'unnamed' of them
   can go without a name. */
static void take_table (call *c, int index, int unnamed, int from) {
  lua_State *L = c->L;
  const luart_function *f = c->f;
  lua_pushnil(L);
  while (lua_next(L, index)) {
    int i = f->count;
    if (lua_isinteger(L, -2)) {
      lua_Integer n = lua_tointeger(L, -2);
      if (n >= 1 && n <= unnamed) i = (int)n - 1;
      else if (n >= 1 && f->how == ARGS_LIST) {
        lua_pushfstring(L, "takes at most %d values", unnamed);
        fail(c);
      }
      else if (n >= 1) {
        if (f->args[0].flags & ARG_SUBJECT && f->how == ARGS_NAMED)
          lua_pushfstring(L, "only the first value can go without a name, '%s'",
                          f->args[0].name);
        else
          lua_pushfstring(L, "every value needs a name, as in %s({%s = ...})",
                          f->name, f->args[0].name);
        fail(c);
      }
      if (i == 0 && f->how == ARGS_NAMED && f->args[0].types & ARG_SHAPES &&
          !(f->args[0].types & ARG_NUMBER) && lua_type(L, -1) == LUA_TNUMBER) {
        lua_pushfstring(L, "a table on its own holds the arguments, so give this one its name: %s({%s = {...}})",
                        f->name, f->args[0].name);
        fail(c);
      }
      if (i == 0 && f->how == ARGS_NAMED && !(f->args[0].types & (ARG_SHAPES | ARG_ANY)) &&
          is_plain_table(L, -1) && f->args[0].types & (ARG_TABLE | ARG_LIST)) {
        lua_pushfstring(L, "a table needs its name here: %s({%s = {...}})", f->name,
                        f->args[0].name);
        fail(c);
      }
    }
    else if (lua_type(L, -2) == LUA_TSTRING) {
      const char *key = lua_tostring(L, -2);
      for (i = from; i < f->count; i++)
        if (strcmp(key, f->args[i].name) == 0) break;
    }
    if (i == f->count) {
      first_unknown(c, index, from);
      unknown(c, lua_gettop(L));
    }
    take(c, i);
  }
}


/* Pushes the numbers of a shape for a function in C. */
static void push_parts (lua_State *L, const luart_argument *a, int index) {
  double v[4] = {0, 0, 0, 0};
  int i, n = 2;
  if (a->types & ARG_POINT) shape(L, index, point_names, 2, 2, 1, v);
  else if (a->types & ARG_SIZE) shape(L, index, size_names, 2, 2, 1, v);
  else {
    n = 4;
    shape(L, index, rectangle_names, 4, 4, 0, v);
  }
  for (i = 0; i < n; i++) lua_pushnumber(L, v[i]);
}


/* Leaves just the values from 'first' on in the stack, after 'base' others. */
static int only_from (lua_State *L, int base, int first) {
  int count = lua_gettop(L) - first + 1;
  lua_rotate(L, base + 1, count);
  lua_settop(L, base + count);
  while (lua_gettop(L) > base && lua_isnil(L, -1)) lua_pop(L, 1);
  return lua_gettop(L);
}


/* join({"a", "b"}): hands over the values of the list one by one. */
static int spread (call *c, int base) {
  lua_State *L = c->L;
  const luart_argument *a = &c->f->args[0];
  int first, n, i;
  if (c->given > 1) return old_call(c, base + 1);
  if (c->given == 1 && !is_plain_table(L, base + 1)) {
    check_type(c, a, base + 1);
    return lua_gettop(L);
  }
  first = lua_gettop(L) + 1;
  if (c->given == 1) {
    n = (int)lua_rawlen(L, base + 1);
    luaL_checkstack(L, n + 10, "too many values");
    lua_pushnil(L);
    while (lua_next(L, base + 1)) {
      lua_Integer key = lua_isinteger(L, -2) ? lua_tointeger(L, -2) : 0;
      if (key < 1 || key > n) {
        if (lua_type(L, -2) == LUA_TSTRING)
          lua_pushfstring(L, "the values have no names, but one is called '%s'",
                          lua_tostring(L, -2));
        else lua_pushliteral(L, "a value is missing from the list");
        return fail(c);
      }
      lua_pop(L, 1);
    }
    for (i = 1; i <= n; i++) {
      lua_rawgeti(L, base + 1, i);
      check_type(c, a, lua_gettop(L));
    }
  }
  if (lua_gettop(L) < first && !(a->flags & ARG_OPTIONAL) && a->types & ARG_OBJECT) {
    lua_pushfstring(L, "needs a list, such as %s({...})", c->f->name);
    return fail(c);
  }
  return only_from(L, base, first);
}


/*
** Replaces the values of the call in the stack by what the function expects.
** Returns how many there are.
*/
static int prepare (lua_State *L, const luart_function *f, int level) {
  call c;
  int base = f->method, i, first, j;
  c.L = L; c.f = f; c.level = level;
  c.given = lua_gettop(L) - base;
  if (base && !is_object(L, 1, NULL)) {
    const char *colon = strchr(f->name, ':');
    lua_pushfstring(L, "call it on %s %s and with a colon, as in %s(...)%s",
                    strchr("aeiou", f->name[0]) != NULL ? "an" : "a",
                    lua_pushlstring(L, f->name, (size_t)(colon - f->name)), f->name, "");
    return fail(&c);
  }
  /* f(nil) is f() */
  if (f->how != ARGS_VALUE)
    while (c.given > 0 && lua_isnil(L, -1)) { lua_pop(L, 1); c.given--; }
  luaL_checkstack(L, f->count + f->slots + 20, NULL);
  if (f->args[0].flags & ARG_VARIADIC) return spread(&c, base);
  c.values = lua_gettop(L);
  for (i = 0; i < f->count; i++) lua_pushnil(L);

  if (f->how == ARGS_VALUE) {
    if (c.given > 2 || (c.given == 2 && (f->count == 1 || !is_plain_table(L, base + 2)) &&
                        !lua_isnil(L, base + 2)))
      return old_call(&c, base + 1);
    if (c.given > 0) {
      lua_pushvalue(L, base + 1);
      if (lua_isnil(L, -1)) lua_pop(L, 1);
      else take(&c, 0);
    }
    if (c.given == 2 && !lua_isnil(L, base + 2)) take_table(&c, base + 2, 0, 1);
  }
  else {
    int list = f->how == ARGS_LIST;
    int unnamed = list ? f->count : f->args[0].flags & ARG_SUBJECT ? 1 : 0;
    if (c.given > 1) return old_call(&c, base + 1);
    if (c.given == 1) {
      if (is_plain_table(L, base + 1)) take_table(&c, base + 1, unnamed, 0);
      else if (unnamed == 0) return old_call(&c, base + 1);
      else {
        lua_pushvalue(L, base + 1);
        take(&c, 0);
      }
    }
  }

  /* only now, in their order, so that it is always the same one that is wrong */
  for (i = 0; i < f->count; i++)
    if (!lua_isnil(L, c.values + 1 + i)) check_type(&c, &f->args[i], c.values + 1 + i);

  /* the parts of an argument go together, and not with the whole */
  for (i = 0; i < f->count; i++) {
    const luart_argument *a = &f->args[i];
    int here = !lua_isnil(L, c.values + 1 + i);
    if (a->whole >= 0) {
      const luart_argument *whole = &f->args[a->whole];
      int all = !lua_isnil(L, c.values + 1 + a->whole);
      if (here && all) {
        lua_pushfstring(L, "give '%s' or '%s', not both", whole->name, a->name);
        return fail(&c);
      }
      if (here || all || a->flags & ARG_OPTIONAL) continue;
      if (whole->flags & ARG_SUBJECT) a = whole;
    }
    else if (here || a->flags & ARG_OPTIONAL) continue;
    if (f->how == ARGS_VALUE && c.given > 0 && a->types & ARG_ANY) continue;  /* nil */
    lua_pushfstring(L, "'%s' is missing", a->name);
    return fail(&c);
  }

  /* collects the parts */
  for (i = 0; i < f->count; i++) {
    int any = 0;
    if (!lua_isnil(L, c.values + 1 + i)) continue;
    for (j = i + 1; j < f->count; j++) {
      if (f->args[j].whole != i || lua_isnil(L, c.values + 1 + j)) continue;
      if (!any) lua_newtable(L);
      any = 1;
      lua_pushvalue(L, c.values + 1 + j);
      lua_setfield(L, -2, f->args[j].name);
    }
    if (any) lua_replace(L, c.values + 1 + i);
  }

  first = lua_gettop(L) + 1;
  for (i = 0; i < f->slots; i++) lua_pushnil(L);
  if (f->options >= 0) {
    lua_newtable(L);
    lua_replace(L, first + f->options);
  }
  for (i = 0; i < f->count; i++) {
    const luart_argument *a = &f->args[i];
    int value = c.values + 1 + i;
    if (lua_isnil(L, value) || a->whole >= 0) continue;
    if (a->slot < 0) {
      lua_pushvalue(L, value);
      lua_setfield(L, first + f->options, a->name);
    }
    else if (f->native && a->types & (ARG_POINT | ARG_SIZE | ARG_RECTANGLE)) {
      int top = lua_gettop(L), n;
      push_parts(L, a, value);
      for (n = lua_gettop(L) - top - 1; n >= 0; n--) lua_replace(L, first + a->slot + n);
    }
    else {
      lua_pushvalue(L, value);
      lua_replace(L, first + a->slot);
    }
  }
  return only_from(L, base, first);
}


static int script_done (lua_State *L, int status, lua_KContext context) {
  (void)status; (void)context;
  return lua_gettop(L);
}


/*
** Stands in for a function in Lua, its second upvalue; the first describes its
** arguments, if they are to be prepared. It is in C so that a tail call of it
** leaves the function of the script or module that calls in the stack, where
** modules.c looks for it. luart_script_error does not count it as a level.
*/
static int call_script (lua_State *L) {
  const luart_function *f = (const luart_function *)lua_touserdata(L, lua_upvalueindex(1));
  if (f != NULL) prepare(L, f, 1);
  luaL_checkstack(L, 1, NULL);
  lua_pushvalue(L, lua_upvalueindex(2));
  lua_insert(L, 1);
  lua_callk(L, lua_gettop(L) - 1, LUA_MULTRET, 0, script_done);
  return lua_gettop(L);
}


int luart_stands_in (lua_CFunction f) { return f == call_script; }


int luart_script_stand_in (lua_State *L) {
  luaL_checktype(L, 1, LUA_TFUNCTION);
  lua_settop(L, 1);
  lua_pushnil(L);
  lua_insert(L, 1);
  lua_pushcclosure(L, call_script, 2);
  return 1;
}


int luart_script_error (lua_State *L) {
  int level = (int)luaL_optinteger(L, 2, 1);
  lua_settop(L, 1);
  if (lua_type(L, 1) == LUA_TSTRING && level > 0) {
    where(L, level);
    lua_pushvalue(L, 1);
    lua_concat(L, 2);
  }
  return lua_error(L);
}


/* What the running function is wrapped in, or NULL. */
static const wrapped *running (lua_State *L) {
  int i = 1;
  while (!lua_isnone(L, lua_upvalueindex(i))) i++;
  return i == 1 ? NULL : (const wrapped *)luaL_testudata(L, lua_upvalueindex(i - 1), META);
}


/* Stands in for a function in C. It has that function's upvalues too, and
   calls it directly, so that its errors are at the line of the script. */
static int call_native (lua_State *L) {
  const wrapped *w = running(L);
  prepare(L, w->f, 1);
  return w->call(L);
}


int luart_argerror (lua_State *L, int arg, const char *message) {
  const wrapped *w = running(L);
  const luart_argument *a = NULL;
  int i;
  if (w == NULL) return luaL_argerror(L, arg, message);
  arg -= 1 + w->f->method;
  for (i = 0; i < w->f->count; i++) {
    const luart_argument *other = &w->f->args[i];
    if (other->slot >= 0 && other->slot <= arg && (a == NULL || other->slot >= a->slot)) a = other;
  }
  if (a == NULL) return luaL_error(L, "%s: %s", w->f->name, message);
  if (a->whole >= 0 && w->f->args[a->whole].types & ARG_POINT) a = &w->f->args[a->whole];
  if (a->types & ARG_SIZE)
    return luaL_error(L, "%s: the %s %s", w->f->name, size_names[(arg - a->slot) & 1], message);
  return luaL_error(L, strncmp(message, "must", 4) == 0 ? "%s: '%s' %s" : "%s: '%s': %s",
                    w->f->name,
                    a->types & ARG_RECTANGLE ? rectangle_names[(arg - a->slot) & 3] : a->name,
                    message);
}


void luart_name_arguments (lua_State *L, const char *owner, char mark) {
  size_t length = strlen(owner), i;
  int table = lua_gettop(L);
  luaL_checkstack(L, 20, NULL);
  for (i = 0; i < sizeof(functions) / sizeof(functions[0]); i++) {
    const luart_function *f = &functions[i];
    const char *name = f->name + length + 1;
    if (strncmp(f->name, owner, length) != 0 || f->name[length] != mark) continue;
    lua_pushstring(L, name);
    lua_rawget(L, table);
    if (lua_iscfunction(L, -1)) {
      int function = lua_gettop(L), n = 0;
      wrapped *w;
      while (lua_getupvalue(L, function, n + 1) != NULL) n++;
      w = (wrapped *)lua_newuserdatauv(L, sizeof(*w), 0);
      w->f = f;
      w->call = lua_tocfunction(L, function);
      luaL_newmetatable(L, META);
      lua_setmetatable(L, -2);
      lua_pushcclosure(L, call_native, n + 1);
    }
    else if (lua_isfunction(L, -1)) {
      lua_pushlightuserdata(L, (void *)f);
      lua_insert(L, -2);
      lua_pushcclosure(L, call_script, 2);
    }
    else {
      lua_settop(L, table);
      continue;
    }
    lua_pushstring(L, name);
    lua_insert(L, -2);
    lua_rawset(L, table);
    lua_settop(L, table);
  }
  lua_settop(L, table);
}


/* color(value): the text of a color, or nil when it cannot be one */
int luart_script_color (lua_State *L) {
  if (lua_type(L, 1) == LUA_TSTRING) lua_settop(L, 1);
  else if (!luart_push_color(L, 1)) lua_pushnil(L);
  return 1;
}


/* closest(name, ...): the key in one of the tables that is most like the
   name, to suggest it, or nil when none is */
int luart_script_closest (lua_State *L) {
  int count = lua_gettop(L), best = 3, i;
  const char *name;
  lua_pushnil(L);
  if (lua_type(L, 1) != LUA_TSTRING) return 1;
  name = lua_tostring(L, 1);
  for (i = 2; i <= count; i++) {
    lua_pushnil(L);
    while (lua_next(L, i)) {
      lua_pop(L, 1);
      if (lua_type(L, -1) == LUA_TSTRING) {
        int d = luart_close_name(name, lua_tostring(L, -1));
        /* of two alike, always the same one */
        if (d < best || (d == best && d < 3 &&
                         strcmp(lua_tostring(L, -1), lua_tostring(L, count + 1)) < 0)) {
          best = d;
          lua_pushvalue(L, -1);
          lua_replace(L, count + 1);
        }
      }
    }
  }
  return 1;
}


int luart_script_name_arguments (lua_State *L) {
  luaL_checktype(L, 1, LUA_TTABLE);
  luaL_checkstring(L, 2);
  lua_pushvalue(L, 1);
  luart_name_arguments(L, lua_tostring(L, 2), ':');
  return 0;
}

/* }====================================================== */
