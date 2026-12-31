/*
** date.c
** The 'date' library: dates and times as seconds since 1970-01-01 UTC
** (the same numbers os.time returns), with calendar arithmetic,
** formatting and ISO 8601 parsing in local time or UTC.
*/

#if defined(__linux__)
#define _GNU_SOURCE   /* timegm, strptime, tm_gmtoff */
#endif

#include "luart_libs.h"

#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>


static double now_real (void) {
  struct timespec ts;
  clock_gettime(CLOCK_REALTIME, &ts);
  return (double)ts.tv_sec + (double)ts.tv_nsec * 1e-9;
}


static int date_now (lua_State *L) {
  lua_pushnumber(L, (lua_Number)now_real());
  return 1;
}


static int date_clock (lua_State *L) {
  struct timespec ts;
  clock_gettime(CLOCK_MONOTONIC, &ts);
  lua_pushnumber(L, (lua_Number)ts.tv_sec + (lua_Number)ts.tv_nsec * 1e-9);
  return 1;
}


/* Reads a time argument; 'frac' receives the fraction of a second. */
static time_t check_time (lua_State *L, int arg, double *frac) {
  lua_Number t = luaL_checknumber(L, arg);
  lua_Number whole = floor(t);
  luaL_argcheck(L, whole >= -62135596800.0 && whole <= 253402300799.0, arg,
                "time out of range (years 1 to 9999)");
  if (frac != NULL) *frac = (double)(t - whole);
  return (time_t)whole;
}


static void push_time (lua_State *L, time_t t, double frac) {
  if (frac == 0) lua_pushinteger(L, (lua_Integer)t);
  else lua_pushnumber(L, (lua_Number)t + frac);
}


static void breakdown (lua_State *L, time_t t, int utc, struct tm *tm) {
  struct tm *r = utc ? gmtime_r(&t, tm) : localtime_r(&t, tm);
  if (r == NULL) luaL_error(L, "time cannot be represented");
}


/* Converts broken-down time back to seconds (normalizing out-of-range fields). */
static time_t assemble (lua_State *L, struct tm *tm, int utc) {
  time_t t;
  if (utc) t = timegm(tm);
  else {
    tm->tm_isdst = -1;
    t = mktime(tm);
  }
  if (t == (time_t)-1 && !(tm->tm_year == 69 && tm->tm_mon == 11 && tm->tm_mday == 31))
    luaL_error(L, "date cannot be represented");
  return t;
}


static long utc_offset (const struct tm *tm, int utc) {
  return utc ? 0 : (long)tm->tm_gmtoff;
}


/* ISO 8601: 2026-12-16T09:05:03+10:00, Z for UTC, milliseconds if any. */
static void push_iso (lua_State *L, time_t t, double frac, int utc) {
  struct tm tm;
  char buf[64];
  size_t n;
  long off;
  breakdown(L, t, utc, &tm);
  n = strftime(buf, sizeof(buf), "%Y-%m-%dT%H:%M:%S", &tm);
  if (frac > 0) {
    int ms = (int)floor(frac * 1000 + 0.5);
    if (ms > 999) ms = 999;
    n += (size_t)snprintf(buf + n, sizeof(buf) - n, ".%03d", ms);
  }
  off = utc_offset(&tm, utc);
  if (utc) snprintf(buf + n, sizeof(buf) - n, "Z");
  else snprintf(buf + n, sizeof(buf) - n, "%c%02ld:%02ld",
                off < 0 ? '-' : '+', labs(off) / 3600, (labs(off) / 60) % 60);
  lua_pushstring(L, buf);
}


static int date_iso (lua_State *L) {
  double frac;
  time_t t = check_time(L, 1, &frac);
  push_iso(L, t, frac, lua_toboolean(L, 2));
  return 1;
}


