/*
** graphics.c
** The 'graphics' library: drawing on a canvas that fills the screen, and
** into images and PDF documents in memory.
**
** Drawing functions append compact commands to a buffer, which goes to the
** app (through luart_set_host) in one piece when it is needed: at the end
** of an execution, when the target changes, before pixels are read. The
** app replays the commands into a bitmap. Commands are described where
** they are written, and read by GraphicsCommand.swift.
**
** This file holds everything that draws. Showing the canvas and handling
** its events is Lua (graphics.lua, compiled in as graphics_script.h).
*/

#define _POSIX_C_SOURCE 200809L

#include "luart_libs.h"
#include "graphics_script.h"

#include <errno.h>
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

/* Scripts give angles in degrees, clockwise; the app gets radians. */
#define RADIANS (3.14159265358979323846 / 180)

#define IMAGE_META "graphics.image"
#define GUARD_META "graphics.target"

/* The canvas's id; images and documents count up from it. */
#define CANVAS 1

/* Commands are sent early when they take more than this. */
#define FLUSH_SIZE (1024 * 1024)

/* 'graphics.push' may be nested this deep. */
#define MAX_DEPTH 200

/* The longest side of an image, in pixels. */
#define MAX_SIDE 16384


/* Commands. */
enum {
  OP_CLEAR = 1, OP_LINE, OP_POLY, OP_RECT, OP_ELLIPSE, OP_ARC, OP_TEXT,
  OP_IMAGE,
  OP_SET_COLOR = 20, OP_SET_LINE_WIDTH, OP_SET_CAP, OP_SET_JOIN, OP_SET_DASH,
  OP_SET_ALPHA, OP_SET_BLEND, OP_SET_FONT, OP_SET_ALIGN, OP_SET_SMOOTHING,
  OP_SAVE = 40, OP_RESTORE, OP_RESET, OP_RESET_ALL, OP_TRANSLATE, OP_ROTATE,
  OP_SCALE, OP_CLIP, OP_PAGE
};

/* Flags of the shape commands. */
#define HAS_COLOR 1   /* a color follows; otherwise the current one */
#define HAS_WIDTH 2    /* a line width follows; otherwise the current one */
#define OUTLINE 4      /* drawn as a line, not filled */
#define CLOSED 8       /* polygon or sector, not polyline or arc */


/* The library's state, shared by its functions as an upvalue. */
typedef struct gfx {
  unsigned char *buf;       /* commands for 'target' */
  size_t len, cap;
  int sending;              /* 'buf' is with the app */
  int target;               /* 0 when there is nothing to draw on */
  int depth;                /* graphics.push calls without a pop */
  double width, height;     /* of the target */
  double scale;
  uint32_t background;      /* what graphics.clear() clears to */
  int next_id;
  int canvas_open;
  int canvas_changed;       /* the app shows an older picture */
  double canvas_width, canvas_height, canvas_scale;
  uint32_t canvas_background;
  double shown_at;
  int32_t *released;        /* images collected since the last request */
  size_t nreleased, released_cap;
} gfx;


typedef struct image {
  gfx *g;                   /* kept alive by the first user value */
  int id;                   /* 0 once released */
  int pdf;
  int pixel_width, pixel_height;
  double width, height, scale;
  int drawing;              /* it is a target now */
  /* a copy of the pixels, in the second user value */
  unsigned char *pixels;
  int pixels_changed;
} image;


static gfx *getgfx (lua_State *L) {
  return (gfx *)lua_touserdata(L, lua_upvalueindex(1));
}


static double now (void) {
  struct timespec ts;
  clock_gettime(CLOCK_MONOTONIC, &ts);
  return (double)ts.tv_sec + (double)ts.tv_nsec * 1e-9;
}


/*
** {======================================================
** Requests to the app
** =======================================================
*/

/* Starts a request table, left on the stack. */
static void request (lua_State *L, const char *call, int id) {
  lua_createtable(L, 0, 8);
  lua_pushliteral(L, "graphics");
  lua_setfield(L, -2, "service");
  lua_pushstring(L, call);
  lua_setfield(L, -2, "call");
  lua_pushinteger(L, id);
  lua_setfield(L, -2, "id");
}


static void field (lua_State *L, const char *name, double value) {
  lua_pushnumber(L, value);
  lua_setfield(L, -2, name);
}


/* Sends the request and leaves value and bytes. Failures raise errors: they
   can come long after the drawing that they are about, which has nothing to
   return. */
static void ask (lua_State *L, const char *payload, size_t length) {
  if (!luart_host_request(L, payload, length))
    luaL_error(L, "%s", lua_tostring(L, -2));
}


/* Called with the state, the request and the number of bytes. */
static int send_commands (lua_State *L) {
  gfx *g = (gfx *)lua_touserdata(L, 1);
  size_t len = (size_t)lua_tointeger(L, 3);
  lua_settop(L, 2);
  ask(L, (const char *)g->buf, len);
  return 0;
}


/*
** Sends the 'len' bytes of commands in the buffer to 'target'. The buffer
** must not change meanwhile, even if a finalizer draws, and is free again
** whatever happens: the script may be stopped while it waits.
*/
static void send_buffer (lua_State *L, gfx *g, int target, size_t len) {
  int status;
  luaL_checkstack(L, 12, NULL);
  lua_pushcfunction(L, send_commands);
  lua_pushlightuserdata(L, g);
  request(L, "draw", target);
  lua_pushinteger(L, (lua_Integer)len);
  g->len = 0;
  g->sending = 1;
  status = lua_pcall(L, 3, 0, 0);
  g->sending = 0;
  if (status != LUA_OK) lua_error(L);
}


/* Sends the commands collected so far. */
static void flush (lua_State *L, gfx *g) {
  if (g->len > 0) {
    if (g->target == CANVAS) g->canvas_changed = 1;
    send_buffer(L, g, g->target, g->len);
  }
}


/* Tells the app which images are gone. The commands that used them have to
   go first. */
static void release (lua_State *L, gfx *g) {
  flush(L, g);
  if (g->nreleased > 0) {
    size_t n = g->nreleased;
    int32_t *ids = (int32_t *)lua_newuserdatauv(L, n * sizeof(int32_t), 0);
    n = g->nreleased < n ? g->nreleased : n;
    memcpy(ids, g->released, n * sizeof(int32_t));
    /* the allocation may have collected (and added) more */
    memmove(g->released, g->released + n, (g->nreleased - n) * sizeof(int32_t));
    g->nreleased -= n;
    request(L, "release", 0);
    ask(L, (const char *)ids, n * sizeof(int32_t));
    lua_pop(L, 3);
  }
}

/* }====================================================== */


/*
** {======================================================
** Writing commands
** =======================================================
*/

static unsigned char *reserve (lua_State *L, gfx *g, size_t size) {
  unsigned char *p;
  if (g->target == 0)
    luaL_error(L, "there is no canvas to draw on: call graphics.show first, "
                  "or draw into an image with image:draw");
  if (g->sending) luaL_error(L, "cannot draw while drawing is being sent");
  if (g->len > 0 && g->len + size > FLUSH_SIZE) flush(L, g);
  if (g->len + size > g->cap) {
    size_t cap = g->cap > 0 ? g->cap : 4096;
    while (cap < g->len + size) cap *= 2;
    p = (unsigned char *)realloc(g->buf, cap);
    if (p == NULL) luaL_error(L, "not enough memory");
    g->buf = p;
    g->cap = cap;
  }
  p = g->buf + g->len;
  g->len += size;
  return p;
}


static unsigned char *put8 (unsigned char *p, int v) {
  *p = (unsigned char)v;
  return p + 1;
}

static unsigned char *put32 (unsigned char *p, uint32_t v) {
  memcpy(p, &v, sizeof(v));
  return p + sizeof(v);
}

