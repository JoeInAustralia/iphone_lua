/*
** surface.c
** The surfaces that camera.depth and camera.relief return: their heights,
** and height and normal maps of them. relief.c does the calculations; this
** file is its bridge to Lua. What the sensor or the photos show comes from
** the app as raw numbers (32-bit floats), by way of camera.lua.
*/

#include <errno.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "luart_libs.h"
#include "luart_relief.h"

#define SURFACE "surface"


static luart_surface *surface_arg (lua_State *L) {
  luart_surface **s = (luart_surface **)luaL_testudata(L, 1, SURFACE);
  if (s == NULL || *s == NULL)
    luaL_error(L, "a surface expected (call its functions with a colon, as in surface:height_range())");
  return *s;
}


static int surface_gc (lua_State *L) {
  luart_surface **s = (luart_surface **)luaL_checkudata(L, 1, SURFACE);
  luart_surface_free(*s);
  *s = NULL;
  return 0;
}


/* A new surface with nothing in it yet, so that it cannot be lost. */
static luart_surface **new_surface (lua_State *L) {
  luart_surface **s = (luart_surface **)lua_newuserdatauv(L, sizeof(*s), 0);
  *s = NULL;
  luaL_setmetatable(L, SURFACE);
  return s;
}


static double field (lua_State *L, int table, const char *name) {
  double value;
  lua_getfield(L, table, name);
  value = luaL_checknumber(L, -1);
  lua_pop(L, 1);
  return value;
}


/* The numbers in the string at 'index', which Lua does not promise to align
   for floats; copied to a new userdata. */
static const float *numbers (lua_State *L, int index, int width, int height) {
  size_t length, n = (size_t)width * (size_t)height * sizeof(float);
  const char *bytes = luaL_checklstring(L, index, &length);
  float *copy;
  if (width < 2 || height < 2 || length != n) luaL_error(L, "unexpected data from the camera");
  copy = (float *)lua_newuserdatauv(L, n, 0);
  memcpy(copy, bytes, n);
  return copy;
}


/* depth(size, distances): 'size' also has the lens's focal length and center */
static int make_depth (lua_State *L) {
  int width = (int)field(L, 1, "width"), height = (int)field(L, 1, "height");
  const float *distances = numbers(L, 2, width, height);
  luart_surface **s = new_surface(L);
  *s = luart_surface_from_depth(distances, width, height, field(L, 1, "focal"), field(L, 1, "x"),
                                field(L, 1, "y"));
  if (*s == NULL) return luaL_error(L, "not enough memory");
  if (luart_surface_coverage(*s) < 0.05) {
    lua_pushliteral(L, "the sensor could not measure this; it may be too near, too far, shiny or too bright");
    return luart_fail(L, LUART_FAILED);
  }
  return 1;
}


/* relief(size, photos, lights, width, even): 'photos' are strings, 'lights'
   has {angle = , height = } for each */
static int make_relief (lua_State *L) {
  const double degree = 3.14159265358979323846 / 180;
  int width = (int)field(L, 1, "width"), height = (int)field(L, 1, "height"), i, which = 0;
  int count = (int)lua_rawlen(L, 2);
  const float *photos[LUART_RELIEF_PHOTOS];
  double lights[3 * LUART_RELIEF_PHOTOS];
  luart_relief_problem problem;
  luart_surface **s;
  luaL_checkstack(L, 2 * LUART_RELIEF_PHOTOS + 10, NULL);
  for (i = 0; i < count && i < LUART_RELIEF_PHOTOS; i++) {
    double angle, up;
    lua_rawgeti(L, 3, i + 1);
    angle = field(L, -1, "angle") * degree;
    up = field(L, -1, "height") * degree;
    lua_pop(L, 1);
    lights[3 * i] = sin(angle) * cos(up);
    lights[3 * i + 1] = cos(angle) * cos(up);
    lights[3 * i + 2] = sin(up);
    lua_rawgeti(L, 2, i + 1);
    photos[i] = numbers(L, -1, width, height);
    lua_remove(L, -2);
  }
  s = new_surface(L);
  *s = luart_surface_from_photos(photos, lights, count, width, height, luaL_optnumber(L, 4, 0),
                                 lua_toboolean(L, 5), luart_keep_going, L, &problem, &which);
  switch (problem) {
    case LUART_RELIEF_OK:
      return 1;
    case LUART_RELIEF_STOPPED:
      luart_check_stop(L);
      break;
    case LUART_RELIEF_LIGHTS:
      lua_pushliteral(L, "the lights are too much alike; at least three must come from clearly different sides");
      return luart_fail(L, LUART_INVALID_DATA);
    case LUART_RELIEF_BLACK:
      lua_pushfstring(L, "photo %d is too dark", which + 1);
      return luart_fail(L, LUART_INVALID_DATA);
    default:
      break;
  }
  return luaL_error(L, "not enough memory");
}


