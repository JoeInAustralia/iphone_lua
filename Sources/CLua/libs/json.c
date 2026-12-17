/*
** json.c
** The 'json' library: JSON encoding and decoding.
**
** Objects decode to tables marked as objects and arrays to tables marked as
** arrays (through shared metatables), so that empty ones encode back the way
** they came. JSON null decodes to the 'json.null' sentinel.
*/

#include "luart_libs.h"

#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>


#define NULL_KEY "luart.json.null"
#define ARRAY_KEY "luart.json.array"
#define OBJECT_KEY "luart.json.object"

/* Deepest nesting accepted when encoding or decoding. */
#define MAX_DEPTH 500


int luart_valid_utf8 (const char *s, size_t len) {
  const unsigned char *p = (const unsigned char *)s;
  const unsigned char *end = p + len;
  while (p < end) {
    unsigned c = *p;
    size_t n;
    unsigned cp;
    if (c < 0x80) { p++; continue; }
    else if ((c & 0xE0) == 0xC0) { n = 1; cp = c & 0x1F; }
    else if ((c & 0xF0) == 0xE0) { n = 2; cp = c & 0x0F; }
    else if ((c & 0xF8) == 0xF0) { n = 3; cp = c & 0x07; }
    else return 0;
    if ((size_t)(end - p) <= n) return 0;
    {
      size_t i;
      for (i = 1; i <= n; i++) {
        if ((p[i] & 0xC0) != 0x80) return 0;
        cp = (cp << 6) | (p[i] & 0x3F);
      }
    }
    if ((n == 1 && cp < 0x80) || (n == 2 && cp < 0x800) ||
        (n == 3 && cp < 0x10000) || cp > 0x10FFFF ||
        (cp >= 0xD800 && cp <= 0xDFFF))
      return 0;
    p += n + 1;
  }
  return 1;
}


static void push_marker (lua_State *L, const char *key) {
  lua_getfield(L, LUA_REGISTRYINDEX, key);
}


/* Is the value at 'idx' json.null? */
static int is_null (lua_State *L, int idx) {
  int result;
  push_marker(L, NULL_KEY);
  result = lua_rawequal(L, idx, -1);
  lua_pop(L, 1);
  return result;
}


/* 1 if the table at 'idx' has the metatable stored under 'key'. */
static int has_marker (lua_State *L, int idx, const char *key) {
  int result;
  if (!lua_getmetatable(L, idx)) return 0;
  push_marker(L, key);
  result = lua_rawequal(L, -1, -2);
  lua_pop(L, 2);
  return result;
}


/*
** {======================================================
** Encoding
** =======================================================
*/

/*
** Output buffer kept in a userdata at a fixed stack slot, so that the stack
** can be used freely while encoding (a luaL_Buffer cannot allow that).
*/
typedef struct strbuf {
  char *data;
  size_t len, cap;
  int slot;
} strbuf;


static void buf_init (lua_State *L, strbuf *b) {
  b->cap = 256;
  b->len = 0;
  b->data = (char *)lua_newuserdatauv(L, b->cap, 0);
  b->slot = lua_gettop(L);
}


static void buf_add (lua_State *L, strbuf *b, const char *s, size_t n) {
  if (b->cap - b->len < n) {
    size_t cap = b->cap;
    char *data;
    while (cap - b->len < n) {
      if (cap > ((size_t)-1) / 2) luaL_error(L, "text too large");
      cap *= 2;
    }
    data = (char *)lua_newuserdatauv(L, cap, 0);
    memcpy(data, b->data, b->len);
    lua_replace(L, b->slot);
    b->data = data;
    b->cap = cap;
  }
  memcpy(b->data + b->len, s, n);
  b->len += n;
}

#define B_addchar(b, c) do { char c_ = (c); buf_add(L, (b), &c_, 1); } while (0)
#define B_addstring(b, s) buf_add(L, (b), (s), strlen(s))
#define B_addlstring(b, s, n) buf_add(L, (b), (s), (n))


typedef struct encoder {
  strbuf *b;
  int visiting;         /* stack index of the table of tables being encoded */
  const char *indent;   /* NULL for compact output */
  size_t indent_len;
} encoder;


static void encode_value (lua_State *L, encoder *e, int idx, int depth);


static void newline (lua_State *L, encoder *e, int depth) {
  int i;
  if (e->indent == NULL) return;
  B_addchar(e->b, '\n');
  for (i = 0; i < depth; i++) B_addlstring(e->b, e->indent, e->indent_len);
}


