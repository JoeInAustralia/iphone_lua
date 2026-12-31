/*
** storage.c
** The 'storage' library: persistent key-value storage.
**
** Values are kept as JSON in one file (a JSON object), set by the host with
** luart_set_storage_path; without one they last as long as the interpreter.
** Each value is held as its JSON text and decoded afresh by storage.get, so
** changing a returned table never changes what is stored.
**
** Several interpreters (or processes, such as an app and its Shortcuts
** extension) may share the file. Writes take an exclusive lock on a
** neighboring ".lock" file, reload the file if it changed, and replace it
** atomically; reads reload it when its identity, size or time changed.
*/

#if defined(__linux__)
#define _GNU_SOURCE
#endif

#include "luart_libs.h"

#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/file.h>
#include <sys/stat.h>
#include <unistd.h>


#define STATE_KEY "luart.storage"
#define LOCK_META "luart.storage.lock"

/* Fields of the state table in the registry. */
#define F_VALUES "values"   /* key -> JSON text */
#define F_STAMP "stamp"     /* identity of the file the values came from */
#define F_PATH "path"       /* the file they came from */


/*
** The file can be unreadable or damaged, or the disk full, which is not the
** script's fault. This raises such a failure, as a table with the reason and
** its code, up to 'guarded', whose caller returns it to the script.
*/
static int file_failed (lua_State *L, const char *code, const char *what,
                        const char *why) {
  lua_createtable(L, 2, 0);
  lua_pushfstring(L, "%s: %s", what, why);
  lua_rawseti(L, -2, 1);
  lua_pushstring(L, code);
  lua_rawseti(L, -2, 2);
  return lua_error(L);
}


/* Calls 'work' with the arguments on the stack; returns its results, or the
   failure. */
static int guarded (lua_State *L, lua_CFunction work) {
  int status;
  lua_pushcfunction(L, work);
  lua_insert(L, 1);
  status = lua_pcall(L, lua_gettop(L) - 1, LUA_MULTRET, 0);
  if (status == LUA_OK) return lua_gettop(L);
  luart_check_stop(L);
  if (!lua_istable(L, -1)) return lua_error(L);
  lua_rawgeti(L, -1, 2);
  lua_rawgeti(L, -2, 1);
  return luart_fail(L, lua_tostring(L, -2));
}


/* Pushes the state table, creating it. */
static int push_state (lua_State *L) {
  if (lua_getfield(L, LUA_REGISTRYINDEX, STATE_KEY) == LUA_TNIL) {
    lua_pop(L, 1);
    lua_newtable(L);
    lua_newtable(L);
    lua_setfield(L, -2, F_VALUES);
    lua_pushvalue(L, -1);
    lua_setfield(L, LUA_REGISTRYINDEX, STATE_KEY);
  }
  return lua_gettop(L);
}


/* Pushes a string identifying the file's current contents ("" if absent). */
static void push_stamp (lua_State *L, const char *path) {
  struct stat st;
  if (stat(path, &st) != 0) {
    lua_pushliteral(L, "");
    return;
  }
#if defined(__APPLE__)
  lua_pushfstring(L, "%I:%I:%I:%I:%I", (LUAI_UACINT)st.st_dev, (LUAI_UACINT)st.st_ino,
                  (LUAI_UACINT)st.st_size, (LUAI_UACINT)st.st_mtimespec.tv_sec,
                  (LUAI_UACINT)st.st_mtimespec.tv_nsec);
#else
  lua_pushfstring(L, "%I:%I:%I:%I:%I", (LUAI_UACINT)st.st_dev, (LUAI_UACINT)st.st_ino,
                  (LUAI_UACINT)st.st_size, (LUAI_UACINT)st.st_mtim.tv_sec,
                  (LUAI_UACINT)st.st_mtim.tv_nsec);
#endif
}


