/*
** luart.c
** Host runtime support for the embedded Lua interpreter. See luart.h.
*/

#define _POSIX_C_SOURCE 200809L
#define _XOPEN_SOURCE 700  /* realpath */

#include "luart.h"
#include "libs/luart_libs.h"
#include "lua/lstate.h"  /* for note_ignored: how a call's results are used */

#include <errno.h>
#include <limits.h>
#include <math.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#if defined(__APPLE__)
#include <TargetConditionals.h>
#endif

/* Named in errors from functions that cannot work in an app. */
#if defined(TARGET_OS_IPHONE) && TARGET_OS_IPHONE
#define LUART_PLATFORM "iOS"
#elif defined(__APPLE__)
#define LUART_PLATFORM "macOS"
#else
#define LUART_PLATFORM "this platform"
#endif


/* Instructions between checks of the cancellation flag and limits. */
#define LUART_HOOK_INTERVAL 1000

/* Internal abort reason: the script called os.exit. Execution ends
   without an error. */
#define LUART_EXITED ((luart_status)100)

/* At most this many results are reported back from one execution. */
#define LUART_MAX_RESULTS 200


struct luart_runtime {
  lua_State *L;

  /* memory accounting */
  size_t mem_used;
  size_t mem_limit;
  int mem_limit_hit;

  /* execution limits */
  uint64_t instr_limit;
  uint64_t instr_count;
  double time_limit;
  double deadline;
  double started;             /* when the script began, by 'uptime' */
  int active;                 /* an execution is in progress */
  int exited;                 /* the last one ended with os.exit */
  luart_status abort_reason;  /* non-zero once a limit stopped execution */
  atomic_int cancel_requested;

  /* host callbacks */
  luart_output_fn output;
  void *context;
  luart_module_fn module_provider;
  luart_host_fn host;

  /* warnings (lua_setwarnf) */
  int warn_on;
  int warn_cont;

  /* bundled library configuration */
  struct { char *path; int writable; } *roots;
  int nroots;
  char *home;  /* where relative paths start; NULL for the first root */
  int protects_scripts;
  /* the functions of 'io' and 'os' that change files: here, where a script
     cannot get at them */
  struct { lua_CFunction open, output, remove, rename; } unguarded;
  char *storage_path;         /* the script's own values */
  char *shared_storage_path;  /* those of all scripts */
  int shows_all_storage;      /* to the app, for its list of values */
  int has_modules;            /* some code has a module as its owner */
  char *shortcut_input;       /* NULL when there is none */
  size_t shortcut_input_len;

  /* details of the last error */
  char *err_message;
  char *err_traceback;
  char *err_source;
  int err_line;
  int err_incomplete;
};


static luart_runtime *getrt (lua_State *L) {
  return *(luart_runtime **)lua_getextraspace(L);
}


static double now_seconds (void) {
  struct timespec ts;
  clock_gettime(CLOCK_MONOTONIC, &ts);
  return (double)ts.tv_sec + (double)ts.tv_nsec * 1e-9;
}


/* Seconds on the clock of ProcessInfo.systemUptime, which the app's times of
   sounds, movements and touches are on. */
static double uptime (void) {
  struct timespec ts;
#if defined(__APPLE__)
  clock_gettime(CLOCK_UPTIME_RAW, &ts);
#else
  clock_gettime(CLOCK_MONOTONIC, &ts);
#endif
  return (double)ts.tv_sec + (double)ts.tv_nsec * 1e-9;
}


static char *dup_string (const char *s) {
  size_t n;
  char *d;
  if (s == NULL) return NULL;
  n = strlen(s) + 1;
  d = (char *)malloc(n);
  if (d != NULL) memcpy(d, s, n);
  return d;
}


static void emit (luart_runtime *rt, luart_stream stream,
                  const char *data, size_t length) {
  if (rt->output != NULL && length > 0)
    rt->output(rt->context, stream, data, length);
}


/*
** {======================================================
** Allocator with a memory limit
** =======================================================
*/

static void *rt_alloc (void *ud, void *ptr, size_t osize, size_t nsize) {
  luart_runtime *rt = (luart_runtime *)ud;
  size_t old = (ptr != NULL) ? osize : 0;
  void *block;
  if (nsize == 0) {
    free(ptr);
    rt->mem_used -= old;
    return NULL;
  }
  if (rt->mem_limit != 0 && nsize > old &&
      rt->mem_used - old + nsize > rt->mem_limit) {
    rt->mem_limit_hit = 1;
    return NULL;  /* Lua collects garbage and retries, or raises LUA_ERRMEM */
  }
  block = realloc(ptr, nsize);
  if (block == NULL) return NULL;
  rt->mem_used = rt->mem_used - old + nsize;
  return block;
}

/* }====================================================== */


/*
** {======================================================
** Count hook: cancellation, instruction and time limits
** =======================================================
*/

static const char *abort_message (luart_status reason) {
  switch (reason) {
    case LUART_CANCELLED: return "execution cancelled";
    case LUART_INSTRUCTION_LIMIT: return "instruction limit exceeded";
    case LUART_TIME_LIMIT: return "time limit exceeded";
    default:
      if (reason == LUART_EXITED) return "script exited";
      return "execution stopped";
  }
}


static void rt_hook (lua_State *L, lua_Debug *ar) {
  luart_runtime *rt = getrt(L);
  int count = lua_gethookcount(L);
  (void)ar;
  rt->instr_count += (uint64_t)count;
  if (!rt->active) {
    if (count != LUART_HOOK_INTERVAL)  /* left over from an earlier abort */
      lua_sethook(L, rt_hook, LUA_MASKCOUNT, LUART_HOOK_INTERVAL);
    return;
  }
  if (rt->abort_reason == 0) {
    if (atomic_load(&rt->cancel_requested))
      rt->abort_reason = LUART_CANCELLED;
    else if (rt->instr_limit != 0 && rt->instr_count > rt->instr_limit)
      rt->abort_reason = LUART_INSTRUCTION_LIMIT;
    else if (rt->deadline != 0 && now_seconds() > rt->deadline)
      rt->abort_reason = LUART_TIME_LIMIT;
  }
  if (rt->abort_reason != 0) {
    /* Check on every instruction from now on, so that a 'pcall' in the
       script cannot absorb the error and carry on. */
    if (count != 1) lua_sethook(L, rt_hook, LUA_MASKCOUNT, 1);
    lua_pushstring(L, abort_message(rt->abort_reason));
    lua_error(L);
  }
  else if (count != LUART_HOOK_INTERVAL)
    lua_sethook(L, rt_hook, LUA_MASKCOUNT, LUART_HOOK_INTERVAL);
}


int luart_keep_going (void *token) {
  luart_runtime *rt = getrt((lua_State *)token);
  if (!rt->active) return 1;
  if (rt->abort_reason != 0 || atomic_load(&rt->cancel_requested)) return 0;
  return !(rt->deadline != 0 && now_seconds() > rt->deadline);
}


void luart_check_stop (lua_State *L) {
  luart_runtime *rt = getrt(L);
  if (!rt->active) return;
  if (rt->abort_reason == 0) {
    if (atomic_load(&rt->cancel_requested))
      rt->abort_reason = LUART_CANCELLED;
    else if (rt->deadline != 0 && now_seconds() > rt->deadline)
      rt->abort_reason = LUART_TIME_LIMIT;
  }
  if (rt->abort_reason != 0) {
    lua_sethook(L, rt_hook, LUA_MASKCOUNT, 1);
    lua_pushstring(L, abort_message(rt->abort_reason));
    lua_error(L);
  }
}

