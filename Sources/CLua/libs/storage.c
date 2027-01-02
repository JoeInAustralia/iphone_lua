/*
** storage.c
** The 'storage' library: persistent key-value storage.
**
** There are two scopes: the script's own values, and those that all scripts
** share. Each is kept as JSON in one file (a JSON object), set by the host
** with luart_set_storage_path; without one the values last as long as the
** interpreter.
** A module with a name of its own (modules.c) has its values in the script's
** file, under keys that start with a mark and its name. So they go where the
** script's values go, and neither sees the other's.
**
** Each value is held as its JSON text and decoded afresh by storage.get, so
** changing a returned table never changes what is stored.
**
** Several interpreters (or processes, such as an app and its Shortcuts
** extension) may share the file. Writes take an exclusive lock on a
** neighboring ".lock" file, reload the file if it changed, and replace it
** atomically; reads reload it when its identity, size or time changed.
**
** The lock is never held while the script's code runs. iOS ends an app that it
** suspends while it holds a lock on a file shared with an extension, and a
** script that waits for another's lock could wait forever. So storage.update
** works out the new value first, and stores it only if the old one is still
** there; if not, it starts again with the value that is there now.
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


/* Registry keys of the state of each scope. */
static const char *const state_keys[] = {"luart.storage", "luart.storage.shared"};

/* Registry key: the thread in which a function given to storage.update runs. */
#define UPDATING_KEY "luart.storage.updating"
/* Registry key of the keys that luart_note has been told of. */
#define NOTED_KEY "luart.storage.noted"
#define UPDATING_META "luart.storage.updating.mark"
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


/* Calls the function below its 'nargs' arguments on top of the stack. Returns
   1 with its 'nresults' results; or 0 with the three of the failure. */
static int attempt (lua_State *L, int nargs, int nresults) {
  if (lua_pcall(L, nargs, nresults, 0) == LUA_OK) return 1;
  luart_check_stop(L);
  if (!lua_istable(L, -1)) return lua_error(L);
  lua_rawgeti(L, -1, 2);
  lua_rawgeti(L, -2, 1);
  luart_fail(L, lua_tostring(L, -2));
  return 0;
}


/* Calls 'work' with the arguments on the stack; returns its results, or the
   failure. */
static int guarded (lua_State *L, lua_CFunction work) {
  lua_pushcfunction(L, work);
  lua_insert(L, 1);
  return attempt(L, lua_gettop(L) - 1, LUA_MULTRET) ? lua_gettop(L) : 3;
}


/* The argument 'scope': 1 for the values that all scripts share. */
static int check_scope (lua_State *L, int arg) {
  const char *scope = luaL_optstring(L, arg, "script");
  if (strcmp(scope, "shared") == 0) return 1;
  if (strcmp(scope, "script") != 0)
    luaL_argerror(L, arg, "must be \"script\" or \"shared\"");
  return 0;
}


/* Comes before and after the name of a module in the keys of its values. */
#define MARK "\x1F"


/* Pushes what the keys start with in the file: nil when that is nothing. */
static void push_prefix (lua_State *L, int shared) {
  const char *module = shared ? NULL : luart_module_name(L);
  if (module != NULL) lua_pushfstring(L, MARK "%s" MARK, module);
  else lua_pushnil(L);
}


/* Makes the key at index 1, which can be a number, the one in the file. */
static void check_key (lua_State *L, int shared) {
  const char *key = luaL_checkstring(L, 1);
  if (key[0] == MARK[0] && !luart_shows_all_storage(L))
    luaL_argerror(L, 1, "must not start with the character 31");
  push_prefix(L, shared);
  if (lua_isnil(L, -1)) {
    lua_pop(L, 1);
    lua_pushvalue(L, 1);
    lua_tostring(L, -1);
  }
  else {
    lua_pushvalue(L, 1);
    lua_concat(L, 2);
  }
  lua_replace(L, 1);
}