static unsigned char *putd (unsigned char *p, double v) {
  memcpy(p, &v, sizeof(v));
  return p + sizeof(v);
}


/* A command with only numbers. */
static void simple (lua_State *L, gfx *g, int op, const double *v, int n) {
  unsigned char *p = reserve(L, g, 1 + (size_t)n * sizeof(double));
  int i;
  p = put8(p, op);
  for (i = 0; i < n; i++) p = putd(p, v[i]);
}

/* A command with one small number. */
static void small (lua_State *L, gfx *g, int op, int v) {
  unsigned char *p = reserve(L, g, 2);
  put8(put8(p, op), v);
}

/* }====================================================== */


/*
** {======================================================
** Arguments
** =======================================================
*/

static double number (lua_State *L, int arg) {
  double v = luaL_checknumber(L, arg);
  if (!isfinite(v))
    luaL_argerror(L, arg, isnan(v) ? "the number is nan" : "the number is infinite");
  return v;
}


static double size_arg (lua_State *L, int arg) {
  double v = number(L, arg);
  luaL_argcheck(L, v >= 0, arg, "must not be negative");
  return v;
}


static void numbers (lua_State *L, int first, double *v, int n) {
  int i;
  for (i = 0; i < n; i++) v[i] = number(L, first + i);
}


/* Colors are 0xRRGGBBAA. */
static const struct { const char *name; uint32_t value; } colors[] = {
  {"red", 0xFF3B30FF}, {"orange", 0xFF9500FF}, {"yellow", 0xFFCC00FF},
  {"green", 0x34C759FF}, {"mint", 0x00C7BEFF}, {"teal", 0x30B0C7FF},
  {"cyan", 0x32ADE6FF}, {"blue", 0x007AFFFF}, {"indigo", 0x5856D6FF},
  {"purple", 0xAF52DEFF}, {"pink", 0xFF2D55FF}, {"brown", 0xA2845EFF},
  {"white", 0xFFFFFFFF}, {"gray", 0x8E8E93FF},
  {"black", 0x000000FF}, {"clear", 0x00000000},
};


static int parse_color (const char *s, uint32_t *out) {
  size_t i, n;
  uint32_t v = 0;
  if (s[0] != '#') {
    for (i = 0; i < sizeof(colors) / sizeof(colors[0]); i++) {
      if (strcmp(s, colors[i].name) == 0) {
        *out = colors[i].value;
        return 1;
      }
    }
    return 0;
  }
  n = strlen(++s);
  if (n != 3 && n != 4 && n != 6 && n != 8) return 0;
  for (i = 0; i < n; i++) {
    int c = (unsigned char)s[i], d;
    if (c >= '0' && c <= '9') d = c - '0';
    else if (c >= 'a' && c <= 'f') d = c - 'a' + 10;
    else if (c >= 'A' && c <= 'F') d = c - 'A' + 10;
    else return 0;
    v = (v << 4) | (uint32_t)d;
    if (n <= 4) v = (v << 4) | (uint32_t)d;
  }
  if (n == 3 || n == 6) v = (v << 8) | 0xFF;
  *out = v;
  return 1;
}


static uint32_t color_arg (lua_State *L, int arg) {
  uint32_t c = 0;
  const char *s = luaL_checkstring(L, arg);
  if (!parse_color(s, &c))
    luaL_argerror(L, arg, lua_pushfstring(L,
      "'%s' is not a color: use a name such as 'red', a hex color such as "
      "'#FF8800', or {255, 136, 0}", s));
  return c;
}


/*
** The options at the end of every shape: a color at 'arg' and a line width
** after it. Closed shapes are outlined when they have a line width and
** filled otherwise.
*/
typedef struct paint {
  int flags;
  uint32_t color;
  double width;
} paint;

#define PAINT_SIZE (1 + 4 + 8)

static void paint_args (lua_State *L, int arg, paint *p) {
  p->flags = 0;
  if (!lua_isnoneornil(L, arg)) {
    p->color = color_arg(L, arg);
    p->flags |= HAS_COLOR;
  }
  if (!lua_isnoneornil(L, arg + 1)) {
    p->width = size_arg(L, arg + 1);
    p->flags |= HAS_WIDTH | OUTLINE;
  }
}


/* Starts a shape with room for 'extra' more bytes. */
static unsigned char *shape (lua_State *L, gfx *g, int op, const paint *s,
                             size_t extra) {
  size_t size = 2 + extra + ((s->flags & HAS_COLOR) ? 4 : 0) +
                ((s->flags & HAS_WIDTH) ? 8 : 0);
  unsigned char *p = reserve(L, g, size);
  p = put8(put8(p, op), s->flags);
  if (s->flags & HAS_COLOR) p = put32(p, s->color);
  if (s->flags & HAS_WIDTH) p = putd(p, s->width);
  return p;
}


/* A shape whose geometry is 'n' numbers. */
static int number_shape (lua_State *L, gfx *g, int op, const paint *s,
                         const double *v, int n) {
  unsigned char *p = shape(L, g, op, s, (size_t)n * sizeof(double));
  int i;
  for (i = 0; i < n; i++) p = putd(p, v[i]);
  return 0;
}


static int option (lua_State *L, int arg, const char *def,
                   const char *const names[]) {
  return luaL_checkoption(L, arg, def, names);
}

/* }====================================================== */


/*
** {======================================================
** Shapes
** =======================================================
*/

/* clear([color]) */
static int g_clear (lua_State *L) {
  gfx *g = getgfx(L);
  uint32_t c = lua_isnoneornil(L, 1) ? g->background : color_arg(L, 1);
  unsigned char *p = reserve(L, g, 5);
  put32(put8(p, OP_CLEAR), c);
  return 0;
}


/* line(x1, y1, x2, y2 [, color [, width]]) */
static int g_line (lua_State *L) {
  double v[4];
  paint s;
  numbers(L, 1, v, 4);
  paint_args(L, 5, &s);
  s.flags |= OUTLINE;
  return number_shape(L, getgfx(L), OP_LINE, &s, v, 4);
}


/*
** Reads a list of points: {{x, y}, {x = 1, y = 2}, ...}.
** Leaves a buffer with the coordinates on the stack.
*/
static double *points_arg (lua_State *L, int arg, int least, size_t *count) {
  lua_Integer n, i;
  double *v;
  luaL_checktype(L, arg, LUA_TTABLE);
  n = luaL_len(L, arg);
  if (n < least)
    luaL_argerror(L, arg, lua_pushfstring(L, "at least %d points expected", least));
  if (n > 10000000) luaL_argerror(L, arg, "too many points");
  v = (double *)lua_newuserdatauv(L, (size_t)n * 2 * sizeof(double), 0);
  for (i = 0; i < n; i++) {
    int k;
    if (lua_geti(L, arg, i + 1) != LUA_TTABLE)
      luaL_argerror(L, arg, lua_pushfstring(L, "point %I must be a table such as {10, 20}",
                                            (LUAI_UACINT)(i + 1)));
    for (k = 0; k < 2; k++) {
      int ok;
      if (lua_geti(L, -1, k + 1) == LUA_TNIL) {
        lua_pop(L, 1);
        lua_getfield(L, -1, k ? "y" : "x");
      }
      v[i * 2 + k] = lua_tonumberx(L, -1, &ok);
      if (!ok || !isfinite(v[i * 2 + k]))
        luaL_argerror(L, arg, lua_pushfstring(L, "point %I has %s that is not a number",
                                              (LUAI_UACINT)(i + 1), k ? "a y" : "an x"));
      lua_pop(L, 1);
    }
    lua_pop(L, 1);
  }
  *count = (size_t)n;
  return v;
}