static void read_file (lua_State *L, const char *path) {
  luaL_Buffer b;
  int fd = open(path, O_RDONLY | O_CLOEXEC);
  if (fd < 0) {
    if (errno == ENOENT) { lua_pushliteral(L, ""); return; }
    file_failed(L, LUART_READ_FAILED, "cannot read storage", strerror(errno));
  }
  luaL_buffinit(L, &b);
  for (;;) {
    char *p = luaL_prepbuffer(&b);
    ssize_t n = read(fd, p, LUAL_BUFFERSIZE);
    if (n < 0 && errno == EINTR) continue;
    if (n < 0) {
      int e = errno;
      close(fd);
      file_failed(L, LUART_READ_FAILED, "cannot read storage", strerror(e));
    }
    if (n == 0) break;
    luaL_addsize(&b, (size_t)n);
  }
  close(fd);
  luaL_pushresult(&b);
}


/* Replaces the values with the contents of the file. */
static void load (lua_State *L, int state, const char *path) {
  int values, decoded;
  size_t len;
  push_stamp(L, path);
  read_file(L, path);
  lua_tolstring(L, -1, &len);
  lua_newtable(L);
  values = lua_gettop(L);
  if (len > 0) {
    lua_pushcfunction(L, luart_json_decode);
    lua_pushvalue(L, -3);
    if (lua_pcall(L, 1, 1, 0) != LUA_OK)
      file_failed(L, LUART_INVALID_DATA, "the storage file is damaged", lua_tostring(L, -1));
    decoded = lua_gettop(L);
    if (!lua_istable(L, decoded))
      file_failed(L, LUART_INVALID_DATA, "the storage file is damaged", "not a JSON object");
    lua_pushnil(L);
    while (lua_next(L, decoded)) {
      if (lua_type(L, -2) == LUA_TSTRING) {
        lua_pushcfunction(L, luart_json_encode);
        lua_insert(L, -2);
        lua_call(L, 1, 1);
        lua_pushvalue(L, -2);
        lua_insert(L, -2);
        lua_rawset(L, values);
      }
      else lua_pop(L, 1);
    }
    lua_pop(L, 1);  /* decoded */
  }
  lua_setfield(L, state, F_VALUES);
  lua_pop(L, 1);  /* text */
  lua_setfield(L, state, F_STAMP);
  lua_pushstring(L, path);
  lua_setfield(L, state, F_PATH);
}


/* Reloads the values if the file changed since they were read. */
static void refresh (lua_State *L, int state) {
  const char *path = luart_storage_file(L);
  int same;
  if (path == NULL) {
    if (lua_getfield(L, state, F_PATH) != LUA_TNIL) {  /* was persistent */
      lua_newtable(L);
      lua_setfield(L, state, F_VALUES);
      lua_pushnil(L);
      lua_setfield(L, state, F_PATH);
    }
    lua_pop(L, 1);
    return;
  }
  lua_getfield(L, state, F_PATH);
  same = lua_isstring(L, -1) && strcmp(lua_tostring(L, -1), path) == 0;
  lua_pop(L, 1);
  if (same) {
    push_stamp(L, path);
    lua_getfield(L, state, F_STAMP);
    same = lua_rawequal(L, -1, -2);
    lua_pop(L, 2);
  }
  if (!same) load(L, state, path);
}


/*
** {======================================================
** Writing
** =======================================================
*/

typedef struct lock_handle {
  int fd;
} lock_handle;


static int lock_close (lua_State *L) {
  lock_handle *h = (lock_handle *)luaL_checkudata(L, 1, LOCK_META);
  if (h->fd >= 0) {
    flock(h->fd, LOCK_UN);
    close(h->fd);
    h->fd = -1;
  }
  return 0;
}


/*
** Takes the lock and leaves a to-be-closed handle on the stack, so it is
** released however the function ends.
*/
static void take_lock (lua_State *L, const char *path) {
  lock_handle *h = (lock_handle *)lua_newuserdatauv(L, sizeof(lock_handle), 0);
  const char *lockpath;
  h->fd = -1;
  luaL_setmetatable(L, LOCK_META);
  lua_toclose(L, -1);
  lockpath = lua_pushfstring(L, "%s.lock", path);
  h->fd = open(lockpath, O_RDWR | O_CREAT | O_CLOEXEC, 0644);
  if (h->fd < 0)
    file_failed(L, LUART_WRITE_FAILED, "cannot write storage", strerror(errno));
  while (flock(h->fd, LOCK_EX) != 0) {
    if (errno != EINTR) file_failed(L, LUART_WRITE_FAILED, "cannot write storage", strerror(errno));
  }
  lua_pop(L, 1);  /* lockpath */
}