static void encode_string (lua_State *L, encoder *e, const char *s,
                           size_t len) {
  static const char hex[] = "0123456789abcdef";
  size_t i;
  if (!luart_valid_utf8(s, len))
    luaL_error(L, "cannot encode a string that is not valid UTF-8");
  B_addchar(e->b, '"');
  for (i = 0; i < len; i++) {
    unsigned char c = (unsigned char)s[i];
    switch (c) {
      case '"': B_addstring(e->b, "\\\""); break;
      case '\\': B_addstring(e->b, "\\\\"); break;
      case '\b': B_addstring(e->b, "\\b"); break;
      case '\f': B_addstring(e->b, "\\f"); break;
      case '\n': B_addstring(e->b, "\\n"); break;
      case '\r': B_addstring(e->b, "\\r"); break;
      case '\t': B_addstring(e->b, "\\t"); break;
      default:
        if (c < 0x20 || c == 0x7F) {
          char u[7] = {'\\', 'u', '0', '0', hex[c >> 4], hex[c & 15], 0};
          B_addstring(e->b, u);
        }
        else B_addchar(e->b, (char)c);
    }
  }
  B_addchar(e->b, '"');
}


static void encode_number (lua_State *L, encoder *e, int idx) {
  char buf[64];
  if (lua_isinteger(L, idx)) {
    snprintf(buf, sizeof(buf), LUA_INTEGER_FMT, (LUAI_UACINT)lua_tointeger(L, idx));
  }
  else {
    lua_Number n = lua_tonumber(L, idx);
    if (isnan(n) || isinf(n))
      luaL_error(L, "cannot encode %s", isnan(n) ? "nan" : "infinity");
    snprintf(buf, sizeof(buf), "%.15g", (double)n);
    if (strtod(buf, NULL) != (double)n)
      snprintf(buf, sizeof(buf), "%.17g", (double)n);
    if (strpbrk(buf, ".eEn") == NULL)   /* keep it a float */
      strcat(buf, ".0");
    {
      char *comma = strchr(buf, ',');   /* locales with a decimal comma */
      if (comma != NULL) *comma = '.';
    }
  }
  B_addstring(e->b, buf);
}


/* Sorts keys: strings in byte order. */
static int key_less (const void *a, const void *b) {
  const char *const *x = (const char *const *)a;
  const char *const *y = (const char *const *)b;
  return strcmp(*x, *y);
}


/*
** Is the table at 'idx' a sequence 1..n with no other keys? Returns n,
** or -1 if it is not. Empty tables return 0.
*/
static lua_Integer sequence_length (lua_State *L, int idx) {
  lua_Integer count = 0, max = 0;
  lua_pushnil(L);
  while (lua_next(L, idx)) {
    lua_pop(L, 1);
    if (lua_type(L, -1) == LUA_TNUMBER && lua_isinteger(L, -1)) {
      lua_Integer k = lua_tointeger(L, -1);
      if (k < 1) { lua_pop(L, 1); return -1; }
      if (k > max) max = k;
      count++;
    }
    else { lua_pop(L, 1); return -1; }
  }
  return count == max ? max : -1;
}


static void encode_array (lua_State *L, encoder *e, int idx, lua_Integer n,
                          int depth) {
  lua_Integer i;
  B_addchar(e->b, '[');
  for (i = 1; i <= n; i++) {
    if (i > 1) B_addchar(e->b, ',');
    newline(L, e, depth + 1);
    lua_rawgeti(L, idx, i);
    encode_value(L, e, lua_gettop(L), depth + 1);
    lua_pop(L, 1);
  }
  if (n > 0) newline(L, e, depth);
  B_addchar(e->b, ']');
}