static int date_format (lua_State *L) {
  double frac;
  time_t t = check_time(L, 1, &frac);
  const char *fmt = luaL_checkstring(L, 2);
  int utc = lua_toboolean(L, 3);
  struct tm tm;
  char buf[512];
  size_t n;
  if (strcmp(fmt, "iso") == 0) {
    push_iso(L, t, frac, utc);
    return 1;
  }
  breakdown(L, t, utc, &tm);
  /* validate conversions, as os.date does, so that bad ones are reported */
  {
    const char *p;
    for (p = fmt; *p; p++) {
      if (*p == '%') {
        p++;
        if (*p == '\0' || strchr("aAbBcdHIjmMpSUwWxXyYZzeDFgGhnrRtTuVCs%", *p) == NULL)
          return luaL_argerror(L, 2, lua_pushfstring(L,
                 "invalid conversion '%%%s'", *p ? (char[]){*p, 0} : ""));
      }
    }
  }
  if (fmt[0] == '\0') {
    lua_pushliteral(L, "");
    return 1;
  }
  n = strftime(buf, sizeof(buf), fmt, &tm);
  if (n == 0) return luaL_argerror(L, 2, "result too long");
  lua_pushlstring(L, buf, n);
  return 1;
}


/* Fields of a components table, in os.date("*t") names. */
static void push_components (lua_State *L, const struct tm *tm) {
  lua_createtable(L, 0, 9);
  lua_pushinteger(L, tm->tm_year + 1900); lua_setfield(L, -2, "year");
  lua_pushinteger(L, tm->tm_mon + 1); lua_setfield(L, -2, "month");
  lua_pushinteger(L, tm->tm_mday); lua_setfield(L, -2, "day");
  lua_pushinteger(L, tm->tm_hour); lua_setfield(L, -2, "hour");
  lua_pushinteger(L, tm->tm_min); lua_setfield(L, -2, "min");
  lua_pushinteger(L, tm->tm_sec); lua_setfield(L, -2, "sec");
  lua_pushinteger(L, tm->tm_wday + 1); lua_setfield(L, -2, "wday");
  lua_pushinteger(L, tm->tm_yday + 1); lua_setfield(L, -2, "yday");
  lua_pushboolean(L, tm->tm_isdst > 0); lua_setfield(L, -2, "isdst");
}


static int date_components (lua_State *L) {
  struct tm tm;
  time_t t = check_time(L, 1, NULL);
  breakdown(L, t, lua_toboolean(L, 2), &tm);
  push_components(L, &tm);
  return 1;
}


static int get_field (lua_State *L, int idx, const char *key, int def,
                      int required) {
  int isnum;
  lua_Integer v;
  int t = lua_getfield(L, idx, key);
  if (t == LUA_TNIL) {
    lua_pop(L, 1);
    if (required) return luaL_error(L, "field '%s' missing in date table", key);
    return def;
  }
  v = lua_tointegerx(L, -1, &isnum);
  lua_pop(L, 1);
  if (!isnum) return luaL_error(L, "field '%s' is not an integer", key);
  if (v < -100000 || v > 100000)
    return luaL_error(L, "field '%s' is out of range", key);
  return (int)v;
}


static int date_make (lua_State *L) {
  struct tm tm;
  int utc = lua_toboolean(L, 2);
  luaL_checktype(L, 1, LUA_TTABLE);
  memset(&tm, 0, sizeof(tm));
  tm.tm_year = get_field(L, 1, "year", 0, 1) - 1900;
  tm.tm_mon = get_field(L, 1, "month", 1, 0) - 1;
  tm.tm_mday = get_field(L, 1, "day", 1, 0);
  tm.tm_hour = get_field(L, 1, "hour", 0, 0);
  tm.tm_min = get_field(L, 1, "min", 0, 0);
  tm.tm_sec = get_field(L, 1, "sec", 0, 0);
  lua_pushinteger(L, (lua_Integer)assemble(L, &tm, utc));
  return 1;
}


static int days_in_month (int year, int month0) {
  static const int days[] = {31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31};
  int y = year + 1900;
  if (month0 == 1 && ((y % 4 == 0 && y % 100 != 0) || y % 400 == 0)) return 29;
  return days[month0];
}