static int poly (lua_State *L, int closed) {
  gfx *g = getgfx(L);
  size_t n, i;
  paint s;
  double *v;
  unsigned char *p;
  paint_args(L, 2, &s);
  s.flags |= closed ? CLOSED : OUTLINE;
  v = points_arg(L, 1, closed ? 3 : 2, &n);
  p = shape(L, g, OP_POLY, &s, 4 + n * 2 * sizeof(double));
  p = put32(p, (uint32_t)n);
  for (i = 0; i < n * 2; i++) p = putd(p, v[i]);
  return 0;
}

/* polyline(points [, color [, width]]) */
static int g_polyline (lua_State *L) { return poly(L, 0); }

/* polygon(points [, color [, line_width]]) */
static int g_polygon (lua_State *L) { return poly(L, 1); }


/* rect(x, y, width, height [, color [, line_width]]) */
static int g_rect (lua_State *L) {
  double v[5];
  paint s;
  numbers(L, 1, v, 4);
  v[4] = 0;
  paint_args(L, 5, &s);
  return number_shape(L, getgfx(L), OP_RECT, &s, v, 5);
}


/* rounded_rect(x, y, width, height, radius [, color [, line_width]]) */
static int g_rounded_rect (lua_State *L) {
  double v[5];
  paint s;
  numbers(L, 1, v, 4);
  v[4] = size_arg(L, 5);
  paint_args(L, 6, &s);
  return number_shape(L, getgfx(L), OP_RECT, &s, v, 5);
}


/* circle(x, y, radius [, color [, line_width]]) */
static int g_circle (lua_State *L) {
  double v[4];
  paint s;
  numbers(L, 1, v, 2);
  v[2] = v[3] = size_arg(L, 3);
  paint_args(L, 4, &s);
  return number_shape(L, getgfx(L), OP_ELLIPSE, &s, v, 4);
}


/* ellipse(x, y, radius_x, radius_y [, color [, line_width]]) */
static int g_ellipse (lua_State *L) {
  double v[4];
  paint s;
  numbers(L, 1, v, 2);
  v[2] = size_arg(L, 3);
  v[3] = size_arg(L, 4);
  paint_args(L, 5, &s);
  return number_shape(L, getgfx(L), OP_ELLIPSE, &s, v, 4);
}


static int arc (lua_State *L, int closed) {
  double v[5];
  paint s;
  numbers(L, 1, v, 2);
  v[2] = size_arg(L, 3);
  numbers(L, 4, v + 3, 2);
  v[3] *= RADIANS;
  v[4] *= RADIANS;
  paint_args(L, 6, &s);
  s.flags |= closed ? CLOSED : OUTLINE;
  return number_shape(L, getgfx(L), OP_ARC, &s, v, 5);
}

/* arc(x, y, radius, from, to [, color [, width]]) */
static int g_arc (lua_State *L) { return arc(L, 0); }

/* sector(x, y, radius, from, to [, color [, line_width]]) */
static int g_sector (lua_State *L) { return arc(L, 1); }


/* text(text, x, y [, color]) */
static int g_text (lua_State *L) {
  gfx *g = getgfx(L);
  size_t len;
  double v[2];
  paint s;
  unsigned char *p;
  const char *text;
  luaL_checkany(L, 1);
  lua_settop(L, 4);
  text = luaL_tolstring(L, 1, &len);
  numbers(L, 2, v, 2);
  s.flags = 0;
  if (!lua_isnil(L, 4)) {
    s.color = color_arg(L, 4);
    s.flags = HAS_COLOR;
  }
  luaL_argcheck(L, len < 1000000, 1, "the text is too long");
  p = shape(L, g, OP_TEXT, &s, 2 * sizeof(double) + 4 + len);
  p = put32(putd(putd(p, v[0]), v[1]), (uint32_t)len);
  memcpy(p, text, len);
  return 0;
}


/* text_size(text): {width, height} in the current font */
static int g_text_size (lua_State *L) {
  gfx *g = getgfx(L);
  size_t len;
  const char *text = luaL_tolstring(L, 1, &len);
  reserve(L, g, 0);  /* checks that there is a target */
  flush(L, g);
  request(L, "measure", g->target);
  ask(L, text, len);
  lua_pop(L, 1);
  luaL_checktype(L, -1, LUA_TTABLE);
  lua_createtable(L, 0, 2);
  lua_getfield(L, -2, "width");
  lua_setfield(L, -2, "width");
  lua_getfield(L, -2, "height");
  lua_setfield(L, -2, "height");
  return 1;
}

/* }====================================================== */


/*
** {======================================================
** Style, transformations and clipping
** =======================================================
*/

/* set_color(color) */
static int g_set_color (lua_State *L) {
  uint32_t c = color_arg(L, 1);
  unsigned char *p = reserve(L, getgfx(L), 5);
  put32(put8(p, OP_SET_COLOR), c);
  return 0;
}


static int g_set_line_width (lua_State *L) {
  double v = size_arg(L, 1);
  simple(L, getgfx(L), OP_SET_LINE_WIDTH, &v, 1);
  return 0;
}


static int g_set_line_cap (lua_State *L) {
  static const char *const names[] = {"butt", "round", "square", NULL};
  small(L, getgfx(L), OP_SET_CAP, option(L, 1, NULL, names));
  return 0;
}


static int g_set_line_join (lua_State *L) {
  static const char *const names[] = {"miter", "round", "bevel", NULL};
  small(L, getgfx(L), OP_SET_JOIN, option(L, 1, NULL, names));
  return 0;
}


/* set_dash([on, off, ...]): no arguments for a solid line */
static int g_set_dash (lua_State *L) {
  int n = lua_gettop(L), i;
  double sum = 0;
  unsigned char *p;
  luaL_argcheck(L, n <= 16, 17, "too many lengths");
  for (i = 1; i <= n; i++) sum += size_arg(L, i);
  luaL_argcheck(L, n == 0 || sum > 0, 1, "the lengths are all zero");
  p = reserve(L, getgfx(L), 2 + (size_t)n * sizeof(double));
  p = put8(put8(p, OP_SET_DASH), n);
  for (i = 1; i <= n; i++) p = putd(p, lua_tonumber(L, i));
  return 0;
}


static int g_set_alpha (lua_State *L) {
  double v = number(L, 1);
  luaL_argcheck(L, v >= 0 && v <= 1, 1, "must be between 0 and 1");
  simple(L, getgfx(L), OP_SET_ALPHA, &v, 1);
  return 0;
}


static int g_set_blend (lua_State *L) {
  static const char *const names[] = {"normal", "add", "multiply", "screen",
    "overlay", "darken", "lighten", "difference", "erase", "copy", NULL};
  small(L, getgfx(L), OP_SET_BLEND, option(L, 1, NULL, names));
  return 0;
}


/* set_font(size [, name [, style]]) */
static int g_set_font (lua_State *L) {
  static const char *const styles[] = {"regular", "bold", "italic",
                                       "bold italic", NULL};
  gfx *g = getgfx(L);
  double size = number(L, 1);
  size_t len;
  const char *name = luaL_optlstring(L, 2, "system", &len);
  int style = option(L, 3, "regular", styles);
  unsigned char *p;
  luaL_argcheck(L, size > 0 && size <= 10000, 1, "must be more than 0");
  luaL_argcheck(L, len < 1000, 2, "the name is too long");
  reserve(L, g, 0);
  if (strcmp(name, "system") != 0 && strcmp(name, "monospaced") != 0) {
    request(L, "has_font", 0);
    ask(L, name, len);
    if (!lua_toboolean(L, -2))
      luaL_argerror(L, 2, lua_pushfstring(L, "there is no font named '%s'", name));
  }
  p = reserve(L, g, 1 + 8 + 1 + 4 + len);
  p = put32(put8(putd(put8(p, OP_SET_FONT), size), style), (uint32_t)len);
  memcpy(p, name, len);
  return 0;
}