static void encode_object (lua_State *L, encoder *e, int idx, int depth) {
  int keys, n = 0, i;
  const char **names;
  /* Collect the keys as strings in a new table, to sort them. */
  lua_newtable(L);
  keys = lua_gettop(L);
  lua_pushnil(L);
  while (lua_next(L, idx)) {
    lua_pop(L, 1);
    if (lua_type(L, -1) == LUA_TSTRING) {
      lua_pushvalue(L, -1);
    }
    else if (lua_type(L, -1) == LUA_TNUMBER && lua_isinteger(L, -1)) {
      lua_pushfstring(L, "%I", (LUAI_UACINT)lua_tointeger(L, -1));
    }
    else {
      luaL_error(L, "cannot encode a table with %s keys",
                 luaL_typename(L, -1));
    }
    lua_pushvalue(L, -2);
    lua_rawset(L, keys);          /* keys[name] = original key */
    n++;
  }
  names = (const char **)lua_newuserdatauv(L, sizeof(char *) * (size_t)(n + 1), 0);
  i = 0;
  lua_pushnil(L);
  while (lua_next(L, keys)) {
    lua_pop(L, 1);
    names[i++] = lua_tostring(L, -1);   /* anchored by 'keys' */
  }
  qsort(names, (size_t)n, sizeof(char *), key_less);
  B_addchar(e->b, '{');
  for (i = 0; i < n; i++) {
    if (i > 0) B_addchar(e->b, ',');
    newline(L, e, depth + 1);
    encode_string(L, e, names[i], strlen(names[i]));
    B_addchar(e->b, ':');
    if (e->indent != NULL) B_addchar(e->b, ' ');
    lua_getfield(L, keys, names[i]);   /* original key */
    lua_gettable(L, idx);
    encode_value(L, e, lua_gettop(L), depth + 1);
    lua_pop(L, 1);
  }
  if (n > 0) newline(L, e, depth);
  B_addchar(e->b, '}');
  lua_pop(L, 2);  /* names, keys */
}


static void encode_table (lua_State *L, encoder *e, int idx, int depth) {
  lua_Integer n;
  if (depth >= MAX_DEPTH)
    luaL_error(L, "cannot encode tables nested more than %d deep", MAX_DEPTH);
  luaL_checkstack(L, 8, "too deeply nested");
  lua_pushvalue(L, idx);
  if (lua_rawget(L, e->visiting) != LUA_TNIL)
    luaL_error(L, "cannot encode a table that contains itself");
  lua_pop(L, 1);
  lua_pushvalue(L, idx);
  lua_pushboolean(L, 1);
  lua_rawset(L, e->visiting);
  if (has_marker(L, idx, ARRAY_KEY))
    encode_array(L, e, idx, (lua_Integer)lua_rawlen(L, idx), depth);
  else if (has_marker(L, idx, OBJECT_KEY))
    encode_object(L, e, idx, depth);
  else if ((n = sequence_length(L, idx)) > 0)
    encode_array(L, e, idx, n, depth);
  else
    encode_object(L, e, idx, depth);
  lua_pushvalue(L, idx);
  lua_pushnil(L);
  lua_rawset(L, e->visiting);
}


static void encode_value (lua_State *L, encoder *e, int idx, int depth) {
  switch (lua_type(L, idx)) {
    case LUA_TNIL:
      B_addstring(e->b, "null");
      break;
    case LUA_TBOOLEAN:
      B_addstring(e->b, lua_toboolean(L, idx) ? "true" : "false");
      break;
    case LUA_TNUMBER:
      encode_number(L, e, idx);
      break;
    case LUA_TSTRING: {
      size_t len;
      const char *s = lua_tolstring(L, idx, &len);
      encode_string(L, e, s, len);
      break;
    }
    case LUA_TTABLE:
      if (is_null(L, idx)) B_addstring(e->b, "null");
      else encode_table(L, e, idx, depth);
      break;
    default:
      luaL_error(L, "cannot encode a %s", luaL_typename(L, idx));
  }
}


int luart_json_encode (lua_State *L) {
  strbuf b;
  encoder e;
  luaL_checkany(L, 1);
  e.indent = NULL;
  e.indent_len = 0;
  lua_settop(L, 2);
  if (!lua_isnil(L, 2)) {
    luaL_checktype(L, 2, LUA_TTABLE);
    lua_getfield(L, 2, "indent");
    if (lua_type(L, -1) == LUA_TNUMBER) {
      lua_Integer n = luaL_checkinteger(L, -1);
      luaL_argcheck(L, n >= 0 && n <= 16, 2, "indent must be 0 to 16 spaces");
      lua_pushlstring(L, "                ", (size_t)n);
      lua_replace(L, -2);
    }
    else if (lua_type(L, -1) == LUA_TBOOLEAN && lua_toboolean(L, -1)) {
      lua_pushliteral(L, "  ");
      lua_replace(L, -2);
    }
    if (lua_type(L, -1) == LUA_TSTRING)
      e.indent = lua_tolstring(L, -1, &e.indent_len);
    else if (!lua_isnil(L, -1) && !lua_isboolean(L, -1))
      luaL_argerror(L, 2, "indent must be a number, string or boolean");
  }
  lua_newtable(L);
  e.visiting = lua_gettop(L);
  buf_init(L, &b);
  e.b = &b;
  encode_value(L, &e, 1, 0);
  lua_pushlstring(L, b.data, b.len);
  return 1;
}