/*
** Whether the key at the top of the stack is among those with the prefix at
** index 'prefix' (or those of the script when that is nil). Returns the key
** without the prefix, or NULL.
*/
static const char *own_key (lua_State *L, int prefix) {
  const char *key = lua_tostring(L, -1);
  if (lua_isstring(L, prefix)) {
    size_t n = lua_rawlen(L, prefix);
    return strncmp(key, lua_tostring(L, prefix), n) == 0 ? key + n : NULL;
  }
  return key[0] != MARK[0] || luart_shows_all_storage(L) ? key : NULL;
}


/*
** The function given to storage.update may run more than once, so it may not
** change storage. An error that ends a coroutine does not close what the
** function was marked with, but leaves the coroutine with that status.
*/
static void check_may_change (lua_State *L) {
  if (lua_getfield(L, LUA_REGISTRYINDEX, UPDATING_KEY) == LUA_TTHREAD &&
      lua_status(lua_tothread(L, -1)) <= LUA_YIELD)
    luaL_error(L, "the function given to storage.update cannot change storage itself: "
                  "it returns the new value");
  lua_pop(L, 1);
}


/* Pushes the state table of a scope, creating it. */
static int push_state (lua_State *L, int shared) {
  if (lua_getfield(L, LUA_REGISTRYINDEX, state_keys[shared]) == LUA_TNIL) {
    lua_pop(L, 1);
    lua_newtable(L);
    lua_newtable(L);
    lua_setfield(L, -2, F_VALUES);
    lua_pushvalue(L, -1);
    lua_setfield(L, LUA_REGISTRYINDEX, state_keys[shared]);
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
static void refresh (lua_State *L, int state, int shared) {
  const char *path = luart_storage_file(L, shared);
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
  if (fd < 0)
    file_failed(L, LUART_WRITE_FAILED, "cannot write storage", strerror(errno));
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
** Runs a change: 'change' modifies the values table at the given index, and
** returns 0 if there is nothing to save. With a file, the change happens under
** the lock, on values read under it: elsewhere what identifies the file's
** contents serves, but a file system may give two versions the same identity.
*/
static int modify (lua_State *L, int shared, int (*change)(lua_State *L, int values)) {
  int state = push_state(L, shared), changed;
  const char *path = luart_storage_file(L, shared);
  if (path != NULL) {
    take_lock(L, path);
    load(L, state, path);
  }
  else refresh(L, state, shared);
  lua_getfield(L, state, F_VALUES);
  changed = change(L, lua_gettop(L));
  lua_pop(L, 1);
  if (changed && path != NULL) save(L, state, path);
  return changed;
}

/* }====================================================== */


static void push_encoded (lua_State *L, int index) {
  index = lua_absindex(L, index);
  lua_pushcfunction(L, luart_json_encode);
  lua_pushvalue(L, index);
  lua_call(L, 1, 1);   /* raises for values JSON cannot hold */
}


/* Replaces the text on top of the stack with its value. */
static void decode_top (lua_State *L) {
  lua_pushcfunction(L, luart_json_decode);
  lua_insert(L, -2);
  lua_call(L, 1, 1);
}


/* key, shared: returns the value's text, or nil. */
static int text_of (lua_State *L) {
  int shared = lua_toboolean(L, 2), state = push_state(L, shared);
  refresh(L, state, shared);
  lua_getfield(L, state, F_VALUES);
  lua_pushvalue(L, 1);
  lua_rawget(L, -2);
  return 1;
}


/*
** The script has no value for its key at index 1. All values were shared
** once, so a script may look for one that is there; this tells the user, once
** for each key.
*/
static void note_shared (lua_State *L) {
  int top = lua_gettop(L);
  if (lua_tostring(L, 1)[0] == MARK[0]) return;  /* a module's, which are new */
  luaL_getsubtable(L, LUA_REGISTRYINDEX, NOTED_KEY);
  lua_pushvalue(L, 1);
  if (lua_rawget(L, -2) == LUA_TNIL) {
    lua_pushcfunction(L, text_of);
    lua_pushvalue(L, 1);
    lua_pushboolean(L, 1);
    if (lua_pcall(L, 2, 1, 0) != LUA_OK) luart_check_stop(L);
    else if (!lua_isnil(L, -1)) {
      lua_pushvalue(L, 1);
      lua_pushboolean(L, 1);
      lua_rawset(L, top + 1);
      lua_pushfstring(L, "this script has no value \"%s\" of its own, but shared storage has one: "
                         "storage.get({\"%s\", scope = \"shared\"})",
                      lua_tostring(L, 1), lua_tostring(L, 1));
      luart_note(L);
    }
  }
  lua_settop(L, top);
}


/* key, default, scope */
static int storage_get (lua_State *L) {
  int shared = check_scope(L, 3);
  check_key(L, shared);
  lua_settop(L, 2);
  lua_pushcfunction(L, text_of);
  lua_pushvalue(L, 1);
  lua_pushboolean(L, shared);
  if (!attempt(L, 2, 1)) return 3;
  if (!lua_isnil(L, -1)) decode_top(L);
  else {
    if (!shared) note_shared(L);
    lua_pushvalue(L, 2);
  }
  return 1;
}


static int set_change (lua_State *L, int values) {
  lua_pushvalue(L, 1);
  lua_pushvalue(L, 2);
  lua_rawset(L, values);
  return 1;
}


/* key, text or nil, shared */
static int set (lua_State *L) {
  modify(L, lua_toboolean(L, 3), set_change);
  lua_pushboolean(L, 1);
  return 1;
}


/* key, value, scope */
static int storage_set (lua_State *L) {
  int shared = check_scope(L, 3);
  check_key(L, shared);
  luaL_checkany(L, 2);
  check_may_change(L);
  lua_settop(L, 2);
  if (!lua_isnil(L, 2)) {
    push_encoded(L, 2);
    lua_replace(L, 2);
  }
  lua_pushboolean(L, shared);
  return guarded(L, set);
}


/* key, scope */
static int storage_remove (lua_State *L) {
  int shared = check_scope(L, 2);
  check_key(L, shared);
  check_may_change(L);
  lua_settop(L, 1);
  lua_pushnil(L);
  lua_pushboolean(L, shared);
  return guarded(L, set);
}


/*
** {======================================================
** storage.update
** =======================================================
*/

/* Stores the new text if the old one is still there. */
static int swap_change (lua_State *L, int values) {
  lua_pushvalue(L, 1);
  lua_rawget(L, values);
  if (!lua_rawequal(L, -1, 2)) return 0;
  lua_pushvalue(L, 1);
  lua_pushvalue(L, 3);
  lua_rawset(L, values);
  return 1;
}


/* key, old text or nil, new text, shared: returns whether it was stored. */
static int swap (lua_State *L) {
  int changed = modify(L, lua_toboolean(L, 4), swap_change);
  lua_pushboolean(L, changed);
  return 1;
}


static int end_updating (lua_State *L) {
  lua_pushnil(L);
  lua_setfield(L, LUA_REGISTRYINDEX, UPDATING_KEY);
  return 0;
}


/* function, old text or nil: returns what the function makes of the value.
   Its errors pass through, and it cannot yield: there is no continuation. */
static int call_change (lua_State *L) {
  lua_settop(L, 2);
  lua_newuserdatauv(L, 0, 0);
  luaL_setmetatable(L, UPDATING_META);
  lua_toclose(L, -1);
  lua_pushthread(L);
  lua_setfield(L, LUA_REGISTRYINDEX, UPDATING_KEY);
  lua_pushvalue(L, 1);
  lua_pushvalue(L, 2);
  if (!lua_isnil(L, -1)) decode_top(L);
  lua_call(L, 1, 1);
  return 1;
}


/* key, change, scope */
static int storage_update (lua_State *L) {
  int shared = check_scope(L, 3);
  check_key(L, shared);
  luaL_checktype(L, 2, LUA_TFUNCTION);
  check_may_change(L);
  for (;;) {
    luart_check_stop(L);
    lua_settop(L, 2);
    lua_pushcfunction(L, text_of);
    lua_pushvalue(L, 1);
    lua_pushboolean(L, shared);
    if (!attempt(L, 2, 1)) return 3;
    if (!shared && lua_isnil(L, 3)) note_shared(L);
    lua_pushcfunction(L, call_change);
    lua_pushvalue(L, 2);
    lua_pushvalue(L, 3);
    lua_call(L, 2, 1);
    if (lua_isnil(L, 4))
      return luaL_argerror(L, 2, "must return the new value, not nil (storage.remove removes a value)");
    push_encoded(L, 4);
    lua_pushcfunction(L, swap);
    lua_pushvalue(L, 1);
    lua_pushvalue(L, 3);
    lua_pushvalue(L, 5);
    lua_pushboolean(L, shared);
    if (!attempt(L, 4, 1)) return 3;
    if (lua_toboolean(L, -1)) break;
  }
  lua_settop(L, 5);
  decode_top(L);  /* a copy, as storage.get gives */
  return 1;
}

/* }====================================================== */


/* shared, prefix */
static int keys_of (lua_State *L) {
  int shared = lua_toboolean(L, 1);
  int state = push_state(L, shared), values, n = 0, i;
  const char **keys;
  refresh(L, state, shared);
  lua_getfield(L, state, F_VALUES);
  values = lua_gettop(L);
  lua_pushnil(L);
  while (lua_next(L, values)) { lua_pop(L, 1); n++; }
  keys = (const char **)lua_newuserdatauv(L, sizeof(char *) * (size_t)(n + 1), 0);
  i = 0;
  lua_pushnil(L);
  while (lua_next(L, values)) {
    const char *key;
    lua_pop(L, 1);
    key = own_key(L, 2);
    if (key != NULL) keys[i++] = key;
  }
  n = i;
  qsort(keys, (size_t)n, sizeof(char *), key_less);
  lua_createtable(L, n, 0);
  for (i = 0; i < n; i++) {
    lua_pushstring(L, keys[i]);
    lua_rawseti(L, -2, i + 1);
  }
  return 1;
}


/* scope */
static int storage_keys (lua_State *L) {
  int shared = check_scope(L, 1);
  lua_settop(L, 0);
  lua_pushboolean(L, shared);
  push_prefix(L, shared);
  return guarded(L, keys_of);
}


static int clear_change (lua_State *L, int values) {
  lua_pushnil(L);
  while (lua_next(L, values)) {
    lua_pop(L, 1);
    if (own_key(L, 2) == NULL) continue;
    lua_pushvalue(L, -1);
    lua_pushnil(L);
    lua_rawset(L, values);  /* which 'lua_next' allows */
  }
  return 1;
}


/* shared, prefix */
static int clear (lua_State *L) {
  modify(L, lua_toboolean(L, 1), clear_change);
  lua_pushboolean(L, 1);
  return 1;
}


/* scope */
static int storage_clear (lua_State *L) {
  int shared = check_scope(L, 1);
  check_may_change(L);
  lua_settop(L, 0);
  lua_pushboolean(L, shared);
  push_prefix(L, shared);
  return guarded(L, clear);
}


int luart_open_storage (lua_State *L) {
  static const luaL_Reg funcs[] = {
    {"get", storage_get},
    {"set", storage_set},
    {"update", storage_update},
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
  luaL_newmetatable(L, UPDATING_META);
  lua_pushcfunction(L, end_updating);
  lua_setfield(L, -2, "__close");
  lua_pop(L, 1);
  luaL_newlib(L, funcs);
  return 1;
}