/* set_text_align(horizontal [, vertical]) */
static int g_set_text_align (lua_State *L) {
  static const char *const across[] = {"left", "center", "right", NULL};
  static const char *const down[] = {"top", "middle", "baseline", "bottom", NULL};
  int h = option(L, 1, NULL, across), v = option(L, 2, "top", down);
  unsigned char *p = reserve(L, getgfx(L), 3);
  put8(put8(put8(p, OP_SET_ALIGN), h), v);
  return 0;
}


static int g_set_smoothing (lua_State *L) {
  luaL_checktype(L, 1, LUA_TBOOLEAN);
  small(L, getgfx(L), OP_SET_SMOOTHING, lua_toboolean(L, 1));
  return 0;
}


static int g_push (lua_State *L) {
  gfx *g = getgfx(L);
  if (g->depth >= MAX_DEPTH)
    return luaL_error(L, "too many graphics.push calls without graphics.pop");
  simple(L, g, OP_SAVE, NULL, 0);
  g->depth++;
  return 0;
}


static int g_pop (lua_State *L) {
  gfx *g = getgfx(L);
  if (g->target != 0 && g->depth == 0)
    return luaL_error(L, "graphics.pop without graphics.push");
  simple(L, g, OP_RESTORE, NULL, 0);
  g->depth--;
  return 0;
}


static int g_translate (lua_State *L) {
  double v[2];
  numbers(L, 1, v, 2);
  simple(L, getgfx(L), OP_TRANSLATE, v, 2);
  return 0;
}


/* rotate(angle [, x, y]): around the origin, or around a point */
static int g_rotate (lua_State *L) {
  gfx *g = getgfx(L);
  double angle = number(L, 1) * RADIANS, v[2];
  int around = !lua_isnoneornil(L, 2);
  if (around) {
    numbers(L, 2, v, 2);
    simple(L, g, OP_TRANSLATE, v, 2);
  }
  simple(L, g, OP_ROTATE, &angle, 1);
  if (around) {
    v[0] = -v[0]; v[1] = -v[1];
    simple(L, g, OP_TRANSLATE, v, 2);
  }
  return 0;
}


static int g_scale (lua_State *L) {
  double v[2];
  v[0] = number(L, 1);
  v[1] = lua_isnoneornil(L, 2) ? v[0] : number(L, 2);
  luaL_argcheck(L, v[0] != 0, 1, "must not be zero");
  luaL_argcheck(L, v[1] != 0, 2, "must not be zero");
  simple(L, getgfx(L), OP_SCALE, v, 2);
  return 0;
}


/* clip(x, y, width, height [, radius]) */
static int g_clip (lua_State *L) {
  double v[5];
  numbers(L, 1, v, 4);
  v[4] = lua_isnoneornil(L, 5) ? 0 : size_arg(L, 5);
  simple(L, getgfx(L), OP_CLIP, v, 5);
  return 0;
}

/* }====================================================== */


/*
** {======================================================
** Images
** =======================================================
*/

static image *image_arg (lua_State *L, int arg) {
  image *im = (image *)luaL_checkudata(L, arg, IMAGE_META);
  return im;
}


static image *push_image (lua_State *L, gfx *g) {
  image *im = (image *)lua_newuserdatauv(L, sizeof(image), 2);
  memset(im, 0, sizeof(*im));
  im->g = g;
  lua_pushvalue(L, lua_upvalueindex(1));
  lua_setiuservalue(L, -2, 1);
  luaL_setmetatable(L, IMAGE_META);
  return im;
}


/* Only notes the id: a collection may happen anywhere. */
static int image_gc (lua_State *L) {
  image *im = image_arg(L, 1);
  gfx *g = im->g;
  if (im->id == 0) return 0;
  if (g->nreleased == g->released_cap) {
    size_t cap = g->released_cap > 0 ? g->released_cap * 2 : 16;
    int32_t *grown = (int32_t *)realloc(g->released, cap * sizeof(int32_t));
    if (grown == NULL) return 0;  /* freed with the interpreter instead */
    g->released = grown;
    g->released_cap = cap;
  }
  g->released[g->nreleased++] = im->id;
  im->id = 0;
  return 0;
}


/*
** Sends the request on top of the stack, which makes an image. When it
** fails, images that are no longer used may be what fills the memory: they
** are collected and it is sent again. Returns 1 with the answer's value on
** the stack, or 0 with the reason and its code.
*/
static int ask_for_image (lua_State *L, gfx *g, const char *payload,
                          size_t length) {
  int ok;
  lua_pushvalue(L, -1);
  ok = luart_host_request(L, payload, length);
  if (!ok) {
    lua_pop(L, 2);
    lua_gc(L, LUA_GCCOLLECT);
    if (g->nreleased > 0) release(L, g);
    lua_pushvalue(L, -1);
    ok = luart_host_request(L, payload, length);
  }
  if (ok) lua_pop(L, 1);          /* bytes */
  lua_remove(L, ok ? -2 : -3);    /* request */
  return ok;
}


static void set_size (image *im, int pw, int ph, double scale) {
  im->pixel_width = pw;
  im->pixel_height = ph;
  im->scale = scale;
  im->width = pw / scale;
  im->height = ph / scale;
}


static int pixels_for (lua_State *L, int arg, double points, double scale) {
  double pixels = ceil(points * scale - 1e-6);
  if (!(points > 0)) luaL_argerror(L, arg, "must be more than 0");
  if (!(pixels <= MAX_SIDE))
    luaL_argerror(L, arg, lua_pushfstring(L, "the image is too large (at most %d pixels)", MAX_SIDE));
  return (int)pixels;
}


/* new_image(width, height [, scale]) */
static int g_new_image (lua_State *L) {
  gfx *g = getgfx(L);
  double w = number(L, 1), h = number(L, 2);
  double scale = lua_isnoneornil(L, 3) ? 1 : number(L, 3);
  int pw, ph, id;
  image *im;
  luaL_argcheck(L, scale > 0 && scale <= 16, 3, "must be more than 0 and at most 16");
  pw = pixels_for(L, 1, w, scale);
  ph = pixels_for(L, 2, h, scale);
  release(L, g);
  im = push_image(L, g);
  id = g->next_id++;
  request(L, "new", id);
  field(L, "pixel_width", pw);
  field(L, "pixel_height", ph);
  field(L, "scale", scale);
  if (!ask_for_image(L, g, NULL, 0))
    return luaL_error(L, "%s", lua_tostring(L, -2));
  lua_pop(L, 1);
  im->id = id;
  set_size(im, pw, ph, scale);
  im->width = w;
  im->height = h;
  return 1;
}


/* Makes an image from a file's contents; returns 0, with a reason and its
   code pushed, when they are not an image. */
static int decode (lua_State *L, gfx *g, const char *data, size_t length,
                   double scale) {
  int id = g->next_id++;
  image *im;
  release(L, g);
  im = push_image(L, g);
  request(L, "decode", id);
  field(L, "scale", scale);
  if (!ask_for_image(L, g, data, length)) return 0;
  im->id = id;
  luaL_checktype(L, -1, LUA_TTABLE);
  lua_getfield(L, -1, "width");
  lua_getfield(L, -2, "height");
  set_size(im, (int)lua_tointeger(L, -2), (int)lua_tointeger(L, -1), scale);
  lua_pop(L, 3);
  return 1;
}


static double scale_arg (lua_State *L, int arg) {
  double scale = lua_isnoneornil(L, arg) ? 1 : number(L, arg);
  luaL_argcheck(L, scale > 0 && scale <= 16, arg, "must be more than 0 and at most 16");
  return scale;
}