#undef B_addchar
#undef B_addstring
#undef B_addlstring

/* }====================================================== */


/*
** {======================================================
** Decoding
** =======================================================
*/

typedef struct decoder {
  const char *start;
  const char *p;
  const char *end;
} decoder;


static int decode_error (lua_State *L, decoder *d, const char *what) {
  int line = 1, column = 1;
  const char *q;
  for (q = d->start; q < d->p; q++) {
    if (*q == '\n') { line++; column = 1; }
    else if ((*q & 0xC0) != 0x80) column++;
  }
  if (d->p >= d->end)
    return luaL_error(L, "%s at the end of the text", what);
  if ((unsigned char)*d->p >= 0x20 && (unsigned char)*d->p < 0x7F)
    return luaL_error(L, "%s at line %d, column %d (near '%c')", what,
                      line, column, *d->p);
  return luaL_error(L, "%s at line %d, column %d", what, line, column);
}


static void skip_space (decoder *d) {
  while (d->p < d->end &&
         (*d->p == ' ' || *d->p == '\t' || *d->p == '\n' || *d->p == '\r'))
    d->p++;
}


static void decode_value (lua_State *L, decoder *d, int depth);


static int hex_digit (char c) {
  if (c >= '0' && c <= '9') return c - '0';
  if (c >= 'a' && c <= 'f') return c - 'a' + 10;
  if (c >= 'A' && c <= 'F') return c - 'A' + 10;
  return -1;
}


static unsigned read_hex4 (lua_State *L, decoder *d) {
  unsigned v = 0;
  int i;
  if (d->end - d->p < 4) decode_error(L, d, "incomplete \\u escape");
  for (i = 0; i < 4; i++) {
    int h = hex_digit(d->p[i]);
    if (h < 0) decode_error(L, d, "bad \\u escape");
    v = (v << 4) | (unsigned)h;
  }
  d->p += 4;
  return v;
}


static void add_utf8 (luaL_Buffer *b, unsigned cp) {
  char buf[4];
  int n;
  if (cp < 0x80) { buf[0] = (char)cp; n = 1; }
  else if (cp < 0x800) {
    buf[0] = (char)(0xC0 | (cp >> 6));
    buf[1] = (char)(0x80 | (cp & 0x3F)); n = 2;
  }
  else if (cp < 0x10000) {
    buf[0] = (char)(0xE0 | (cp >> 12));
    buf[1] = (char)(0x80 | ((cp >> 6) & 0x3F));
    buf[2] = (char)(0x80 | (cp & 0x3F)); n = 3;
  }
  else {
    buf[0] = (char)(0xF0 | (cp >> 18));
    buf[1] = (char)(0x80 | ((cp >> 12) & 0x3F));
    buf[2] = (char)(0x80 | ((cp >> 6) & 0x3F));
    buf[3] = (char)(0x80 | (cp & 0x3F)); n = 4;
  }
  luaL_addlstring(b, buf, (size_t)n);
}