/* }====================================================== */


/*
** {======================================================
** Output: print, io.write, io.stdout, io.stderr, warnings
** =======================================================
*/

#define STREAM_META "luart.stream"


static int rt_print (lua_State *L) {
  luart_runtime *rt = getrt(L);
  int n = lua_gettop(L);
  int i;
  luaL_Buffer b;
  size_t len;
  const char *s;
  luaL_buffinit(L, &b);
  for (i = 1; i <= n; i++) {
    if (i > 1) luaL_addchar(&b, '\t');
    luaL_tolstring(L, i, NULL);
    luaL_addvalue(&b);
  }
  luaL_addchar(&b, '\n');
  luaL_pushresult(&b);
  s = lua_tolstring(L, -1, &len);
  emit(rt, LUART_STDOUT, s, len);
  return 0;
}


static void write_args (lua_State *L, int first, luart_stream stream) {
  luart_runtime *rt = getrt(L);
  int n = lua_gettop(L);
  int i;
  for (i = first; i <= n; i++) {
    size_t len;
    const char *s = luaL_checklstring(L, i, &len);
    emit(rt, stream, s, len);
  }
}


static luart_stream *checkstream (lua_State *L, int idx) {
  return (luart_stream *)luaL_checkudata(L, idx, STREAM_META);
}


/* stream:write(...) */
static int stream_write (lua_State *L) {
  luart_stream *s = checkstream(L, 1);
  write_args(L, 2, *s);
  lua_settop(L, 1);
  return 1;
}


static int stream_ok (lua_State *L) {
  checkstream(L, 1);
  lua_pushboolean(L, 1);
  return 1;
}


static int stream_unsupported (lua_State *L) {
  checkstream(L, 1);
  luaL_pushfail(L);
  lua_pushliteral(L, "operation not supported on console streams");
  return 2;
}


static int stream_tostring (lua_State *L) {
  luart_stream *s = checkstream(L, 1);
  lua_pushstring(L, *s == LUART_STDOUT ? "file (stdout)" : "file (stderr)");
  return 1;
}


/*
** io functions that use the default output or accept a file. The default
** output is kept where liolib keeps it, but may also be a console stream,
** which liolib cannot handle. So each function here deals with console
** streams and leaves everything else to the original, its first upvalue.
*/
#define DEFAULT_OUTPUT "_IO_output"  /* IO_OUTPUT in liolib.c */


/* runs the original in this frame, so its errors name the right function */
static int original_io (lua_State *L) {
  return lua_tocfunction(L, lua_upvalueindex(1))(L);
}


/* pushes the default output if it is a console stream, else nothing */
static luart_stream *push_default_stream (lua_State *L) {
  luart_stream *s;
  lua_getfield(L, LUA_REGISTRYINDEX, DEFAULT_OUTPUT);
  s = (luart_stream *)luaL_testudata(L, -1, STREAM_META);
  if (s == NULL) lua_pop(L, 1);
  return s;
}


/* io.write(...) */
static int rt_io_write (lua_State *L) {
  luart_stream *s = push_default_stream(L);
  if (s == NULL) return original_io(L);
  lua_pop(L, 1);  /* still held by the registry */
  write_args(L, 1, *s);
  push_default_stream(L);
  return 1;
}


/* io.output([file]) */
static int rt_io_output (lua_State *L) {
  if (luaL_testudata(L, 1, STREAM_META) == NULL) return original_io(L);
  lua_settop(L, 1);
  lua_pushvalue(L, 1);
  lua_setfield(L, LUA_REGISTRYINDEX, DEFAULT_OUTPUT);
  return 1;
}


/* io.flush() */
static int rt_io_flush (lua_State *L) {
  if (push_default_stream(L) == NULL) return original_io(L);
  lua_pushboolean(L, 1);
  return 1;
}


/* io.close([file]) */
static int rt_io_close (lua_State *L) {
  if (lua_isnone(L, 1)) push_default_stream(L);
  if (luaL_testudata(L, 1, STREAM_META) == NULL) return original_io(L);
  return stream_unsupported(L);
}


/* io.type(value) */
static int rt_io_type (lua_State *L) {
  if (luaL_testudata(L, 1, STREAM_META) == NULL) return original_io(L);
  lua_pushliteral(L, "file");
  return 1;
}


/* makes the console the default output; expects the io table on top */
static void redirect_io (lua_State *L) {
  static const luaL_Reg functions[] = {
    {"write", rt_io_write},
    {"output", rt_io_output},
    {"flush", rt_io_flush},
    {"close", rt_io_close},
    {"type", rt_io_type},
    {NULL, NULL}
  };
  const luaL_Reg *f;
  for (f = functions; f->name != NULL; f++) {
    lua_getfield(L, -1, f->name);
    lua_pushcclosure(L, f->func, 1);
    lua_setfield(L, -2, f->name);
  }
  lua_getfield(L, LUA_REGISTRYINDEX, "luart.stdout");
  lua_setfield(L, LUA_REGISTRYINDEX, DEFAULT_OUTPUT);
}


static void new_stream (lua_State *L, luart_stream which) {
  luart_stream *s = (luart_stream *)lua_newuserdatauv(L, sizeof(*s), 0);
  *s = which;
  luaL_setmetatable(L, STREAM_META);
}


static void open_streams (lua_State *L) {
  static const luaL_Reg methods[] = {
    {"write", stream_write},
    {"flush", stream_ok},
    {"setvbuf", stream_ok},
    {"close", stream_unsupported},
    {"read", stream_unsupported},
    {"lines", stream_unsupported},
    {"seek", stream_unsupported},
    {NULL, NULL}
  };
  if (luaL_newmetatable(L, STREAM_META)) {
    luaL_newlib(L, methods);
    lua_setfield(L, -2, "__index");
    lua_pushcfunction(L, stream_tostring);
    lua_setfield(L, -2, "__tostring");
    lua_pushliteral(L, "FILE*");
    lua_setfield(L, -2, "__name");
  }
  lua_pop(L, 1);
  new_stream(L, LUART_STDOUT);
  lua_setfield(L, LUA_REGISTRYINDEX, "luart.stdout");
  new_stream(L, LUART_STDERR);
  lua_setfield(L, LUA_REGISTRYINDEX, "luart.stderr");
}


static void rt_warn (void *ud, const char *msg, int tocont) {
  luart_runtime *rt = (luart_runtime *)ud;
  if (!rt->warn_cont && *msg == '@') {  /* control message */
    if (strcmp(msg, "@on") == 0) rt->warn_on = 1;
    else if (strcmp(msg, "@off") == 0) rt->warn_on = 0;
    return;
  }
  if (rt->warn_on) {
    if (!rt->warn_cont)
      emit(rt, LUART_STDERR, "Lua warning: ", 13);
    emit(rt, LUART_STDERR, msg, strlen(msg));
    if (!tocont)
      emit(rt, LUART_STDERR, "\n", 1);
  }
  rt->warn_cont = tocont;
}


static int rt_panic (lua_State *L) {
  luart_runtime *rt = getrt(L);
  const char *msg = lua_tostring(L, -1);
  static const char prefix[] = "PANIC: unprotected error in call to Lua API: ";
  emit(rt, LUART_STDERR, prefix, sizeof(prefix) - 1);
  if (msg != NULL) emit(rt, LUART_STDERR, msg, strlen(msg));
  emit(rt, LUART_STDERR, "\n", 1);
  return 0;  /* Lua aborts */
}