static int key_less (const void *a, const void *b) {
  return strcmp(*(const char *const *)a, *(const char *const *)b);
}


/* Writes the values to the file, atomically. */
static void save (lua_State *L, int state, const char *path) {
  int values, n = 0, i, fd, ok;
  const char **keys;
  const char *tmp, *text;
  size_t len;
  luaL_Buffer b;
  lua_getfield(L, state, F_VALUES);
  values = lua_gettop(L);
  lua_pushnil(L);
  while (lua_next(L, values)) { lua_pop(L, 1); n++; }
  keys = (const char **)lua_newuserdatauv(L, sizeof(char *) * (size_t)(n + 1), 0);
  i = 0;
  lua_pushnil(L);
  while (lua_next(L, values)) {
    lua_pop(L, 1);
    keys[i++] = lua_tostring(L, -1);
  }
  qsort(keys, (size_t)n, sizeof(char *), key_less);
  /* {"key": value, ...}, one entry per line */
  luaL_buffinit(L, &b);
  luaL_addchar(&b, '{');
  for (i = 0; i < n; i++) {
    luaL_addstring(&b, i == 0 ? "\n  " : ",\n  ");
    lua_pushcfunction(L, luart_json_encode);
    lua_pushstring(L, keys[i]);
    lua_call(L, 1, 1);
    luaL_addvalue(&b);
    luaL_addstring(&b, ": ");
    lua_getfield(L, values, keys[i]);
    luaL_addvalue(&b);
  }
  luaL_addstring(&b, n > 0 ? "\n}\n" : "}\n");
  luaL_pushresult(&b);
  text = lua_tolstring(L, -1, &len);
  tmp = lua_pushfstring(L, "%s.tmp", path);
  fd = open(tmp, O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC, 0644);
  if (fd < 0) luaL_error(L, "cannot write storage: %s", strerror(errno));
  ok = 1;
  while (len > 0) {
    ssize_t w = write(fd, text, len);
    if (w < 0 && errno == EINTR) continue;
    if (w < 0) { ok = 0; break; }
    text += w;
    len -= (size_t)w;
  }
  if (ok && fsync(fd) != 0) ok = 0;
  {
    int e = errno;
    if (close(fd) != 0 && ok) { ok = 0; e = errno; }
    if (ok && rename(tmp, path) != 0) { ok = 0; e = errno; }
    if (!ok) {
      unlink(tmp);
      file_failed(L, LUART_WRITE_FAILED, "cannot write storage", strerror(e));
    }
  }
  lua_pop(L, 4);  /* values, keys, text, tmp */
  push_stamp(L, path);
  lua_setfield(L, state, F_STAMP);
}


/*
** Runs a change: 'change' modifies the values table at the top of the
** stack. With a file, the change happens under the lock, on fresh values.
*/
static void modify (lua_State *L, void (*change)(lua_State *L, int values, void *ud),
                    void *ud) {
  int state = push_state(L);
  const char *path = luart_storage_file(L);
  if (path != NULL) take_lock(L, path);
  refresh(L, state);
  lua_getfield(L, state, F_VALUES);
  change(L, lua_gettop(L), ud);
  lua_pop(L, 1);
  if (path != NULL) save(L, state, path);
}

/* }====================================================== */


static void push_value (lua_State *L, int values, int key) {
  lua_pushvalue(L, key);
  if (lua_rawget(L, values) == LUA_TNIL) return;
  lua_pushcfunction(L, luart_json_decode);
  lua_insert(L, -2);
  lua_call(L, 1, 1);
}