static void decode_string (lua_State *L, decoder *d) {
  luaL_Buffer b;
  d->p++;  /* opening quote */
  luaL_buffinit(L, &b);
  for (;;) {
    const char *run = d->p;
    while (d->p < d->end && *d->p != '"' && *d->p != '\\' &&
           (unsigned char)*d->p >= 0x20)
      d->p++;
    luaL_addlstring(&b, run, (size_t)(d->p - run));
    if (d->p >= d->end) decode_error(L, d, "unfinished string");
    if (*d->p == '"') { d->p++; break; }
    if (*d->p != '\\') decode_error(L, d, "control character in string");
    d->p++;
    if (d->p >= d->end) decode_error(L, d, "unfinished string");
    switch (*d->p++) {
      case '"': luaL_addchar(&b, '"'); break;
      case '\\': luaL_addchar(&b, '\\'); break;
      case '/': luaL_addchar(&b, '/'); break;
      case 'b': luaL_addchar(&b, '\b'); break;
      case 'f': luaL_addchar(&b, '\f'); break;
      case 'n': luaL_addchar(&b, '\n'); break;
      case 'r': luaL_addchar(&b, '\r'); break;
      case 't': luaL_addchar(&b, '\t'); break;
      case 'u': {
        unsigned cp = read_hex4(L, d);
        if (cp >= 0xD800 && cp <= 0xDBFF && d->end - d->p >= 6 &&
            d->p[0] == '\\' && d->p[1] == 'u') {
          const char *save = d->p;
          unsigned lo;
          d->p += 2;
          lo = read_hex4(L, d);
          if (lo >= 0xDC00 && lo <= 0xDFFF)
            cp = 0x10000 + ((cp - 0xD800) << 10) + (lo - 0xDC00);
          else d->p = save;
        }
        if (cp >= 0xD800 && cp <= 0xDFFF) cp = 0xFFFD;  /* lone surrogate */
        add_utf8(&b, cp);
        break;
      }
      default:
        d->p--;
        decode_error(L, d, "bad escape in string");
    }
  }
  luaL_pushresult(&b);
}


static void decode_number (lua_State *L, decoder *d) {
  const char *s = d->p;
  char buf[128];
  size_t len;
  if (d->p < d->end && *d->p == '-') d->p++;
  if (d->p < d->end && *d->p == '0') d->p++;
  else if (d->p < d->end && *d->p >= '1' && *d->p <= '9')
    while (d->p < d->end && *d->p >= '0' && *d->p <= '9') d->p++;
  else decode_error(L, d, "bad number");
  if (d->p < d->end && *d->p == '.') {
    d->p++;
    if (!(d->p < d->end && *d->p >= '0' && *d->p <= '9'))
      decode_error(L, d, "bad number");
    while (d->p < d->end && *d->p >= '0' && *d->p <= '9') d->p++;
  }
  if (d->p < d->end && (*d->p == 'e' || *d->p == 'E')) {
    d->p++;
    if (d->p < d->end && (*d->p == '+' || *d->p == '-')) d->p++;
    if (!(d->p < d->end && *d->p >= '0' && *d->p <= '9'))
      decode_error(L, d, "bad number");
    while (d->p < d->end && *d->p >= '0' && *d->p <= '9') d->p++;
  }
  len = (size_t)(d->p - s);
  if (len >= sizeof(buf)) {
    d->p = s;
    decode_error(L, d, "number too long");
  }
  memcpy(buf, s, len);
  buf[len] = '\0';
  if (lua_stringtonumber(L, buf) == 0) {
    d->p = s;
    decode_error(L, d, "bad number");
  }
}


static int match_word (decoder *d, const char *word) {
  size_t n = strlen(word);
  if ((size_t)(d->end - d->p) >= n && memcmp(d->p, word, n) == 0) {
    d->p += n;
    return 1;
  }
  return 0;
}


static void decode_array (lua_State *L, decoder *d, int depth) {
  lua_Integer i = 0;
  d->p++;
  lua_newtable(L);
  push_marker(L, ARRAY_KEY);
  lua_setmetatable(L, -2);
  skip_space(d);
  if (d->p < d->end && *d->p == ']') { d->p++; return; }
  for (;;) {
    decode_value(L, d, depth + 1);
    lua_rawseti(L, -2, ++i);
    skip_space(d);
    if (d->p < d->end && *d->p == ',') { d->p++; continue; }
    if (d->p < d->end && *d->p == ']') { d->p++; return; }
    decode_error(L, d, "expected ',' or ']'");
  }
}


static void decode_object (lua_State *L, decoder *d, int depth) {
  d->p++;
  lua_newtable(L);
  push_marker(L, OBJECT_KEY);
  lua_setmetatable(L, -2);
  skip_space(d);
  if (d->p < d->end && *d->p == '}') { d->p++; return; }
  for (;;) {
    skip_space(d);
    if (!(d->p < d->end && *d->p == '"')) decode_error(L, d, "expected a key");
    decode_string(L, d);
    skip_space(d);
    if (!(d->p < d->end && *d->p == ':')) decode_error(L, d, "expected ':'");
    d->p++;
    decode_value(L, d, depth + 1);
    lua_rawset(L, -3);
    skip_space(d);
    if (d->p < d->end && *d->p == ',') { d->p++; continue; }
    if (d->p < d->end && *d->p == '}') { d->p++; return; }
    decode_error(L, d, "expected ',' or '}'");
  }
}