static double number_arg (lua_State *L, int arg, double other, double low, double high) {
  double value = luaL_optnumber(L, arg, other);
  if (!(value >= low && value <= high))
    luaL_argerror(L, arg, lua_pushfstring(L, "must be from %d to %d", (int)low, (int)high));
  return value;
}


/* The heights that the arguments 'flatten' and 'smooth' ask for. */
static const float *heights_arg (lua_State *L, luart_surface *s, int flatten, int smooth) {
  double radius = number_arg(L, smooth, 0, 0, 100);
  const float *heights = luart_surface_heights(
    s, lua_isnoneornil(L, flatten) || lua_toboolean(L, flatten), radius);
  if (heights == NULL) luaL_error(L, "not enough memory");
  return heights;
}


static void range_of (lua_State *L, luart_surface *s, const float *heights, double *low, double *high) {
  if (!luart_surface_range(s, heights, low, high)) luaL_error(L, "not enough memory");
}


/* surface:height_range(flatten, smooth) */
static int surface_height_range (lua_State *L) {
  luart_surface *s = surface_arg(L);
  double low, high;
  range_of(L, s, heights_arg(L, s, 2, 3), &low, &high);
  lua_createtable(L, 0, 3);
  lua_pushnumber(L, low);
  lua_setfield(L, -2, "lowest");
  lua_pushnumber(L, high);
  lua_setfield(L, -2, "highest");
  lua_pushnumber(L, high - low);
  lua_setfield(L, -2, "difference");
  return 1;
}


/* The pixel at a fraction of a side. */
static int pixel_arg (lua_State *L, int arg, int length) {
  int i = (int)(number_arg(L, arg, 0, 0, 1) * length);
  return i < length ? i : length - 1;
}


/* surface:height_at(x, y) */
static int surface_height_at (lua_State *L) {
  luart_surface *s = surface_arg(L);
  int x = pixel_arg(L, 2, luart_surface_width(s)), y = pixel_arg(L, 3, luart_surface_height(s));
  const float *heights = luart_surface_heights(s, 1, 0);
  if (heights == NULL) return luaL_error(L, "not enough memory");
  lua_pushnumber(L, heights[(size_t)y * luart_surface_width(s) + x]);
  return 1;
}


/* surface:distance_at(x, y): nil where the sensor saw nothing, and for
   photos */
static int surface_distance_at (lua_State *L) {
  luart_surface *s = surface_arg(L);
  double z = luart_surface_distance(s, pixel_arg(L, 2, luart_surface_width(s)),
                                    pixel_arg(L, 3, luart_surface_height(s)));
  if (z > 0) lua_pushnumber(L, z);
  else lua_pushnil(L);
  return 1;
}


static int failure (lua_State *L, const char *given, const char *why, const char *code) {
  lua_pushfstring(L, "%s: %s", given, why);
  return luart_fail(L, code);
}


/* Where argument 2 says to write. Returns NULL with the three results of a
   failure on the stack. */