/* }====================================================== */


/*
** {======================================================
** Modules supplied by the host
** =======================================================
*/

/* provide(name): the source and a file name for it, or nil and a message */
static int rt_provide (lua_State *L) {
  luart_runtime *rt = getrt(L);
  const char *name = luaL_checkstring(L, 1);
  char *source = NULL;
  size_t length = 0;
  if (rt->module_provider != NULL)
    source = rt->module_provider(rt->context, name, &length);
  if (source == NULL) {
    lua_pushnil(L);
    lua_pushfstring(L, "no module '%s' in project", name);
    return 2;
  }
  lua_pushlstring(L, source, length);
  free(source);
  lua_pushfstring(L, "%s.lua", luaL_gsub(L, name, ".", "/"));
  lua_replace(L, -2);  /* the name with slashes */
  return 2;
}

/* }====================================================== */


/*
** {======================================================
** Sandbox, applied after the libraries are opened
** =======================================================
*/

/*
** Makes a relative path absolute by prefixing the directory where these
** start (luart_set_home), so that 'io' and 'os' agree with
** 'files'. Absolute paths, and every path when no directory is
** permitted, are returned unchanged.
*/
static int rt_abspath (lua_State *L) {
  luart_runtime *rt = getrt(L);
  size_t len;
  const char *path = luaL_checklstring(L, 1, &len);
  if (rt->nroots == 0 || len == 0 || path[0] == '/') {
    lua_settop(L, 1);
    return 1;
  }
  lua_pushfstring(L, "%s/%s", luart_home(L), path);
  return 1;
}


static const char sandbox_script[] =
  "local abspath = ...\n"
  "local error, select, rawload, rawloadfile = error, select, load, loadfile\n"
  "local function unsupported(name)\n"
  "  return function() error(\"'\" .. name .. \"' is not supported\", 2) end\n"
  "end\n"
  /* only text chunks: binary chunks can crash the interpreter */
  "load = function(chunk, chunkname, mode, ...)\n"
  "  if select('#', ...) > 0 then return rawload(chunk, chunkname, 't', (...)) end\n"
  "  return rawload(chunk, chunkname, 't')\n"
  "end\n"
  "local function path(p)\n"
  "  if type(p) == 'string' then return abspath(p) end\n"
  "  return p\n"
  "end\n"
  "loadfile = function(filename, mode, ...)\n"
  "  filename = path(filename)\n"
  "  if select('#', ...) > 0 then return rawloadfile(filename, 't', (...)) end\n"
  "  return rawloadfile(filename, 't')\n"
  "end\n"
  "dofile = function(filename)\n"
  "  local f = assert(loadfile(filename))\n"
  "  return f()\n"
  "end\n"
  "if os then\n"
  "  local remove, rename = os.remove, os.rename\n"
  "  os.remove = function(name) return remove(path(name)) end\n"
  "  os.rename = function(a, b) return rename(path(a), path(b)) end\n"
  "end\n"
  "if io then\n"
  "  local open, lines, input, output = io.open, io.lines, io.input, io.output\n"
  "  io.open = function(name, ...) return open(path(name), ...) end\n"
  "  io.lines = function(name, ...) return lines(path(name), ...) end\n"
  "  io.input = function(f) return input(path(f)) end\n"
  "  io.output = function(f) return output(path(f)) end\n"
  "end\n"
  "if debug then debug.sethook = unsupported('debug.sethook') end\n"
  "if package then\n"
  "  package.loadlib = unsupported('package.loadlib')\n"
  "  package.cpath = ''\n"
  "  package.path = ''\n"
  "end\n";


/*
** os.exit ends the script, never the app: it stops execution like a
** cancellation, which a 'pcall' in the script cannot absorb, and the
** execution then counts as successful.
*/
static int rt_os_exit (lua_State *L) {
  luart_runtime *rt = getrt(L);
  rt->abort_reason = LUART_EXITED;
  /* Hooks belong to each thread: from a coroutine, stop the main thread
     too as soon as the error reaches it. */
  lua_sethook(L, rt_hook, LUA_MASKCOUNT, 1);
  if (L != rt->L) lua_sethook(rt->L, rt_hook, LUA_MASKCOUNT, 1);
  lua_pushstring(L, abort_message(LUART_EXITED));
  return lua_error(L);
}


/* Like a C library without a shell: os.execute() reports none. */
static int rt_os_execute (lua_State *L) {
  if (lua_isnoneornil(L, 1)) {
    lua_pushboolean(L, 0);
    return 1;
  }
  return luaL_error(L, "'os.execute' is not available on " LUART_PLATFORM
                       ": apps cannot run shell commands");
}


static int rt_io_popen (lua_State *L) {
  return luaL_error(L, "'io.popen' is not available on " LUART_PLATFORM
                       ": apps cannot run other programs");
}


/*
** Refuses a change to the file or directory that argument 'arg' names, as
** 'io' and 'os' report errors, if luart_script_guard says so. Returns the
** number of results, or 0 when the change is fine.
*/
static int refuse_change (lua_State *L, int arg, int whole) {
  const char *path = lua_tostring(L, arg);
  const char *why = path != NULL ? luart_script_guard(L, path, whole) : NULL;
  if (why == NULL) return 0;
  lua_pushnil(L);
  lua_pushfstring(L, "%s: %s", path, why);
  lua_pushinteger(L, EPERM);
  return 3;
}


static int rt_io_open (lua_State *L) {
  const char *mode = luaL_optstring(L, 2, "r");
  int n = strpbrk(mode, "wa+") != NULL ? refuse_change(L, 1, 0) : 0;
  return n != 0 ? n : getrt(L)->unguarded.open(L);
}


static int rt_io_set_output (lua_State *L) {
  if (refuse_change(L, 1, 0) != 0)
    return luaL_error(L, "%s", lua_tostring(L, -2));
  return getrt(L)->unguarded.output(L);
}


static int rt_os_remove (lua_State *L) {
  int n = refuse_change(L, 1, 0);
  return n != 0 ? n : getrt(L)->unguarded.remove(L);
}


static int rt_os_rename (lua_State *L) {
  int n = refuse_change(L, 1, 1);
  if (n == 0) n = refuse_change(L, 2, 0);
  return n != 0 ? n : getrt(L)->unguarded.rename(L);
}


/* Puts 'guard' in place of a function of the library on top of the stack,
   and returns that function. */
static lua_CFunction guard_function (lua_State *L, const char *name, lua_CFunction guard) {
  lua_CFunction old;
  lua_getfield(L, -1, name);
  old = lua_tocfunction(L, -1);
  lua_pop(L, 1);
  lua_pushcfunction(L, guard);
  lua_setfield(L, -2, name);
  return old;
}


typedef struct open_args {
  uint64_t libraries;
} open_args;