/* decode_image(data [, scale]) */
static int g_decode_image (lua_State *L) {
  size_t length;
  const char *data = luaL_checklstring(L, 1, &length);
  double scale = scale_arg(L, 2);
  if (decode(L, getgfx(L), data, length, scale)) return 1;
  return luart_host_failed(L);
}


static int failure (lua_State *L, const char *path, const char *why,
                    const char *code) {
  lua_pushfstring(L, "%s: %s", path, why);
  return luart_fail(L, code);
}


/* load_image(path [, scale]) */
static int g_load_image (lua_State *L) {
  const char *given = luaL_checkstring(L, 1), *why = NULL;
  double scale = scale_arg(L, 2);
  const char *path = luart_resolve_path(L, given, 0, &why);
  FILE *f;
  luaL_Buffer b;
  size_t n, length;
  const char *data;
  int bad;
  if (path == NULL) return failure(L, given, why, LUART_PERMISSION_DENIED);
  f = fopen(path, "rb");
  if (f == NULL) return failure(L, given, strerror(errno), luart_file_code(errno, 0));
  /* The size is not trusted: reads in pieces, into memory that is freed if
     Lua runs out. */
  {
    char *all = NULL;
    size_t cap = 0;
    length = 0;
    do {
      if (cap - length < 65536) {
        char *grown = (char *)realloc(all, cap = cap * 2 + 131072);
        if (grown == NULL) {
          free(all);
          fclose(f);
          return failure(L, given, "not enough memory", LUART_FAILED);
        }
        all = grown;
      }
      n = fread(all + length, 1, cap - length, f);
      length += n;
    } while (n > 0);
    bad = ferror(f) ? errno : 0;
    fclose(f);
    if (bad == 0) {
      char *copy;
      /* luaL_buffinitsize may raise, leaking 'all' only when Lua is out of
         memory, which ends the script. */
      copy = luaL_buffinitsize(L, &b, length > 0 ? length : 1);
      memcpy(copy, all, length);
      free(all);
      luaL_pushresultsize(&b, length);
    }
    else free(all);
  }
  if (bad != 0) return failure(L, given, strerror(bad), luart_file_code(bad, 0));
  data = lua_tolstring(L, -1, &length);
  if (decode(L, getgfx(L), data, length, scale)) return 1;
  if (lua_isnil(L, -1)) return luart_host_failed(L);
  return failure(L, given, lua_tostring(L, -2), lua_tostring(L, -1));
}


/* snapshot(): a copy of what is being drawn on, as an image */
static int g_snapshot (lua_State *L) {
  gfx *g = getgfx(L);
  image *im;
  int id;
  reserve(L, g, 0);
  release(L, g);
  im = push_image(L, g);
  id = g->next_id++;
  request(L, "copy", id);
  field(L, "source", g->target);
  if (!ask_for_image(L, g, NULL, 0))
    return luaL_error(L, "%s", lua_tostring(L, -2));
  im->id = id;
  luaL_checktype(L, -1, LUA_TTABLE);
  lua_getfield(L, -1, "width");
  lua_getfield(L, -2, "height");
  set_size(im, (int)lua_tointeger(L, -2), (int)lua_tointeger(L, -1), g->scale);
  lua_pop(L, 3);
  return 1;
}


/* Sends the pixels a script changed, after the commands that use the old
   ones. */
static void sync_pixels (lua_State *L, image *im) {
  if (im->pixels_changed) {
    flush(L, im->g);
    request(L, "write_pixels", im->id);
    ask(L, (const char *)im->pixels,
        (size_t)im->pixel_width * (size_t)im->pixel_height * 4);
    lua_pop(L, 2);
    im->pixels_changed = 0;
  }
}


static int draw_image (lua_State *L, int part) {
  gfx *g = getgfx(L);
  image *im = image_arg(L, 1);
  double v[8] = {0, 0, -1, -1, 0, 0, -1, -1};  /* source, destination */
  int arg = 2, i;
  unsigned char *p;
  if (part) {
    numbers(L, 2, v, 4);
    luaL_argcheck(L, v[2] > 0, 4, "must be more than 0");
    luaL_argcheck(L, v[3] > 0, 5, "must be more than 0");
    v[6] = v[2];
    v[7] = v[3];
    arg = 6;
  }
  else {
    v[6] = im->width;
    v[7] = im->height;
  }
  numbers(L, arg, v + 4, 2);
  if (!lua_isnoneornil(L, arg + 2)) {
    double w = v[6], h = v[7];
    v[6] = number(L, arg + 2);
    /* without a height, keeps the proportions */
    v[7] = lua_isnoneornil(L, arg + 3) ? v[6] * h / w : number(L, arg + 3);
  }
  sync_pixels(L, im);
  p = reserve(L, g, 1 + 4 + sizeof(v));
  p = put32(put8(p, OP_IMAGE), (uint32_t)im->id);
  for (i = 0; i < 8; i++) p = putd(p, v[i]);
  return 0;
}

/* draw_image(image, x, y [, width [, height]]) */
static int g_draw_image (lua_State *L) { return draw_image(L, 0); }

/* draw_image_part(image, from_x, from_y, from_width, from_height,
                   x, y [, width [, height]]) */
static int g_draw_image_part (lua_State *L) { return draw_image(L, 1); }


/* Fetches the pixels: 4 bytes each (blue, green, red, alpha, with the
   colors multiplied by the alpha), rows from the top. */
static unsigned char *pixels (lua_State *L, image *im, int arg) {
  if (im->drawing)
    luaL_error(L, "cannot use an image's pixels while drawing into it");
  if (im->pixels == NULL) {
    size_t size = (size_t)im->pixel_width * (size_t)im->pixel_height * 4, n;
    const char *data;
    void *copy;
    arg = lua_absindex(L, arg);
    flush(L, im->g);
    request(L, "read_pixels", im->id);
    ask(L, NULL, 0);
    data = lua_tolstring(L, -1, &n);
    if (data == NULL || n != size) luaL_error(L, "the image has no pixels");
    copy = lua_newuserdatauv(L, size, 0);
    memcpy(copy, data, size);
    lua_setiuservalue(L, arg, 2);
    im->pixels = (unsigned char *)copy;
    lua_pop(L, 2);
  }
  return im->pixels;
}


static void get_pixel (const unsigned char *p, int v[4]) {
  int a = p[3], i;
  v[3] = a;
  for (i = 0; i < 3; i++)
    v[i] = a == 0 ? 0 : a == 255 ? p[2 - i] : (p[2 - i] * 255 + a / 2) / a;
  for (i = 0; i < 3; i++) if (v[i] > 255) v[i] = 255;
}


static void put_pixel (unsigned char *p, const int v[4]) {
  int i;
  for (i = 0; i < 3; i++) p[2 - i] = (unsigned char)((v[i] * v[3] + 127) / 255);
  p[3] = (unsigned char)v[3];
}


/* A color component, rounded and kept within 0 to 255. */
static int component (lua_State *L, int arg) {
  double v = number(L, arg);
  return v <= 0 ? 0 : v >= 255 ? 255 : (int)(v + 0.5);
}

static int alpha_component (lua_State *L, int arg) {
  double v = lua_isnoneornil(L, arg) ? 1 : number(L, arg);
  return v <= 0 ? 0 : v >= 1 ? 255 : (int)(v * 255 + 0.5);
}


static unsigned char *pixel_at (lua_State *L, image *im) {
  double x = number(L, 2), y = number(L, 3);
  luaL_argcheck(L, x == floor(x) && y == floor(y), 2, "must be whole numbers, as pixels are");
  luaL_argcheck(L, x >= 0 && x < im->pixel_width, 2, "outside the image");
  luaL_argcheck(L, y >= 0 && y < im->pixel_height, 3, "outside the image");
  return pixels(L, im, 1) + ((size_t)y * (size_t)im->pixel_width + (size_t)x) * 4;
}