static int get (lua_State *L) {
  int state;
  state = push_state(L);
  refresh(L, state);
  lua_getfield(L, state, F_VALUES);
  push_value(L, lua_gettop(L), 1);
  if (lua_isnil(L, -1)) lua_pushvalue(L, 2);
  return 1;
}


static int storage_get (lua_State *L) {
  luaL_checkstring(L, 1);
  lua_settop(L, 2);
  return guarded(L, get);
}


static void set_change (lua_State *L, int values, void *ud) {
  (void)ud;
  lua_pushvalue(L, 1);
  lua_pushvalue(L, 3);   /* encoded text, or nil */
  lua_rawset(L, values);
}


static int set (lua_State *L) {
  modify(L, set_change, NULL);
  lua_pushboolean(L, 1);
  return 1;
}


static int storage_set (lua_State *L) {
  luaL_checkstring(L, 1);
  luaL_checkany(L, 2);
  lua_settop(L, 2);
  if (lua_isnil(L, 2)) lua_pushnil(L);
  else {
    lua_pushcfunction(L, luart_json_encode);
    lua_pushvalue(L, 2);
    lua_call(L, 1, 1);   /* raises for values JSON cannot hold */
  }
  lua_pushvalue(L, 1);
  lua_tostring(L, -1);  /* keys are strings, even if given as numbers */
  lua_replace(L, 1);
  return guarded(L, set);
}


static int storage_remove (lua_State *L) {
  luaL_checkstring(L, 1);
  lua_settop(L, 1);
  lua_pushnil(L);
  lua_pushnil(L);
  return storage_set(L);
}


static int keys_of (lua_State *L) {
  int state = push_state(L), values, n = 0, i;
  const char **keys;
  refresh(L, state);
  lua_getfield(L, state, F_VALUES);
  values = lua_gettop(L);
  lua_pushnil(L);
  while (lua_next(L, values)) { lua_pop(L, 1); n++; }
  keys = (const char **)lua_newuserdatauv(L, sizeof(char *) * (size_t)(n + 1), 0);
  i = 0;
  lua_pushnil(L);
  while (lua_next(L, values)) {
    lua_pop(L, 1);
    keys[i++] = lua_tostring(L, -1);
  }
  qsort(keys, (size_t)n, sizeof(char *), key_less);
  lua_createtable(L, n, 0);
  for (i = 0; i < n; i++) {
    lua_pushstring(L, keys[i]);
    lua_rawseti(L, -2, i + 1);
  }
  return 1;
}


static int storage_keys (lua_State *L) {
  lua_settop(L, 0);
  return guarded(L, keys_of);
}


static void clear_change (lua_State *L, int values, void *ud) {
  (void)ud;
  for (;;) {
    lua_pushnil(L);
    if (!lua_next(L, values)) break;
    lua_pop(L, 1);
    lua_pushnil(L);
    lua_rawset(L, values);
  }
}


static int clear (lua_State *L) {
  modify(L, clear_change, NULL);
  lua_pushboolean(L, 1);
  return 1;
}


static int storage_clear (lua_State *L) {
  lua_settop(L, 0);
  return guarded(L, clear);
}


int luart_open_storage (lua_State *L) {
  static const luaL_Reg funcs[] = {
    {"get", storage_get},
    {"set", storage_set},
    {"remove", storage_remove},
    {"keys", storage_keys},
    {"clear", storage_clear},
    {NULL, NULL}
  };
  /* the JSON markers (json.null and friends), if 'json' is not opened */
  if (lua_getfield(L, LUA_REGISTRYINDEX, "luart.json.null") == LUA_TNIL) {
    luart_open_json(L);
    lua_pop(L, 1);
  }
  lua_pop(L, 1);
  luaL_newmetatable(L, LOCK_META);
  lua_pushcfunction(L, lock_close);
  lua_setfield(L, -2, "__close");
  lua_pushcfunction(L, lock_close);
  lua_setfield(L, -2, "__gc");
  lua_pop(L, 1);
  luaL_newlib(L, funcs);
  return 1;
}