static int rt_open (lua_State *L) {
  static const struct {
    uint64_t flag;
    const char *name;
    lua_CFunction open;
  } libs[] = {
    {LUART_LIB_BASE, LUA_GNAME, luaopen_base},
    {LUART_LIB_PACKAGE, LUA_LOADLIBNAME, luaopen_package},
    {LUART_LIB_COROUTINE, LUA_COLIBNAME, luaopen_coroutine},
    {LUART_LIB_TABLE, LUA_TABLIBNAME, luaopen_table},
    {LUART_LIB_IO, LUA_IOLIBNAME, luaopen_io},
    {LUART_LIB_OS, LUA_OSLIBNAME, luaopen_os},
    {LUART_LIB_STRING, LUA_STRLIBNAME, luaopen_string},
    {LUART_LIB_MATH, LUA_MATHLIBNAME, luaopen_math},
    {LUART_LIB_UTF8, LUA_UTF8LIBNAME, luaopen_utf8},
    {LUART_LIB_DEBUG, LUA_DBLIBNAME, luaopen_debug},
    {LUART_LIB_JSON, "json", luart_open_json},
    {LUART_LIB_STORAGE, "storage", luart_open_storage},
    {LUART_LIB_FILES, "files", luart_open_files},
    {LUART_LIB_ZIP, "zip", luart_open_zip},
    {LUART_LIB_REGEX, "regex", luart_open_regex},
    {LUART_LIB_DATE, "date", luart_open_date},
    {LUART_LIB_CRYPTO, "crypto", luart_open_crypto},
    {LUART_LIB_HTTP, "http", luart_open_http},
    {LUART_LIB_SQLITE, "sqlite", luart_open_sqlite},
    {LUART_LIB_CLIPBOARD, "clipboard", luart_open_clipboard},
    {LUART_LIB_NOTIFICATIONS, "notifications", luart_open_notifications},
    {LUART_LIB_UI, "ui", luart_open_ui},
    {LUART_LIB_SHORTCUTS, "shortcuts", luart_open_shortcuts},
    {LUART_LIB_GRAPHICS, "graphics", luart_open_graphics},
    {LUART_LIB_HOMEKIT, "homekit", luart_open_homekit},
    {LUART_LIB_SMART_HOME, "smart_home", luart_open_smart_home},
    /* after 'ui', whose widgets it takes */
    {LUART_LIB_WIDGETS, "widgets", luart_open_widgets},
    /* after 'graphics' and 'ui', which show their graphs and the camera */
    {LUART_LIB_SENSORS, "sensors", luart_open_sensors},
    {LUART_LIB_SOUND, "sound", luart_open_sound},
    {LUART_LIB_CAMERA, "camera", luart_open_camera},
    {LUART_LIB_NEARBY, "nearby", luart_open_nearby},
    {LUART_LIB_BLUETOOTH, "bluetooth", luart_open_bluetooth},
    {LUART_LIB_APP, "app", luart_open_app},
    {LUART_LIB_SECRETS, "secrets", luart_open_secrets},
    {LUART_LIB_HAPTICS, "haptics", luart_open_haptics},
    {LUART_LIB_MUSIC, "music", luart_open_music},
    {LUART_LIB_SPEECH, "speech", luart_open_speech},
    {LUART_LIB_LOCATION, "location", luart_open_location},
    {LUART_LIB_CALENDAR, "calendar", luart_open_calendar},
    {LUART_LIB_TIMERS, "timers", luart_open_timers},
    {LUART_LIB_VISION, "vision", luart_open_vision},
    {LUART_LIB_SOCKET, "socket", luart_open_socket},
    {LUART_LIB_WEBSOCKET, "websocket", luart_open_websocket},
    {LUART_LIB_MQTT, "mqtt", luart_open_mqtt},
    {LUART_LIB_WEBSERVER, "webserver", luart_open_webserver},
    {LUART_LIB_BONJOUR, "bonjour", luart_open_bonjour},
    /* after 'sensors', 'sound', 'camera', 'vision' and 'homekit', which it
       listens to */
    {LUART_LIB_TRIGGER, "trigger", luart_open_trigger},
  };
  open_args *args = (open_args *)lua_touserdata(L, 1);
  uint64_t libraries = args->libraries | LUART_LIB_BASE;
  size_t i;
  for (i = 0; i < sizeof(libs) / sizeof(libs[0]); i++) {
    if (libs[i].flag == LUART_LIB_JSON) {  /* the first of ours */
      lua_getglobal(L, "error");
      lua_setfield(L, LUA_REGISTRYINDEX, "luart.error");
      lua_pushcfunction(L, luart_script_error);
      lua_setglobal(L, "error");
    }
    if (libraries & libs[i].flag) {
      luaL_requiref(L, libs[i].name, libs[i].open, 1);
      luart_tell_renamed(L, libs[i].name);
      if (libs[i].flag >= LUART_LIB_JSON)
        luart_name_arguments(L, libs[i].name, '.');
      lua_pop(L, 1);
    }
  }
  lua_getfield(L, LUA_REGISTRYINDEX, "luart.error");
  lua_setglobal(L, "error");
  open_streams(L);
  lua_pushcfunction(L, rt_print);
  lua_setglobal(L, "print");
  if (libraries & LUART_LIB_IO) {
    lua_getglobal(L, LUA_IOLIBNAME);
    getrt(L)->unguarded.open = guard_function(L, "open", rt_io_open);
    getrt(L)->unguarded.output = guard_function(L, "output", rt_io_set_output);
    redirect_io(L);  /* after that, as it keeps the functions it replaces */
    lua_getfield(L, LUA_REGISTRYINDEX, "luart.stdout");
    lua_setfield(L, -2, "stdout");
    lua_getfield(L, LUA_REGISTRYINDEX, "luart.stderr");
    lua_setfield(L, -2, "stderr");
    lua_pushcfunction(L, rt_io_popen);
    lua_setfield(L, -2, "popen");
    lua_pop(L, 1);
  }
  if (libraries & LUART_LIB_OS) {
    lua_getglobal(L, LUA_OSLIBNAME);
    lua_pushcfunction(L, rt_os_exit);
    lua_setfield(L, -2, "exit");
    lua_pushcfunction(L, rt_os_execute);
    lua_setfield(L, -2, "execute");
    getrt(L)->unguarded.remove = guard_function(L, "remove", rt_os_remove);
    getrt(L)->unguarded.rename = guard_function(L, "rename", rt_os_rename);
    lua_pop(L, 1);
  }
  if (luaL_loadbufferx(L, sandbox_script, sizeof(sandbox_script) - 1,
                       "=sandbox", "t") != LUA_OK)
    return lua_error(L);
  lua_pushcfunction(L, rt_abspath);
  lua_call(L, 1, 0);
  /* last, as modules start with the globals that are there now */
  if (libraries & LUART_LIB_PACKAGE) luart_open_modules(L, rt_provide);
  return 0;
}


luart_runtime *luart_new (uint64_t libraries, size_t memory_limit,
                          luart_output_fn output, void *context) {
  luart_runtime *rt = (luart_runtime *)calloc(1, sizeof(luart_runtime));
  lua_State *L;
  open_args args;
  if (rt == NULL) return NULL;
  atomic_init(&rt->cancel_requested, 0);
  rt->output = output;
  rt->context = context;
  rt->err_line = -1;
  rt->started = uptime();
  L = lua_newstate(rt_alloc, rt);
  if (L == NULL) {
    free(rt);
    return NULL;
  }
  rt->L = L;
  *(luart_runtime **)lua_getextraspace(L) = rt;
  lua_atpanic(L, rt_panic);
  lua_setwarnf(L, rt_warn, rt);
  lua_gc(L, LUA_GCGEN, 0, 0);  /* generational mode, as the standalone lua */
  lua_sethook(L, rt_hook, LUA_MASKCOUNT, LUART_HOOK_INTERVAL);
  rt->mem_limit = memory_limit;
  args.libraries = libraries;
  lua_pushcfunction(L, rt_open);
  lua_pushlightuserdata(L, &args);
  if (lua_pcall(L, 1, 0, 0) != LUA_OK) {
    luart_close(rt);
    return NULL;
  }
  return rt;
}