static const char *const channels[] = {"red", "green", "blue"};

/* Sets the fields of the pixel at 'index': red, green and blue (0 to 255),
   and alpha (0 to 1). */
static void set_channels (lua_State *L, int index, const int v[4]) {
  int i;
  for (i = 0; i < 3; i++) {
    lua_pushinteger(L, v[i]);
    lua_setfield(L, index, channels[i]);
  }
  lua_pushnumber(L, v[3] / 255.0);
  lua_setfield(L, index, "alpha");
}


/* image:pixel(x, y): {red, green, blue, alpha} */
static int image_pixel (lua_State *L) {
  int v[4];
  get_pixel(pixel_at(L, image_arg(L, 1)), v);
  lua_createtable(L, 0, 4);
  set_channels(L, lua_gettop(L), v);
  return 1;
}


/* image:set_pixel(x, y, color) */
static int image_set_pixel (lua_State *L) {
  image *im = image_arg(L, 1);
  int v[4];
  unsigned char *p;
  uint32_t c = color_arg(L, 4);
  v[0] = (int)(c >> 24);
  v[1] = (int)(c >> 16) & 0xFF;
  v[2] = (int)(c >> 8) & 0xFF;
  v[3] = (int)c & 0xFF;
  p = pixel_at(L, im);
  put_pixel(p, v);
  im->pixels_changed = 1;
  return 0;
}


/* A field of the pixel at 'index' as a script may have changed it. */
static double channel (lua_State *L, int index, const char *name) {
  int ok;
  double v;
  lua_getfield(L, index, name);
  v = lua_tonumberx(L, -1, &ok);
  if (!ok || isnan(v))
    luaL_error(L, "image:map_pixels: '%s' of the pixel must be a number, not %s", name,
               luaL_tolstring(L, -1, NULL));
  lua_pop(L, 1);
  return v;
}


/*
** image:map_pixels(change): calls change(pixel) for each, with one table that
** is used again for the next. What it changes in it changes in the image.
*/
static int image_map_pixels (lua_State *L) {
  image *im = image_arg(L, 1);
  unsigned char *p, *all;
  int x, y;
  lua_settop(L, 2);
  p = all = pixels(L, im, 1);
  lua_createtable(L, 0, 6);  /* at 3 */
  for (y = 0; y < im->pixel_height; y++) {
    for (x = 0; x < im->pixel_width; x++, p += 4) {
      int v[4], new[4], i;
      double c;
      get_pixel(p, v);
      set_channels(L, 3, v);
      lua_pushinteger(L, x);
      lua_setfield(L, 3, "x");
      lua_pushinteger(L, y);
      lua_setfield(L, 3, "y");
      lua_pushvalue(L, 2);
      lua_pushvalue(L, 3);
      lua_call(L, 1, 0);
      if (im->pixels != all)  /* the function drew into it */
        return luaL_error(L, "the image was drawn into while 'map_pixels' was running");
      for (i = 0; i < 3; i++) {
        c = channel(L, 3, channels[i]);
        new[i] = c <= 0 ? 0 : c >= 255 ? 255 : (int)(c + 0.5);
      }
      c = channel(L, 3, "alpha");
      new[3] = c <= 0 ? 0 : c >= 1 ? 255 : (int)(c * 255 + 0.5);
      if (memcmp(v, new, sizeof(v)) != 0) {
        put_pixel(p, new);
        im->pixels_changed = 1;
      }
    }
  }
  lua_settop(L, 1);
  return 1;
}


static const char *const formats[] = {"png", "jpeg", "jpg", NULL};


/* Leaves the image's file contents on the stack. */
static void encode (lua_State *L, image *im, int format, double quality) {
  sync_pixels(L, im);
  flush(L, im->g);
  request(L, "encode", im->id);
  lua_pushstring(L, format == 0 ? "png" : "jpeg");
  lua_setfield(L, -2, "format");
  field(L, "quality", quality);
  ask(L, NULL, 0);
  if (lua_type(L, -1) != LUA_TSTRING) luaL_error(L, "could not encode the image");
}


static double quality_arg (lua_State *L, int arg) {
  double q = lua_isnoneornil(L, arg) ? 0.9 : number(L, arg);
  luaL_argcheck(L, q >= 0 && q <= 1, arg, "must be between 0 and 1");
  return q;
}


/* image:encode([format [, quality]]) */
static int image_encode (lua_State *L) {
  image *im = image_arg(L, 1);
  int format = option(L, 2, "png", formats);
  encode(L, im, format, quality_arg(L, 3));
  return 1;
}


/* Writes the string on top of the stack; returns the results of a function
   that saves a file. */
static int write_file (lua_State *L, const char *given, const char *path) {
  size_t length;
  const char *data = lua_tolstring(L, -1, &length);
  FILE *f = fopen(path, "wb");
  int ok;
  if (f == NULL) return failure(L, given, strerror(errno), luart_file_code(errno, 1));
  ok = fwrite(data, 1, length, f) == length;
  if (fclose(f) != 0) ok = 0;
  if (!ok) return failure(L, given, strerror(errno), luart_file_code(errno, 1));
  lua_pushstring(L, given);
  return 1;
}


static int ends_with (const char *s, const char *end) {
  size_t n = strlen(s), m = strlen(end), i;
  if (n < m) return 0;
  for (i = 0; i < m; i++) {
    int c = (unsigned char)s[n - m + i];
    if (c >= 'A' && c <= 'Z') c += 'a' - 'A';
    if (c != end[i]) return 0;
  }
  return 1;
}


/* image:save(path [, quality]) */
static int image_save (lua_State *L) {
  image *im = image_arg(L, 1);
  const char *given = luaL_checkstring(L, 2), *path, *why = NULL;
  double quality = quality_arg(L, 3);
  int format;
  if (ends_with(given, ".png")) format = 0;
  else if (ends_with(given, ".jpg") || ends_with(given, ".jpeg")) format = 1;
  else return luaL_argerror(L, 2, "the name must end in .png or .jpg");
  path = luart_resolve_path(L, given, 1, &why);
  if (path == NULL) return failure(L, given, why, LUART_PERMISSION_DENIED);
  encode(L, im, format, quality);
  return write_file(L, given, path);
}


/* Fields, then methods (the table in the upvalue). */
static int image_index (lua_State *L) {
  image *im = image_arg(L, 1);
  const char *key = lua_tostring(L, 2);
  if (key == NULL) return 0;
  if (strcmp(key, "width") == 0) lua_pushnumber(L, im->width);
  else if (strcmp(key, "height") == 0) lua_pushnumber(L, im->height);
  else if (strcmp(key, "scale") == 0) lua_pushnumber(L, im->scale);
  else if (strcmp(key, "pixel_width") == 0) lua_pushinteger(L, im->pixel_width);
  else if (strcmp(key, "pixel_height") == 0) lua_pushinteger(L, im->pixel_height);
  else {
    lua_pushvalue(L, 2);
    lua_rawget(L, lua_upvalueindex(1));
    return 1;
  }
  /* 100.0 reads better as 100 */
  if (lua_type(L, -1) == LUA_TNUMBER && !lua_isinteger(L, -1)) {
    lua_Integer n;
    if (lua_numbertointeger(lua_tonumber(L, -1), &n) &&
        (lua_Number)n == lua_tonumber(L, -1))
      lua_pushinteger(L, n);
  }
  return 1;
}


static int image_tostring (lua_State *L) {
  image *im = image_arg(L, 1);
  lua_pushfstring(L, "graphics.image (%d x %d pixels)", im->pixel_width, im->pixel_height);
  return 1;
}

/* }====================================================== */


/*
** {======================================================
** Targets, for graphics.lua
** =======================================================
*/