/*
** Calendar arithmetic. Years, months, weeks and days move the date and
** keep the clock time (a month from January 31 is the last day of
** February); hours, minutes and seconds are exact durations.
*/
static int date_add (lua_State *L) {
  double frac;
  time_t t = check_time(L, 1, &frac);
  int utc = lua_toboolean(L, 3);
  struct tm tm;
  lua_Integer months, days;
  lua_Number seconds;
  luaL_checktype(L, 2, LUA_TTABLE);
  months = (lua_Integer)get_field(L, 2, "years", 0, 0) * 12 +
           get_field(L, 2, "months", 0, 0);
  days = (lua_Integer)get_field(L, 2, "weeks", 0, 0) * 7 +
         get_field(L, 2, "days", 0, 0);
  lua_getfield(L, 2, "hours");
  lua_getfield(L, 2, "minutes");
  lua_getfield(L, 2, "seconds");
  seconds = luaL_optnumber(L, -3, 0) * 3600 + luaL_optnumber(L, -2, 0) * 60 +
            luaL_optnumber(L, -1, 0);
  lua_pop(L, 3);
  if (months != 0 || days != 0) {
    int dim;
    breakdown(L, t, utc, &tm);
    {
      lua_Integer m = (lua_Integer)tm.tm_mon + months;
      lua_Integer y = (lua_Integer)tm.tm_year + (m >= 0 ? m / 12 : -((11 - m) / 12));
      m = ((m % 12) + 12) % 12;
      if (y < -1899 || y > 8099) return luaL_error(L, "date out of range");
      tm.tm_year = (int)y;
      tm.tm_mon = (int)m;
    }
    dim = days_in_month(tm.tm_year, tm.tm_mon);
    if (tm.tm_mday > dim) tm.tm_mday = dim;
    if (days < -3660000 || days > 3660000) return luaL_error(L, "date out of range");
    tm.tm_mday += (int)days;
    t = assemble(L, &tm, utc);
  }
  {
    lua_Number total = (lua_Number)t + frac + seconds;
    lua_Number whole = floor(total);
    push_time(L, (time_t)whole, (double)(total - whole));
  }
  return 1;
}


static int date_difference (lua_State *L) {
  lua_Number a = luaL_checknumber(L, 1);
  lua_Number b = luaL_checknumber(L, 2);
  static const char *const units[] = {"seconds", "minutes", "hours", "days", "weeks", NULL};
  static const lua_Number size[] = {1, 60, 3600, 86400, 604800};
  int unit = luaL_checkoption(L, 3, "seconds", units);
  lua_Number d = (a - b) / size[unit];
  if (d == floor(d) && fabs(d) < 9.0e15) lua_pushinteger(L, (lua_Integer)d);
  else lua_pushnumber(L, d);
  return 1;
}


static int date_start_of (lua_State *L) {
  static const char *const units[] = {"minute", "hour", "day", "week", "month", "year", NULL};
  time_t t = check_time(L, 1, NULL);
  int unit = luaL_checkoption(L, 2, NULL, units);
  int utc = lua_toboolean(L, 3);
  struct tm tm;
  breakdown(L, t, utc, &tm);
  tm.tm_sec = 0;
  if (unit >= 1) tm.tm_min = 0;
  if (unit >= 2) tm.tm_hour = 0;
  if (unit == 3) tm.tm_mday -= (tm.tm_wday + 6) % 7;   /* back to Monday */
  if (unit >= 4) tm.tm_mday = 1;
  if (unit == 5) tm.tm_mon = 0;
  lua_pushinteger(L, (lua_Integer)assemble(L, &tm, utc));
  return 1;
}


/*
** {======================================================
** Parsing
** =======================================================
*/

static int digits (const char **p, int n, int *out) {
  int v = 0, i;
  for (i = 0; i < n; i++) {
    if ((*p)[i] < '0' || (*p)[i] > '9') return 0;
    v = v * 10 + ((*p)[i] - '0');
  }
  *p += n;
  *out = v;
  return 1;
}