void luart_close (luart_runtime *rt) {
  if (rt == NULL) return;
  rt->active = 0;
  if (rt->L != NULL) lua_close(rt->L);
  free(rt->err_message);
  free(rt->err_traceback);
  free(rt->err_source);
  luart_clear_file_roots(rt);
  free(rt->home);
  free(rt->storage_path);
  free(rt->shared_storage_path);
  free(rt->shortcut_input);
  free(rt);
}


/*
** {======================================================
** Bundled library configuration
** =======================================================
*/

void luart_clear_file_roots (luart_runtime *rt) {
  int i;
  for (i = 0; i < rt->nroots; i++) free(rt->roots[i].path);
  free(rt->roots);
  rt->roots = NULL;
  rt->nroots = 0;
}


int luart_add_file_root (luart_runtime *rt, const char *path, int writable) {
  char resolved[PATH_MAX];
  char *copy;
  size_t len;
  void *grown;
  if (realpath(path, resolved) == NULL) {
    if (strlen(path) >= sizeof(resolved)) return 0;
    strcpy(resolved, path);
  }
  len = strlen(resolved);
  while (len > 1 && resolved[len - 1] == '/') resolved[--len] = '\0';
  copy = dup_string(resolved);
  grown = realloc(rt->roots, sizeof(rt->roots[0]) * (size_t)(rt->nroots + 1));
  if (copy == NULL || grown == NULL) {
    free(copy);
    if (grown != NULL) rt->roots = grown;
    return 0;
  }
  rt->roots = grown;
  rt->roots[rt->nroots].path = copy;
  rt->roots[rt->nroots].writable = writable;
  rt->nroots++;
  return 1;
}


void luart_set_home (luart_runtime *rt, const char *path) {
  free(rt->home);
  rt->home = dup_string(path);
}


void luart_set_protects_scripts (luart_runtime *rt, int protects) {
  rt->protects_scripts = protects;
}


void luart_set_storage_path (luart_runtime *rt, const char *path,
                             const char *shared_path) {
  free(rt->storage_path);
  free(rt->shared_storage_path);
  rt->storage_path = dup_string(path);
  rt->shared_storage_path = dup_string(shared_path);
}


int luart_set_shortcut_input (luart_runtime *rt, const char *text,
                               size_t length) {
  char *copy = NULL;
  if (text != NULL) {
    copy = (char *)malloc(length + 1);
    if (copy == NULL) return 0;
    memcpy(copy, text, length);
    copy[length] = '\0';
  }
  free(rt->shortcut_input);
  rt->shortcut_input = copy;
  rt->shortcut_input_len = length;
  return 1;
}


static _Atomic(luart_regex_fn) regex_engine = NULL;

void luart_set_regex_engine (luart_regex_fn engine) {
  atomic_store(&regex_engine, engine);
}

luart_regex_fn luart_regex_engine (void) {
  return atomic_load(&regex_engine);
}


int luart_file_root_count (lua_State *L) {
  return getrt(L)->nroots;
}


const char *luart_file_root (lua_State *L, int i, int *writable) {
  luart_runtime *rt = getrt(L);
  if (i < 0 || i >= rt->nroots) return NULL;
  if (writable != NULL) *writable = rt->roots[i].writable;
  return rt->roots[i].path;
}


const char *luart_home (lua_State *L) {
  luart_runtime *rt = getrt(L);
  const char *home = luart_module_home(L);
  if (home != NULL) return home;
  return rt->home != NULL ? rt->home : luart_file_root(L, 0, NULL);
}


int luart_protects_scripts (lua_State *L) {
  return getrt(L)->protects_scripts;
}


const char *luart_storage_file (lua_State *L, int shared) {
  luart_runtime *rt = getrt(L);
  return shared ? rt->shared_storage_path : rt->storage_path;
}


void luart_set_shows_all_storage (luart_runtime *rt, int shows) {
  rt->shows_all_storage = shows;
}


int luart_shows_all_storage (lua_State *L) {
  return getrt(L)->shows_all_storage;
}


void luart_note_modules (lua_State *L) {
  getrt(L)->has_modules = 1;
}


int luart_has_modules (lua_State *L) {
  return getrt(L)->has_modules;
}


const char *luart_shortcut_input (lua_State *L, size_t *length) {
  luart_runtime *rt = getrt(L);
  *length = rt->shortcut_input_len;
  return rt->shortcut_input;
}


void luart_set_host (luart_runtime *rt, luart_host_fn host) {
  rt->host = host;
}


/* Moves the host's answer into Lua strings, so that nothing leaks when a
   later step raises an error. */
static int host_answer (lua_State *L) {
  luart_host_call *call = (luart_host_call *)lua_touserdata(L, 1);
  lua_pushlstring(L, call->result != NULL ? call->result : "", call->result_length);
  if (call->result_payload != NULL)
    lua_pushlstring(L, call->result_payload, call->result_payload_length);
  else
    lua_pushnil(L);
  return 2;
}


/*
** The codes of the failures that functions return, for all libraries. The
** same list is LuaFailureCode in Swift; a test compares them.
*/
static const char *const failure_codes[] = {
  LUART_PERMISSION_DENIED, LUART_UNAVAILABLE, LUART_UNSUPPORTED, LUART_TIMEOUT,
  LUART_NOT_FOUND, LUART_CONNECTION_FAILED, LUART_DISCONNECTED,
  LUART_INVALID_DATA, LUART_READ_FAILED, LUART_WRITE_FAILED, LUART_BUSY,
  LUART_ALREADY_EXISTS, LUART_FAILED, NULL
};

const char *luart_failure_code (int i) {
  int n = (int)(sizeof(failure_codes) / sizeof(failure_codes[0])) - 1;
  return i >= 0 && i < n ? failure_codes[i] : NULL;
}


/* Registry key of the notes written in this execution, by their text. */
#define NOTES_KEY "luart.notes"
#define MOST_NOTES 100


/* Is this a function of the bundled libraries that are written in Lua? Their
   chunks have names such as "=sound"; the app gives scripts "@main.lua" or
   "=main", so the names are compared. */
int luart_is_library (const CallInfo *ci) {
  static const char *const names[] = {
    "=accessories", "=app", "=bluetooth", "=bonjour", "=calendar", "=camera",
    "=graphics", "=haptics", "=homekit", "=location", "=mqtt", "=music",
    "=nearby", "=network", "=secrets", "=sensing", "=sensors", "=smart_home",
    "=socket", "=sound", "=speech", "=timers", "=trigger", "=ui", "=vision",
    "=webserver", "=websocket", "=widgets", NULL
  };
  const TString *source;
  int i;
  if (!isLua(ci)) {
    const TValue *f = s2v(ci->func.p);
    return ttisCclosure(f) && luart_stands_in(clCvalue(f)->f);
  }
  source = clLvalue(s2v(ci->func.p))->p->source;
  if (source == NULL) return 0;
  for (i = 0; names[i] != NULL; i++)
    if (strcmp(getstr(source), names[i]) == 0) return 1;
  return 0;
}