/* What to go back to when drawing into an image ends. */
typedef struct guard {
  gfx *g;
  image *im;                /* kept alive by the first user value */
  int target, depth;
  double width, height, scale;
  uint32_t background;
} guard;


static void use_canvas (gfx *g) {
  g->target = g->canvas_open ? CANVAS : 0;
  g->width = g->canvas_width;
  g->height = g->canvas_height;
  g->scale = g->canvas_scale;
  g->background = g->canvas_background;
}


/* enter(image): makes it the target; returns a value to close, or nil when
   the image is already being drawn into. */
static int n_enter (lua_State *L) {
  gfx *g = getgfx(L);
  image *im = image_arg(L, 1);
  guard *d;
  if (im->drawing) return 0;
  sync_pixels(L, im);
  flush(L, g);
  d = (guard *)lua_newuserdatauv(L, sizeof(guard), 1);
  d->g = g;
  d->im = im;
  d->target = g->target;
  d->depth = g->depth;
  d->width = g->width;
  d->height = g->height;
  d->scale = g->scale;
  d->background = g->background;
  lua_pushvalue(L, 1);
  lua_setiuservalue(L, -2, 1);
  luaL_setmetatable(L, GUARD_META);
  im->drawing = 1;
  im->pixels = NULL;        /* they are about to change */
  lua_pushnil(L);
  lua_setiuservalue(L, 1, 2);
  g->target = im->id;
  g->depth = 0;
  g->width = im->width;
  g->height = im->height;
  g->scale = im->scale;
  g->background = im->pdf ? 0xFFFFFFFF : 0;
  simple(L, g, OP_RESET_ALL, NULL, 0);
  return 1;
}


static int guard_close (lua_State *L) {
  guard *d = (guard *)luaL_checkudata(L, 1, GUARD_META);
  gfx *g = d->g;
  size_t len = g->len;
  int id;
  if (d->im == NULL) return 0;
  id = d->im->id;
  d->im->drawing = 0;
  d->im = NULL;
  /* The target is put back first, since sending may raise an error. */
  g->len = 0;
  g->target = (d->target == CANVAS && !g->canvas_open) ? 0 : d->target;
  g->depth = d->depth;
  g->width = d->width;
  g->height = d->height;
  g->scale = d->scale;
  g->background = d->background;
  /* After an error the commands are dropped. */
  if (len > 0 && lua_isnoneornil(L, 2)) send_buffer(L, g, id, len);
  return 0;
}


/* open_canvas(width, height, scale, background): starts the canvas, or
   starts it afresh. */
static int n_open_canvas (lua_State *L) {
  gfx *g = getgfx(L);
  double w = number(L, 1), h = number(L, 2), scale = number(L, 3);
  uint32_t background = color_arg(L, 4);
  release(L, g);
  request(L, "new", CANVAS);
  field(L, "pixel_width", ceil(w * scale - 1e-6));
  field(L, "pixel_height", ceil(h * scale - 1e-6));
  field(L, "scale", scale);
  if (!ask_for_image(L, g, NULL, 0))
    return luaL_error(L, "%s", lua_tostring(L, -2));
  lua_pop(L, 1);
  g->canvas_open = 1;
  g->canvas_width = w;
  g->canvas_height = h;
  g->canvas_scale = scale;
  g->canvas_background = background;
  g->depth = 0;
  g->shown_at = now();
  use_canvas(g);
  put32(put8(reserve(L, g, 5), OP_CLEAR), background);
  return 0;
}


/* resize_canvas(width, height, scale): keeps the picture, at the top left */
static int n_resize_canvas (lua_State *L) {
  gfx *g = getgfx(L);
  double w = number(L, 1), h = number(L, 2), scale = number(L, 3);
  if (!g->canvas_open) return 0;
  flush(L, g);
  request(L, "resize", CANVAS);
  field(L, "pixel_width", ceil(w * scale - 1e-6));
  field(L, "pixel_height", ceil(h * scale - 1e-6));
  field(L, "scale", scale);
  field(L, "background", (double)g->canvas_background);
  ask(L, NULL, 0);
  lua_pop(L, 2);
  g->canvas_width = w;
  g->canvas_height = h;
  g->canvas_scale = scale;
  g->canvas_changed = 1;
  use_canvas(g);
  return 0;
}


static int n_close_canvas (lua_State *L) {
  gfx *g = getgfx(L);
  if (!g->canvas_open) return 0;
  if (g->target == CANVAS) {
    g->len = 0;
    g->target = 0;
  }
  g->canvas_open = 0;
  g->canvas_changed = 0;
  g->canvas_width = g->canvas_height = 0;
  return 0;
}


static int n_is_canvas_target (lua_State *L) {
  lua_pushboolean(L, getgfx(L)->target <= CANVAS);
  return 1;
}


/* reset(): forgets transformations, clipping and graphics.push */
static int n_reset (lua_State *L) {
  gfx *g = getgfx(L);
  if (g->target == 0) return 0;
  simple(L, g, OP_RESET, NULL, 0);
  g->depth = 0;
  return 0;
}


/* present(): sends everything and shows the canvas's new picture. */
static int n_present (lua_State *L) {
  gfx *g = getgfx(L);
  release(L, g);
  if (g->canvas_open && g->canvas_changed) {
    request(L, "present", CANVAS);
    ask(L, NULL, 0);
    g->canvas_changed = 0;
  }
  return 0;
}


/* show_image(image, id): shows it in the 'ui' library's canvas widget 'id' */
static int n_show_image (lua_State *L) {
  gfx *g = getgfx(L);
  image *im = image_arg(L, 1);
  lua_Integer widget = luaL_checkinteger(L, 2);
  sync_pixels(L, im);
  release(L, g);
  request(L, "show_image", im->id);
  field(L, "widget", (double)widget);
  ask(L, NULL, 0);
  return 0;
}


/* new_pdf(width, height): a document to draw into, page by page */
static int n_new_pdf (lua_State *L) {
  gfx *g = getgfx(L);
  double w = number(L, 1), h = number(L, 2);
  image *im;
  int id;
  release(L, g);
  im = push_image(L, g);
  id = g->next_id++;
  request(L, "new_pdf", id);
  field(L, "width", w);
  field(L, "height", h);
  ask(L, NULL, 0);
  lua_pop(L, 2);
  im->id = id;
  im->pdf = 1;
  im->width = w;
  im->height = h;
  im->scale = 1;
  return 1;
}


/* pdf_page(): starts a page of the document being drawn */
static int n_pdf_page (lua_State *L) {
  gfx *g = getgfx(L);
  simple(L, g, OP_PAGE, NULL, 0);
  g->depth = 0;
  return 0;
}


/* pdf_save(document, path) */
static int n_pdf_save (lua_State *L) {
  gfx *g = getgfx(L);
  image *im = image_arg(L, 1);
  const char *given = luaL_checkstring(L, 2), *path, *why = NULL;
  path = luart_resolve_path(L, given, 1, &why);
  if (path == NULL) return failure(L, given, why, LUART_PERMISSION_DENIED);
  flush(L, g);
  request(L, "finish_pdf", im->id);
  ask(L, NULL, 0);
  if (lua_type(L, -1) != LUA_TSTRING) luaL_error(L, "could not make the document");
  return write_file(L, given, path);
}


/* }====================================================== */


/*
** {======================================================
** Information
** =======================================================
*/

/* A whole number of points as an integer. */
static int push_length (lua_State *L, double v) {
  lua_Integer n;
  if (lua_numbertointeger(v, &n) && (double)n == v) lua_pushinteger(L, n);
  else lua_pushnumber(L, v);
  return 1;
}

static int g_width (lua_State *L) {
  gfx *g = getgfx(L);
  reserve(L, g, 0);
  return push_length(L, g->width);
}

static int g_height (lua_State *L) {
  gfx *g = getgfx(L);
  reserve(L, g, 0);
  return push_length(L, g->height);
}