static const char *target (lua_State *L) {
  size_t length;
  const char *given = luaL_checklstring(L, 2, &length), *path, *why = NULL;
  if (length < 4 || (strcmp(given + length - 4, ".png") != 0 && strcmp(given + length - 4, ".PNG") != 0))
    luaL_argerror(L, 2, "the name must end in .png");
  path = luart_resolve_path(L, given, 1, &why);
  if (path == NULL) failure(L, given, why, LUART_PERMISSION_DENIED);
  return path;
}


/* Writes and frees a picture; returns the path that was given. */
static int write_png (lua_State *L, const char *path, uint8_t *data, size_t length) {
  const char *given = lua_tostring(L, 2);
  FILE *f;
  int ok, error;
  if (data == NULL) return luaL_error(L, "not enough memory");
  f = fopen(path, "wb");
  ok = f != NULL && fwrite(data, 1, length, f) == length;
  error = errno;
  if (f != NULL && fclose(f) != 0 && ok) {
    ok = 0;
    error = errno;
  }
  free(data);
  if (!ok) return failure(L, given, strerror(error), luart_file_code(error, 1));
  lua_pushvalue(L, 2);
  return 1;
}


/* surface:save_height_map(path, flatten, smooth, black, white) */
static int surface_save_height_map (lua_State *L) {
  luart_surface *s = surface_arg(L);
  const char *path;
  const float *heights;
  double low, high;
  size_t length = 0;
  uint8_t *data;
  lua_settop(L, 6);
  heights = heights_arg(L, s, 3, 4);
  range_of(L, s, heights, &low, &high);
  low = luaL_optnumber(L, 5, low);
  high = luaL_optnumber(L, 6, high);
  path = target(L);
  if (path == NULL) return 3;
  data = luart_surface_height_map(s, heights, low, high, &length);
  return write_png(L, path, data, length);
}


/* surface:save_normal_map(path, flatten, smooth, strength, flip_green) */
static int surface_save_normal_map (lua_State *L) {
  luart_surface *s = surface_arg(L);
  const char *path;
  const float *heights;
  double strength;
  size_t length = 0;
  uint8_t *data;
  lua_settop(L, 6);
  heights = heights_arg(L, s, 3, 4);
  strength = number_arg(L, 5, 1, 0, 1000);
  path = target(L);
  if (path == NULL) return 3;
  data = luart_surface_normal_map(s, heights, strength, lua_toboolean(L, 6), &length);
  return write_png(L, path, data, length);
}


/* Fields, then methods (the table in the upvalue). */
static int surface_index (lua_State *L) {
  luart_surface *s = surface_arg(L);
  const char *key = lua_type(L, 2) == LUA_TSTRING ? lua_tostring(L, 2) : "";
  if (strcmp(key, "pixel_width") == 0) lua_pushinteger(L, luart_surface_width(s));
  else if (strcmp(key, "pixel_height") == 0) lua_pushinteger(L, luart_surface_height(s));
  else if (strcmp(key, "is_measured") == 0) lua_pushboolean(L, luart_surface_is_measured(s));
  else {
    lua_pushvalue(L, 2);
    lua_rawget(L, lua_upvalueindex(1));
  }
  return 1;
}


int luart_open_surfaces (lua_State *L) {
  static const luaL_Reg methods[] = {
    {"height_range", surface_height_range},
    {"height_at", surface_height_at},
    {"distance_at", surface_distance_at},
    {"save_height_map", surface_save_height_map},
    {"save_normal_map", surface_save_normal_map},
    {NULL, NULL}
  };
  static const luaL_Reg makers[] = {
    {"depth", make_depth},
    {"relief", make_relief},
    {NULL, NULL}
  };
  luaL_newmetatable(L, SURFACE);
  luaL_newlib(L, methods);
  luart_name_arguments(L, "surface", ':');
  lua_pushcclosure(L, surface_index, 1);
  lua_setfield(L, -2, "__index");
  lua_pushcfunction(L, surface_gc);
  lua_setfield(L, -2, "__gc");
  lua_pushboolean(L, 0);
  lua_setfield(L, -2, "__metatable");
  lua_pop(L, 1);
  luaL_newlib(L, makers);
  return 1;
}