/*
** Tells the user about the failure, whose reason is on top of the stack, when
** the script called the library's function as a statement: then nobody would
** know. Leaves the stack as it is.
*/
static void note_ignored (lua_State *L) {
  luart_runtime *rt = getrt(L);
  CallInfo *ci = L->ci;
  lua_Debug ar;
  const char *text;
  size_t length;
  int top = lua_gettop(L), count;
  /* the function that the script called */
  while (ci->previous != NULL && luart_is_library(ci->previous)) ci = ci->previous;
  if (ci->nresults != 0 || ci->previous == NULL || !isLua(ci->previous)) return;
  memset(&ar, 0, sizeof(ar));
  ar.i_ci = ci->previous;
  lua_getinfo(L, "Sl", &ar);
  text = lua_pushfstring(L, "%s:%d: %s (the script goes on)\n", ar.short_src,
                         ar.currentline, lua_tostring(L, top));
  /* once is enough, in a loop too */
  luaL_getsubtable(L, LUA_REGISTRYINDEX, NOTES_KEY);
  lua_rawgeti(L, -1, 1);
  count = (int)lua_tointeger(L, -1);
  lua_pop(L, 1);
  lua_pushvalue(L, top + 1);
  if (count < MOST_NOTES && lua_rawget(L, -2) == LUA_TNIL) {
    lua_pushinteger(L, count + 1);
    lua_rawseti(L, top + 2, 1);
    lua_pushvalue(L, top + 1);
    lua_pushboolean(L, 1);
    lua_rawset(L, top + 2);
    text = lua_tolstring(L, top + 1, &length);
    emit(rt, LUART_STDERR, text, length);
  }
  lua_settop(L, top);
}


void luart_note (lua_State *L) {
  luaL_where(L, 1);
  lua_insert(L, -2);
  lua_concat(L, 2);
  luart_tell(L);
}


void luart_tell (lua_State *L) {
  size_t length;
  const char *text;
  lua_pushliteral(L, "\n");
  lua_concat(L, 2);
  text = lua_tolstring(L, -1, &length);
  emit(getrt(L), LUART_STDERR, text, length);
  lua_pop(L, 1);
}


int luart_fail (lua_State *L, const char *code) {
  int i;
  for (i = 0; failure_codes[i] != NULL; i++)
    if (strcmp(code, failure_codes[i]) == 0) break;
  if (failure_codes[i] == NULL)
    return luaL_error(L, "'%s' is not a failure code", code);
  luaL_checkstack(L, 10, NULL);
  if (lua_type(L, -1) != LUA_TSTRING) luaL_tolstring(L, -1, NULL);
  note_ignored(L);
  lua_pushnil(L);
  lua_insert(L, -2);
  lua_pushstring(L, failure_codes[i]);
  return 3;
}


int luart_host_failed (lua_State *L) {
  if (lua_isnil(L, -1)) {
    lua_pop(L, 1);
    luaL_where(L, 1);
    lua_insert(L, -2);
    lua_concat(L, 2);
    return lua_error(L);
  }
  {
    const char *code = lua_tostring(L, -1);
    lua_insert(L, -2);  /* keeps the code's text alive */
    return luart_fail(L, code);
  }
}


int luart_script_fail (lua_State *L) {
  const char *code = luaL_checkstring(L, 2);
  luaL_checkany(L, 1);
  lua_settop(L, 2);
  lua_insert(L, 1);
  return luart_fail(L, code);
}


int luart_host_request (lua_State *L, const char *payload, size_t length) {
  luart_runtime *rt = getrt(L);
  luart_host_call call;
  int status, request;
  const char *module = luart_module_name(L);
  if (rt->host == NULL) {
    lua_pop(L, 1);
    lua_pushliteral(L, "not available in this app");
    lua_pushliteral(L, LUART_UNAVAILABLE);
    return 0;
  }
  /* encode the request */
  request = lua_gettop(L);
  if (module != NULL) {  /* what it asks for is for itself */
    lua_pushstring(L, module);
    lua_setfield(L, request, "module");
  }
  lua_pushcfunction(L, luart_json_encode);
  lua_pushvalue(L, request);
  lua_call(L, 1, 1);
  lua_remove(L, request);
  memset(&call, 0, sizeof(call));
  call.request = lua_tolstring(L, -1, &call.request_length);
  call.payload = payload;
  call.payload_length = length;
  call.keep_going = luart_keep_going;
  call.token = L;
  rt->host(rt->context, &call);
  lua_pop(L, 1);  /* request text */
  lua_pushcfunction(L, host_answer);
  lua_pushlightuserdata(L, &call);
  status = lua_pcall(L, 1, 2, 0);
  free(call.result);
  free(call.result_payload);
  if (status != LUA_OK) lua_error(L);
  luart_check_stop(L);
  /* stack: answer text, payload */
  lua_pushcfunction(L, luart_json_decode);
  lua_pushvalue(L, -3);
  if (lua_pcall(L, 1, 1, 0) != LUA_OK || lua_type(L, -1) != LUA_TTABLE) {
    lua_pop(L, 3);
    lua_pushliteral(L, "the app gave an unreadable answer");
    lua_pushliteral(L, LUART_INVALID_DATA);
    return 0;
  }
  lua_remove(L, -3);  /* answer text */
  /* stack: payload, answer */
  if (lua_getfield(L, -1, "error") == LUA_TSTRING) {
    lua_replace(L, -3);
    lua_getfield(L, -1, "code");  /* nil when the script is to blame */
    lua_replace(L, -2);
    return 0;
  }
  lua_pop(L, 1);
  lua_getfield(L, -1, "value");
  lua_replace(L, -2);  /* value replaces answer */
  lua_insert(L, -2);   /* value, payload */
  return 1;
}

/* }====================================================== */


lua_State *luart_state (luart_runtime *rt) { return rt->L; }

void luart_set_module_provider (luart_runtime *rt, luart_module_fn provider) {
  rt->module_provider = provider;
}

void luart_set_memory_limit (luart_runtime *rt, size_t limit) {
  rt->mem_limit = limit;
}

size_t luart_memory_used (luart_runtime *rt) { return rt->mem_used; }

void luart_set_instruction_limit (luart_runtime *rt, uint64_t instructions) {
  rt->instr_limit = instructions;
}

void luart_set_started (luart_runtime *rt, double seconds) {
  rt->started = seconds;
}


static double rounded (double v) { return floor(v * 10000 + 0.5) / 10000; }

int luart_script_clock (lua_State *L) {
  struct timespec ts;
  double elapsed = uptime() - getrt(L)->started;
  double then = luaL_optnumber(L, 1, elapsed);
  clock_gettime(CLOCK_REALTIME, &ts);
  lua_pushnumber(L, rounded((double)ts.tv_sec + (double)ts.tv_nsec * 1e-9 - (elapsed - then)));
  lua_pushnumber(L, rounded(then));
  return 2;
}


void luart_set_time_limit (luart_runtime *rt, double seconds) {
  rt->time_limit = seconds > 0 ? seconds : 0;
}

void luart_cancel (luart_runtime *rt) {
  atomic_store(&rt->cancel_requested, 1);
}

void luart_reset_cancel (luart_runtime *rt) {
  atomic_store(&rt->cancel_requested, 0);
}

int luart_cancel_requested (luart_runtime *rt) {
  return atomic_load(&rt->cancel_requested);
}

uint64_t luart_instruction_count (luart_runtime *rt) {
  return rt->instr_count;
}


static int rt_set_path (lua_State *L) {
  const char *path = (const char *)lua_touserdata(L, 1);
  if (lua_getglobal(L, LUA_LOADLIBNAME) == LUA_TTABLE) {
    lua_pushstring(L, path);
    lua_setfield(L, -2, "path");
  }
  return 0;
}