/* time(): seconds since the canvas was shown */
static int g_time (lua_State *L) {
  gfx *g = getgfx(L);
  lua_pushnumber(L, g->canvas_open ? now() - g->shown_at : 0);
  return 1;
}


/* rgb(red, green, blue [, alpha]): the color as '#RRGGBB[AA]' */
static int g_rgb (lua_State *L) {
  char text[16];
  int r = component(L, 1), g = component(L, 2), b = component(L, 3);
  int a = alpha_component(L, 4);
  if (a == 255) snprintf(text, sizeof(text), "#%02X%02X%02X", r, g, b);
  else snprintf(text, sizeof(text), "#%02X%02X%02X%02X", r, g, b, a);
  lua_pushstring(L, text);
  return 1;
}


/* hsb(hue, saturation, brightness [, alpha]): hue in degrees, others 0 to 1 */
static int g_hsb (lua_State *L) {
  double h = number(L, 1), s = number(L, 2), v = number(L, 3);
  double c[3];
  int i, a = alpha_component(L, 4), n[3];
  char text[16];
  s = s < 0 ? 0 : s > 1 ? 1 : s;
  v = v < 0 ? 0 : v > 1 ? 1 : v;
  h = fmod(h, 360);
  if (h < 0) h += 360;
  for (i = 0; i < 3; i++) {
    double k = fmod((i == 0 ? 5 : i == 1 ? 3 : 1) + h / 60, 6);
    double m = k < 4 - k ? k : 4 - k;
    m = m < 0 ? 0 : m > 1 ? 1 : m;
    c[i] = v - v * s * m;
    n[i] = (int)(c[i] * 255 + 0.5);
  }
  if (a == 255) snprintf(text, sizeof(text), "#%02X%02X%02X", n[0], n[1], n[2]);
  else snprintf(text, sizeof(text), "#%02X%02X%02X%02X", n[0], n[1], n[2], a);
  lua_pushstring(L, text);
  return 1;
}

/* }====================================================== */


/* native.request(call, fields): value, or nil, the reason and its code. */
static int n_request (lua_State *L) {
  const char *call = luaL_checkstring(L, 1);
  lua_settop(L, 2);
  request(L, call, CANVAS);
  if (lua_istable(L, 2)) {
    lua_pushnil(L);
    while (lua_next(L, 2)) {
      lua_pushvalue(L, -2);
      lua_insert(L, -2);
      lua_settable(L, 3);
    }
  }
  if (!luart_host_request(L, NULL, 0))
    return luart_host_failed(L);
  lua_pop(L, 1);
  return 1;
}


/* native.color(name): its value, 0xRRGGBBAA, or nil. */
static int n_color (lua_State *L) {
  uint32_t c;
  if (lua_type(L, 1) != LUA_TSTRING || !parse_color(lua_tostring(L, 1), &c))
    return 0;
  lua_pushinteger(L, (lua_Integer)c);
  return 1;
}


static int gfx_gc (lua_State *L) {
  gfx *g = (gfx *)lua_touserdata(L, 1);
  free(g->buf);
  free(g->released);
  g->buf = NULL;
  g->released = NULL;
  g->len = g->cap = g->nreleased = g->released_cap = 0;
  g->target = 0;
  return 0;
}


int luart_open_graphics (lua_State *L) {
  static const luaL_Reg funcs[] = {
    {"clear", g_clear},
    {"line", g_line},
    {"polyline", g_polyline},
    {"polygon", g_polygon},
    {"rect", g_rect},
    {"rounded_rect", g_rounded_rect},
    {"circle", g_circle},
    {"ellipse", g_ellipse},
    {"arc", g_arc},
    {"sector", g_sector},
    {"text", g_text},
    {"text_size", g_text_size},
    {"set_color", g_set_color},
    {"set_line_width", g_set_line_width},
    {"set_line_cap", g_set_line_cap},
    {"set_line_join", g_set_line_join},
    {"set_dash", g_set_dash},
    {"set_alpha", g_set_alpha},
    {"set_blend", g_set_blend},
    {"set_font", g_set_font},
    {"set_text_align", g_set_text_align},
    {"set_smoothing", g_set_smoothing},
    {"push", g_push},
    {"pop", g_pop},
    {"translate", g_translate},
    {"rotate", g_rotate},
    {"scale", g_scale},
    {"clip", g_clip},
    {"new_image", g_new_image},
    {"load_image", g_load_image},
    {"decode_image", g_decode_image},
    {"snapshot", g_snapshot},
    {"draw_image", g_draw_image},
    {"draw_image_part", g_draw_image_part},
    {"width", g_width},
    {"height", g_height},
    {"time", g_time},
    {"rgb", g_rgb},
    {"hsb", g_hsb},
    {NULL, NULL}
  };
  static const luaL_Reg methods[] = {
    {"pixel", image_pixel},
    {"set_pixel", image_set_pixel},
    {"map_pixels", image_map_pixels},
    {"encode", image_encode},
    {"save", image_save},
    {NULL, NULL}
  };
  static const luaL_Reg natives[] = {
    {"enter", n_enter},
    {"open_canvas", n_open_canvas},
    {"resize_canvas", n_resize_canvas},
    {"close_canvas", n_close_canvas},
    {"is_canvas_target", n_is_canvas_target},
    {"reset", n_reset},
    {"present", n_present},
    {"new_pdf", n_new_pdf},
    {"pdf_page", n_pdf_page},
    {"pdf_save", n_pdf_save},
    {"request", n_request},
    {"clock", luart_script_clock},
    {"color", n_color},
    {NULL, NULL}
  };
  gfx *g;
  int state;
  lua_settop(L, 0);
  g = (gfx *)lua_newuserdatauv(L, sizeof(gfx), 0);
  state = lua_gettop(L);
  memset(g, 0, sizeof(*g));
  g->next_id = CANVAS + 1;
  lua_createtable(L, 0, 1);
  lua_pushcfunction(L, gfx_gc);
  lua_setfield(L, -2, "__gc");
  lua_setmetatable(L, state);

  if (luaL_loadbufferx(L, graphics_script, sizeof(graphics_script) - 1,
                       "=graphics", "t") != LUA_OK)
    return lua_error(L);

  luaL_newlibtable(L, funcs);
  lua_pushvalue(L, state);
  luaL_setfuncs(L, funcs, 1);

  luaL_newlibtable(L, methods);
  lua_pushvalue(L, state);
  luaL_setfuncs(L, methods, 1);

  luaL_newmetatable(L, IMAGE_META);
  lua_pushvalue(L, -2);
  lua_pushcclosure(L, image_index, 1);
  lua_setfield(L, -2, "__index");
  lua_pushcfunction(L, image_gc);
  lua_setfield(L, -2, "__gc");
  lua_pushcfunction(L, image_tostring);
  lua_setfield(L, -2, "__tostring");
  lua_pushliteral(L, IMAGE_META);
  lua_setfield(L, -2, "__metatable");
  lua_pop(L, 1);

  luaL_newmetatable(L, GUARD_META);
  lua_pushcfunction(L, guard_close);
  lua_setfield(L, -2, "__close");
  lua_pop(L, 1);

  luaL_newlibtable(L, natives);
  lua_pushvalue(L, state);
  luaL_setfuncs(L, natives, 1);

  lua_pushvalue(L, state);
  lua_pushcclosure(L, n_show_image, 1);
  lua_setfield(L, LUA_REGISTRYINDEX, LUART_SHOW_IMAGE_KEY);

  lua_pushcfunction(L, luart_json_decode);
  lua_pushcfunction(L, luart_script_name_arguments);
  lua_call(L, 5, 3);  /* graphics, dispatch, idle */
  luart_set_events(L, "graphics");
  return 1;
}