static void decode_value (lua_State *L, decoder *d, int depth) {
  if (depth >= MAX_DEPTH) decode_error(L, d, "too deeply nested");
  luaL_checkstack(L, 4, "too deeply nested");
  skip_space(d);
  if (d->p >= d->end) decode_error(L, d, "expected a value");
  switch (*d->p) {
    case '{': decode_object(L, d, depth); return;
    case '[': decode_array(L, d, depth); return;
    case '"': decode_string(L, d); return;
    case 't': if (match_word(d, "true")) { lua_pushboolean(L, 1); return; } break;
    case 'f': if (match_word(d, "false")) { lua_pushboolean(L, 0); return; } break;
    case 'n': if (match_word(d, "null")) { push_marker(L, NULL_KEY); return; } break;
    default:
      if (*d->p == '-' || (*d->p >= '0' && *d->p <= '9')) {
        decode_number(L, d);
        return;
      }
  }
  decode_error(L, d, "unexpected character");
}


int luart_json_decode (lua_State *L) {
  size_t len;
  const char *s = luaL_checklstring(L, 1, &len);
  decoder d;
  d.start = d.p = s;
  d.end = s + len;
  if (len >= 3 && memcmp(s, "\xEF\xBB\xBF", 3) == 0) d.p += 3;  /* BOM */
  decode_value(L, &d, 0);
  skip_space(&d);
  if (d.p < d.end) decode_error(L, &d, "unexpected text after the value");
  return 1;
}

/* }====================================================== */


/*
** {======================================================
** Library functions
** =======================================================
*/

static int json_encode (lua_State *L) {
  lua_settop(L, 2);
  return luart_json_encode(L);
}


/* Returns nil and a message for malformed text instead of raising. */
static int json_decode (lua_State *L) {
  int status;
  luaL_checkstring(L, 1);
  lua_settop(L, 1);
  lua_pushcfunction(L, luart_json_decode);
  lua_insert(L, 1);
  status = lua_pcall(L, 1, 1, 0);
  if (status == LUA_OK) return 1;
  if (status != LUA_ERRRUN) return lua_error(L);  /* memory errors */
  lua_pushnil(L);
  lua_insert(L, -2);
  return 2;
}


static int json_mark (lua_State *L, const char *key) {
  if (lua_isnoneornil(L, 1)) {
    lua_settop(L, 0);
    lua_newtable(L);
  }
  luaL_checktype(L, 1, LUA_TTABLE);
  lua_settop(L, 1);
  push_marker(L, key);
  lua_setmetatable(L, 1);
  return 1;
}

static int json_array (lua_State *L) { return json_mark(L, ARRAY_KEY); }
static int json_object (lua_State *L) { return json_mark(L, OBJECT_KEY); }


static int null_tostring (lua_State *L) {
  lua_pushliteral(L, "null");
  return 1;
}


static int null_newindex (lua_State *L) {
  return luaL_error(L, "json.null cannot be changed");
}


static void create_marker (lua_State *L, const char *key, const char *name) {
  lua_newtable(L);
  lua_pushstring(L, name);
  lua_setfield(L, -2, "__name");
  lua_setfield(L, LUA_REGISTRYINDEX, key);
}


int luart_open_json (lua_State *L) {
  static const luaL_Reg funcs[] = {
    {"encode", json_encode},
    {"decode", json_decode},
    {"array", json_array},
    {"object", json_object},
    {NULL, NULL}
  };
  create_marker(L, ARRAY_KEY, "json.array");
  create_marker(L, OBJECT_KEY, "json.object");
  /* json.null: an empty, unchangeable table that prints as "null" */
  lua_newtable(L);
  lua_newtable(L);
  lua_pushcfunction(L, null_tostring);
  lua_setfield(L, -2, "__tostring");
  lua_pushcfunction(L, null_newindex);
  lua_setfield(L, -2, "__newindex");
  lua_pushliteral(L, "json.null");
  lua_setfield(L, -2, "__name");
  lua_pushboolean(L, 0);
  lua_setfield(L, -2, "__metatable");
  lua_setmetatable(L, -2);
  lua_setfield(L, LUA_REGISTRYINDEX, NULL_KEY);
  luaL_newlib(L, funcs);
  push_marker(L, NULL_KEY);
  lua_setfield(L, -2, "null");
  return 1;
}

/* }====================================================== */