void luart_set_module_path (luart_runtime *rt, const char *path) {
  lua_State *L = rt->L;
  if (!lua_checkstack(L, 3)) return;
  lua_pushcfunction(L, rt_set_path);
  lua_pushlightuserdata(L, (void *)(path != NULL ? path : ""));
  if (lua_pcall(L, 1, 0, 0) != LUA_OK)
    lua_pop(L, 1);
}


/*
** {======================================================
** Execution
** =======================================================
*/

static void clear_error (luart_runtime *rt) {
  free(rt->err_message);
  free(rt->err_traceback);
  free(rt->err_source);
  rt->err_message = rt->err_traceback = rt->err_source = NULL;
  rt->err_line = -1;
  rt->err_incomplete = 0;
}


static void set_error_message (luart_runtime *rt, const char *msg) {
  free(rt->err_message);
  rt->err_message = dup_string(msg != NULL ? msg : "unknown error");
}


/*
** Splits "source:line: message" into its source and line, as Lua formats
** syntax errors and errors raised with position information.
*/
static void parse_location (luart_runtime *rt, const char *msg) {
  const char *p;
  if (msg == NULL) return;
  for (p = msg; *p != '\0' && *p != '\n'; p++) {
    if (*p == ':' && p > msg && p[1] >= '0' && p[1] <= '9') {
      const char *q = p + 1;
      int line = 0;
      while (*q >= '0' && *q <= '9') line = line * 10 + (*q++ - '0');
      if (q[0] == ':' && q[1] == ' ') {
        size_t n = (size_t)(p - msg);
        free(rt->err_source);
        rt->err_source = (char *)malloc(n + 1);
        if (rt->err_source != NULL) {
          memcpy(rt->err_source, msg, n);
          rt->err_source[n] = '\0';
        }
        rt->err_line = line;
        return;
      }
    }
  }
}


/*
** Message handler for runtime errors: records the message, the location of
** the error and a traceback.
*/
static int rt_msgh (lua_State *L) {
  luart_runtime *rt = getrt(L);
  const char *msg = lua_tostring(L, 1);
  lua_Debug ar;
  int level;
  int found = 0;
  if (msg == NULL) {
    if (luaL_callmeta(L, 1, "__tostring") && lua_type(L, -1) == LUA_TSTRING)
      msg = lua_tostring(L, -1);
    else
      msg = lua_pushfstring(L, "(error object is a %s value)",
                            luaL_typename(L, 1));
  }
  set_error_message(rt, msg);
  /* Prefer the frame that the message itself names (error levels), then
     the innermost Lua frame. */
  for (level = 1; lua_getstack(L, level, &ar); level++) {
    lua_getinfo(L, "Sl", &ar);
    if (ar.currentline > 0) {
      size_t n = strlen(ar.short_src);
      int matches = strncmp(msg, ar.short_src, n) == 0 && msg[n] == ':';
      if (matches) {
        const char *q = msg + n + 1;
        int line = 0;
        while (*q >= '0' && *q <= '9') line = line * 10 + (*q++ - '0');
        matches = (line == ar.currentline && *q == ':');
      }
      if (!found || matches) {
        free(rt->err_source);
        rt->err_source = dup_string(ar.short_src);
        rt->err_line = ar.currentline;
        found = 1;
      }
      if (matches) break;
    }
  }
  if (!found) parse_location(rt, msg);
  luaL_traceback(L, L, msg, 1);
  free(rt->err_traceback);
  rt->err_traceback = dup_string(lua_tostring(L, -1));
  return 1;
}


typedef struct load_args {
  const char *code;
  size_t length;
  const char *chunkname;
  int repl;
  int status;
} load_args;


/* Notes that the function on top of the stack is the script's. */
static void own_script (lua_State *L) {
  lua_pushvalue(L, -1);
  lua_pushboolean(L, 0);
  luart_own_function(L);
}


/* Compiles the code; leaves the function, or the error message. */
static int rt_load (lua_State *L) {
  load_args *args = (load_args *)lua_touserdata(L, 1);
  if (args->repl) {
    const char *expr = lua_pushfstring(L, "return %s;", args->code);
    if (luaL_loadbufferx(L, expr, strlen(expr), args->chunkname, "t")
        == LUA_OK) {
      args->status = LUA_OK;
      own_script(L);
      return 1;
    }
    lua_pop(L, 2);
  }
  args->status = luaL_loadbufferx(L, args->code, args->length,
                                  args->chunkname, "t");
  if (args->status == LUA_OK) own_script(L);
  return 1;
}


/* Converts each argument with __tostring (or, with the upvalue set, without
   running any Lua code). */
static int rt_tostring_all (lua_State *L) {
  int raw = lua_toboolean(L, lua_upvalueindex(1));
  int n = lua_gettop(L);
  int i;
  luaL_checkstack(L, n, "too many results");
  for (i = 1; i <= n; i++) {
    if (!raw)
      luaL_tolstring(L, i, NULL);
    else switch (lua_type(L, i)) {
      case LUA_TNIL:
        lua_pushliteral(L, "nil");
        break;
      case LUA_TBOOLEAN:
        lua_pushstring(L, lua_toboolean(L, i) ? "true" : "false");
        break;
      case LUA_TNUMBER: case LUA_TSTRING:
        lua_pushvalue(L, i);
        lua_tolstring(L, -1, NULL);  /* converts the copy in place */
        break;
      default:
        lua_pushfstring(L, "%s: %p", luaL_typename(L, i), lua_topointer(L, i));
        break;
    }
  }
  return n;
}


static luart_status status_from (luart_runtime *rt, int status) {
  switch (status) {
    case LUA_OK: return LUART_OK;
    case LUA_ERRSYNTAX: return LUART_SYNTAX_ERROR;
    case LUA_ERRMEM:
      return rt->mem_limit_hit ? LUART_MEMORY_LIMIT : LUART_OUT_OF_MEMORY;
    case LUA_ERRERR:
      return rt->abort_reason ? rt->abort_reason : LUART_ERROR_IN_HANDLER;
    default:
      return rt->abort_reason ? rt->abort_reason : LUART_RUNTIME_ERROR;
  }
}


static void finish (luart_runtime *rt) {
  rt->active = 0;
  rt->abort_reason = 0;
  rt->deadline = 0;
  lua_sethook(rt->L, rt_hook, LUA_MASKCOUNT, LUART_HOOK_INTERVAL);
}


/* Starts an execution: clears the last error and starts the limits. */
static void begin (luart_runtime *rt) {
  clear_error(rt);
  rt->instr_count = 0;
  rt->mem_limit_hit = 0;
  rt->abort_reason = 0;
  rt->exited = 0;
  rt->deadline = rt->time_limit > 0 ? now_seconds() + rt->time_limit : 0;
  rt->active = 1;
  lua_sethook(rt->L, rt_hook, LUA_MASKCOUNT, LUART_HOOK_INTERVAL);
}


/*
** Registry keys: event dispatchers by library name, and a list of idle
** functions.
*/
#define DISPATCH_KEY "luart.dispatch"
#define IDLE_KEY "luart.idle"


void luart_set_events (lua_State *L, const char *library) {
  luaL_getsubtable(L, LUA_REGISTRYINDEX, IDLE_KEY);
  lua_insert(L, -2);
  lua_rawseti(L, -2, (lua_Integer)lua_rawlen(L, -2) + 1);
  lua_pop(L, 1);
  luaL_getsubtable(L, LUA_REGISTRYINDEX, DISPATCH_KEY);
  lua_insert(L, -2);
  lua_setfield(L, -2, library);
  lua_pop(L, 1);
}