/*
** Parses ISO 8601: YYYY-MM-DD, optionally followed by T or a space and
** HH:MM[:SS[.fraction]], optionally followed by Z or +HH[:MM] / -HH[:MM].
** Without a zone the time is local (or UTC when 'utc' is set).
*/
static int parse_iso (lua_State *L, const char *s, int utc) {
  const char *p = s;
  struct tm tm;
  double frac = 0;
  int has_zone = 0;
  long offset = 0;
  time_t t;
  memset(&tm, 0, sizeof(tm));
  if (!digits(&p, 4, &tm.tm_year) || *p++ != '-' || !digits(&p, 2, &tm.tm_mon) ||
      *p++ != '-' || !digits(&p, 2, &tm.tm_mday))
    return 0;
  if (*p == 'T' || *p == 't' || (*p == ' ' && p[1] >= '0' && p[1] <= '9')) {
    p++;
    if (!digits(&p, 2, &tm.tm_hour) || *p++ != ':' || !digits(&p, 2, &tm.tm_min))
      return 0;
    if (*p == ':') {
      p++;
      if (!digits(&p, 2, &tm.tm_sec)) return 0;
      if (*p == '.' || *p == ',') {
        double scale = 0.1;
        p++;
        if (*p < '0' || *p > '9') return 0;
        while (*p >= '0' && *p <= '9') {
          frac += (*p - '0') * scale;
          scale /= 10;
          p++;
        }
      }
    }
    if (*p == 'Z' || *p == 'z') { has_zone = 1; p++; }
    else if (*p == '+' || *p == '-') {
      int sign = *p++ == '-' ? -1 : 1, hh, mm = 0;
      if (!digits(&p, 2, &hh)) return 0;
      if (*p == ':') p++;
      if (*p >= '0' && *p <= '9' && !digits(&p, 2, &mm)) return 0;
      has_zone = 1;
      offset = sign * (hh * 3600L + mm * 60L);
    }
  }
  if (*p != '\0') return 0;
  if (tm.tm_mon < 1 || tm.tm_mon > 12 || tm.tm_mday < 1 ||
      tm.tm_mday > days_in_month(tm.tm_year - 1900, tm.tm_mon - 1) ||
      tm.tm_hour > 24 || tm.tm_min > 59 || tm.tm_sec > 60)
    return 0;
  tm.tm_year -= 1900;
  tm.tm_mon -= 1;
  if (has_zone) t = assemble(L, &tm, 1) - offset;
  else t = assemble(L, &tm, utc);
  push_time(L, t, frac);
  return 1;
}


static int date_parse (lua_State *L) {
  const char *s = luaL_checkstring(L, 1);
  const char *fmt = luaL_optstring(L, 2, NULL);
  int utc = lua_toboolean(L, 3);
  if (fmt == NULL || strcmp(fmt, "iso") == 0) {
    if (parse_iso(L, s, utc)) return 1;
    lua_pushfstring(L, "'%s' is not an ISO 8601 date", s);
    return luart_fail(L, LUART_INVALID_DATA);
  }
  else {
    struct tm tm;
    const char *end;
    memset(&tm, 0, sizeof(tm));
    tm.tm_mday = 1;
    end = strptime(s, fmt, &tm);
    if (end == NULL || *end != '\0') {
      lua_pushfstring(L, "'%s' does not match the format '%s'", s, fmt);
      return luart_fail(L, LUART_INVALID_DATA);
    }
    lua_pushinteger(L, (lua_Integer)assemble(L, &tm, utc));
    return 1;
  }
}

/* }====================================================== */


int luart_open_date (lua_State *L) {
  static const luaL_Reg funcs[] = {
    {"now", date_now},
    {"clock", date_clock},
    {"iso", date_iso},
    {"format", date_format},
    {"parse", date_parse},
    {"components", date_components},
    {"make", date_make},
    {"add", date_add},
    {"difference", date_difference},
    {"start_of", date_start_of},
    {NULL, NULL}
  };
  luaL_newlib(L, funcs);
  return 1;
}