/*
** Calls the libraries' idle functions, if any, with the message handler at
** 'msgh'. Returns a lua_pcall status.
*/
static int run_idle (luart_runtime *rt, int msgh) {
  lua_State *L = rt->L;
  int status = LUA_OK;
  lua_Integer i;
  if (lua_getfield(L, LUA_REGISTRYINDEX, IDLE_KEY) != LUA_TTABLE) {
    lua_pop(L, 1);
    return LUA_OK;
  }
  for (i = 1; status == LUA_OK; i++) {
    if (lua_rawgeti(L, -1, i) != LUA_TFUNCTION) {
      lua_pop(L, 1);
      break;
    }
    status = lua_pcall(L, 0, 0, msgh);
  }
  if (status == LUA_OK) lua_pop(L, 1);
  else lua_remove(L, -2);  /* keeps the error message */
  return status;
}


/*
** Ends an execution whose code failed with 'status' (or called os.exit),
** recording the error details, and empties the stack down to 'base'.
*/
static luart_status failed (luart_runtime *rt, int status, int base) {
  lua_State *L = rt->L;
  luart_status result;
  if (rt->abort_reason == LUART_EXITED) {  /* os.exit: not an error */
    clear_error(rt);
    lua_settop(L, base);
    finish(rt);
    rt->exited = 1;
    return LUART_OK;
  }
  result = status_from(rt, status);
  if (result == LUART_MEMORY_LIMIT)
    set_error_message(rt, "memory limit exceeded");
  else if (result == LUART_CANCELLED || result == LUART_INSTRUCTION_LIMIT ||
           result == LUART_TIME_LIMIT)
    set_error_message(rt, abort_message(result));
  else if (status != LUA_ERRRUN || rt->err_message == NULL)
    set_error_message(rt, lua_tostring(L, -1));
  lua_settop(L, base);
  finish(rt);
  return result;
}


luart_status luart_execute (luart_runtime *rt, const char *code,
                            size_t length, const char *chunkname, int repl,
                            int *nresults) {
  lua_State *L = rt->L;
  int base = lua_gettop(L);
  int status;
  int nres;
  luart_status result;
  load_args args;

  *nresults = 0;
  clear_error(rt);
  rt->exited = 0;
  if (!lua_checkstack(L, 8)) {
    set_error_message(rt, "stack overflow");
    return LUART_OUT_OF_MEMORY;
  }
  begin(rt);
  lua_pushnil(L);
  lua_setfield(L, LUA_REGISTRYINDEX, NOTES_KEY);

  /* compile */
  args.code = code;
  args.length = length;
  args.chunkname = chunkname;
  args.repl = repl;
  args.status = LUA_OK;
  lua_pushcfunction(L, rt_msgh);           /* base + 1 */
  lua_pushcfunction(L, rt_load);
  lua_pushlightuserdata(L, &args);
  status = lua_pcall(L, 1, 1, 0);
  if (status == LUA_OK) status = args.status;
  if (status != LUA_OK) {
    const char *msg = lua_tostring(L, -1);
    result = status_from(rt, status);
    set_error_message(rt, result == LUART_MEMORY_LIMIT ?
                      "memory limit exceeded" : msg);
    if (result == LUART_SYNTAX_ERROR && msg != NULL) {
      size_t lmsg = strlen(msg);
      parse_location(rt, msg);
      rt->err_incomplete = lmsg >= 5 && strcmp(msg + lmsg - 5, "<eof>") == 0;
    }
    lua_settop(L, base);
    finish(rt);
    return result;
  }

  /* run */
  status = lua_pcall(L, 0, LUA_MULTRET, base + 1);
  if (status == LUA_OK && rt->abort_reason == 0)
    status = run_idle(rt, base + 1);
  if (rt->abort_reason == LUART_EXITED || status != LUA_OK)
    return failed(rt, status, base);
  lua_remove(L, base + 1);  /* message handler */
  nres = lua_gettop(L) - base;
  if (nres > LUART_MAX_RESULTS) {
    lua_settop(L, base + LUART_MAX_RESULTS);
    nres = LUART_MAX_RESULTS;
  }

  /* display strings */
  if (!lua_checkstack(L, nres + 4)) {
    lua_settop(L, base);
    nres = 0;
  }
  else if (nres > 0) {
    int raw;
    for (raw = 0; raw <= 1; raw++) {
      int i;
      lua_pushboolean(L, raw);
      lua_pushcclosure(L, rt_tostring_all, 1);
      for (i = 1; i <= nres; i++) lua_pushvalue(L, base + i);
      if (raw) rt->abort_reason = 0;  /* raw conversion runs no Lua code */
      if (lua_pcall(L, nres, nres, 0) == LUA_OK) break;
      lua_pop(L, 1);
      if (raw) {  /* could not even allocate the raw strings */
        lua_settop(L, base);
        nres = 0;
      }
    }
  }
  *nresults = nres;
  finish(rt);
  return LUART_OK;
}


luart_status luart_dispatch (luart_runtime *rt, const char *library,
                             const char *event, size_t length) {
  lua_State *L = rt->L;
  int base = lua_gettop(L);
  int status;
  clear_error(rt);
  rt->exited = 0;
  if (!lua_checkstack(L, 8)) {
    set_error_message(rt, "stack overflow");
    return LUART_OUT_OF_MEMORY;
  }
  if (lua_getfield(L, LUA_REGISTRYINDEX, DISPATCH_KEY) != LUA_TTABLE ||
      lua_getfield(L, -1, library) != LUA_TFUNCTION) {
    char message[80];
    lua_settop(L, base);
    snprintf(message, sizeof(message), "the '%.40s' library is not open", library);
    set_error_message(rt, message);
    return LUART_RUNTIME_ERROR;
  }
  lua_remove(L, base + 1);  /* the table of dispatchers */
  begin(rt);
  lua_pushcfunction(L, rt_msgh);
  lua_insert(L, base + 1);  /* stack: message handler, dispatcher */
  lua_pushlstring(L, event, length);
  status = lua_pcall(L, 1, 0, base + 1);
  if (status == LUA_OK && rt->abort_reason == 0)
    status = run_idle(rt, base + 1);
  if (rt->abort_reason == LUART_EXITED || status != LUA_OK)
    return failed(rt, status, base);
  lua_settop(L, base);
  finish(rt);
  return LUART_OK;
}


int luart_exited (luart_runtime *rt) { return rt->exited; }


static int rt_json_text (lua_State *L) {
  lua_settop(L, 1);
  return luart_json_encode(L);
}


const char *luart_json_text (luart_runtime *rt, int index, size_t *length) {
  lua_State *L = rt->L;
  int base = lua_gettop(L);
  index = lua_absindex(L, index);
  *length = 0;
  if (!lua_checkstack(L, 4)) return NULL;
  lua_pushcfunction(L, rt_json_text);
  lua_pushvalue(L, index);
  if (lua_pcall(L, 1, 1, 0) != LUA_OK || lua_type(L, -1) != LUA_TSTRING) {
    lua_settop(L, base);
    return NULL;
  }
  return lua_tolstring(L, -1, length);
}


const char *luart_error_message (luart_runtime *rt) {
  return rt->err_message != NULL ? rt->err_message : "";
}

const char *luart_error_traceback (luart_runtime *rt) {
  return rt->err_traceback;
}

const char *luart_error_source (luart_runtime *rt) {
  return rt->err_source;
}

int luart_error_line (luart_runtime *rt) { return rt->err_line; }

int luart_error_incomplete (luart_runtime *rt) { return rt->err_incomplete; }

/* }====================================================== */
