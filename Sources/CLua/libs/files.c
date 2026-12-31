/*
** files.c
** The 'files' library: file operations confined to the directories the
** host permits (luart_add_file_root).
**
** Relative paths start in the script's directory (luart_set_home) or the
** first permitted one. Every path is
** resolved, symbolic links included, before it is used, and refused if it
** leads outside the permitted directories; the resolved path is the one
** used. Failures return nil, a message and a code.
*/

#if defined(__linux__)
#define _GNU_SOURCE
#endif

#include "luart_libs.h"

#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <unistd.h>


#define WRITE 1


const char *luart_file_code (int error, int writing) {
  if (error == ENOENT || error == ENOTDIR) return LUART_NOT_FOUND;
  if (error == EEXIST) return LUART_ALREADY_EXISTS;
  if (error == EACCES || error == EPERM || error == EROFS) return LUART_PERMISSION_DENIED;
  return writing ? LUART_WRITE_FAILED : LUART_READ_FAILED;
}


/* The app does not let the script use the path. */
static int refuse (lua_State *L, const char *path, const char *why) {
  lua_pushfstring(L, "%s: %s", path, why);
  return luart_fail(L, LUART_PERMISSION_DENIED);
}


static int fail_errno (lua_State *L, const char *path, int mode) {
  int error = errno;
  lua_pushfstring(L, "%s: %s", path, strerror(error));
  return luart_fail(L, luart_file_code(error, mode & WRITE));
}


/* Is 'path' 'root' or inside it? */
static int within (const char *path, const char *root) {
  size_t n = strlen(root);
  if (strcmp(root, "/") == 0) return 1;
  return strncmp(path, root, n) == 0 && (path[n] == '\0' || path[n] == '/');
}


/*
** Lexically normalizes an absolute path in place: removes empty and '.'
** components and resolves '..'.
*/
static void normalize (char *path) {
  char *out = path, *p = path;
  while (*p) {
    char *seg;
    size_t len;
    while (*p == '/') p++;
    seg = p;
    while (*p && *p != '/') p++;
    len = (size_t)(p - seg);
    if (len == 0 || (len == 1 && seg[0] == '.')) continue;
    if (len == 2 && seg[0] == '.' && seg[1] == '.') {
      while (out > path && *--out != '/') {}
      continue;
    }
    *out++ = '/';
    memmove(out, seg, len);
    out += len;
  }
  if (out == path) *out++ = '/';
  *out = '\0';
}


/*
** Resolves the symbolic links of the longest existing prefix of an
** absolute, normalized path. Returns 0 if the result is too long.
*/
static int canonical (const char *path, char *out) {
  char prefix[PATH_MAX];
  size_t len = strlen(path);
  memcpy(prefix, path, len + 1);
  for (;;) {
    char resolved[PATH_MAX];
    if (realpath(prefix, resolved) != NULL) {
      const char *rest = path + strlen(prefix);
      size_t rlen = strlen(resolved);
      if (rlen == 1 && *rest == '/') rlen = 0;  /* root: avoid "//" */
      if (rlen + strlen(rest) >= PATH_MAX) return 0;
      memcpy(out, resolved, rlen);
      strcpy(out + rlen, rest);
      return 1;
    }
    {
      char *slash = strrchr(prefix, '/');
      if (slash == NULL || slash == prefix) {
        strcpy(out, path);
        return 1;
      }
      *slash = '\0';
    }
  }
}


/*
** {======================================================
** Protecting scripts
** =======================================================
*/

static int is_script_name (const char *name) {
  size_t n = strlen(name);
  return n >= 4 && strcasecmp(name + n - 4, ".lua") == 0;
}


/* Does a directory hold a script, at any depth? */
static int holds_scripts (const char *path) {
  struct dirent *e;
  int found = 0;
  DIR *dir = opendir(path);
  if (dir == NULL) return 0;
  while (!found && (e = readdir(dir)) != NULL) {
    char child[PATH_MAX];
    struct stat st;
    if (strcmp(e->d_name, ".") == 0 || strcmp(e->d_name, "..") == 0) continue;
    if (snprintf(child, sizeof(child), "%s/%s", path, e->d_name) >= (int)sizeof(child) ||
        lstat(child, &st) != 0) continue;
    found = S_ISDIR(st.st_mode) ? holds_scripts(child) : is_script_name(e->d_name);
  }
  closedir(dir);
  return found;
}


const char *luart_script_guard (lua_State *L, const char *path, int whole) {
  char resolved[PATH_MAX];
  struct stat st;
  if (!luart_protects_scripts(L)) return NULL;
  if (realpath(path, resolved) == NULL || stat(resolved, &st) != 0) return NULL;
  if (S_ISDIR(st.st_mode))
    return whole && holds_scripts(resolved)
      ? "a script cannot move or delete a folder that holds scripts" : NULL;
  return is_script_name(resolved) || is_script_name(path)
    ? "a script cannot change, move or delete a script that is already there" : NULL;
}

/* }====================================================== */


/*
** Resolves a path argument to a permitted absolute path, pushed on the
** stack. Returns NULL (pushing nothing) and sets '*why' when it is refused.
*/
static const char *resolve (lua_State *L, const char *given, int mode,
                            const char **why) {
  char joined[PATH_MAX], resolved[PATH_MAX];
  int n = luart_file_root_count(L), i;
  if (n == 0) {
    *why = "file access is not available (no permitted directories)";
    return NULL;
  }
  if (given[0] == '/') {
    if (strlen(given) >= sizeof(joined)) { *why = "path too long"; return NULL; }
    strcpy(joined, given);
  }
  else {
    const char *home = luart_home(L);
    if (snprintf(joined, sizeof(joined), "%s/%s", home, given) >= (int)sizeof(joined)) {
      *why = "path too long";
      return NULL;
    }
  }
  normalize(joined);
  if (!canonical(joined, resolved)) { *why = "path too long"; return NULL; }
  for (i = 0; i < n; i++) {
    int writable;
    const char *root = luart_file_root(L, i, &writable);
    if (within(resolved, root)) {
      if ((mode & WRITE) && !writable) {
        *why = "the directory is read-only";
        return NULL;
      }
      if ((mode & WRITE) && strcmp(resolved, root) == 0) {
        *why = "a permitted directory itself cannot be changed";
        return NULL;
      }
      if ((mode & WRITE) && (*why = luart_script_guard(L, resolved, 0)) != NULL)
        return NULL;
      return lua_pushstring(L, resolved);
    }
  }
  *why = "outside the permitted directories";
  return NULL;
}


#define RESOLVE(var, arg, mode) \
  const char *var##_given = luaL_checkstring(L, arg); \
  const char *var##_why = NULL; \
  const char *var = resolve(L, var##_given, mode, &var##_why); \
  if (var == NULL) return refuse(L, var##_given, var##_why)


/*
** {======================================================
** Reading and writing
** =======================================================
*/

/* Reads a whole file into a new string on the stack; 0 on failure. */
static int read_all (lua_State *L, const char *path) {
  luaL_Buffer b;
  int fd = open(path, O_RDONLY | O_CLOEXEC);
  struct stat st;
  if (fd < 0) return 0;
  if (fstat(fd, &st) != 0 || S_ISDIR(st.st_mode)) {
    if (S_ISDIR(st.st_mode)) errno = EISDIR;
    close(fd);
    return 0;
  }
  luaL_buffinit(L, &b);
  for (;;) {
    char *p = luaL_prepbuffer(&b);
    ssize_t n = read(fd, p, LUAL_BUFFERSIZE);
    if (n < 0) {
      if (errno == EINTR) continue;
      {
        int e = errno;
        close(fd);
        errno = e;
      }
      luaL_pushresult(&b);
      lua_pop(L, 1);
      return 0;
    }
    if (n == 0) break;
    luaL_addsize(&b, (size_t)n);
  }
  close(fd);
  luaL_pushresult(&b);
  return 1;
}


static int files_read (lua_State *L) {
  RESOLVE(path, 1, 0);
  if (!read_all(L, path)) return fail_errno(L, path_given, 0);
  return 1;
}


static int write_all (int fd, const char *data, size_t len) {
  while (len > 0) {
    ssize_t n = write(fd, data, len);
    if (n < 0) {
      if (errno == EINTR) continue;
      return 0;
    }
    data += n;
    len -= (size_t)n;
  }
  return 1;
}


static int write_file (lua_State *L, int flags) {
  size_t len;
  const char *data;
  int fd, ok;
  RESOLVE(path, 1, WRITE);
  data = luaL_checklstring(L, 2, &len);
  fd = open(path, O_WRONLY | O_CREAT | O_CLOEXEC | flags, 0644);
  if (fd < 0) return fail_errno(L, path_given, WRITE);
  ok = write_all(fd, data, len);
  if (close(fd) != 0) ok = 0;
  if (!ok) return fail_errno(L, path_given, WRITE);
  lua_pushboolean(L, 1);
  return 1;
}


static int files_write (lua_State *L) { return write_file(L, O_TRUNC); }
static int files_append (lua_State *L) { return write_file(L, O_APPEND); }


static int lines_next (lua_State *L) {
  size_t len;
  const char *s = lua_tolstring(L, lua_upvalueindex(1), &len);
  lua_Integer pos = lua_tointeger(L, lua_upvalueindex(2));
  const char *start, *nl;
  size_t n;
  if ((size_t)pos >= len) return 0;
  start = s + pos;
  nl = memchr(start, '\n', len - (size_t)pos);
  n = nl != NULL ? (size_t)(nl - start) : len - (size_t)pos;
  lua_pushinteger(L, pos + (lua_Integer)n + (nl != NULL));
  lua_replace(L, lua_upvalueindex(2));
  if (n > 0 && start[n - 1] == '\r') n--;
  lua_pushlstring(L, start, n);
  return 1;
}


static int files_lines (lua_State *L) {
  RESOLVE(path, 1, 0);
  if (!read_all(L, path)) return fail_errno(L, path_given, 0);
  lua_pushinteger(L, 0);
  lua_pushcclosure(L, lines_next, 2);
  return 1;
}

/* }====================================================== */


/*
** {======================================================
** Directories and information
** =======================================================
*/

static int files_exists (lua_State *L) {
  struct stat st;
  const char *why;
  const char *path = resolve(L, luaL_checkstring(L, 1), 0, &why);
  lua_pushboolean(L, path != NULL && stat(path, &st) == 0);
  return 1;
}


static int files_info (lua_State *L) {
  struct stat st;
  RESOLVE(path, 1, 0);
  if (stat(path, &st) != 0) return fail_errno(L, path_given, 0);
  lua_createtable(L, 0, 3);
  lua_pushstring(L, S_ISDIR(st.st_mode) ? "directory" :
                    S_ISREG(st.st_mode) ? "file" : "other");
  lua_setfield(L, -2, "type");
  lua_pushinteger(L, (lua_Integer)st.st_size);
  lua_setfield(L, -2, "size");
  lua_pushinteger(L, (lua_Integer)st.st_mtime);
  lua_setfield(L, -2, "modified");
  return 1;
}


static int name_less (const void *a, const void *b) {
  return strcmp(*(const char *const *)a, *(const char *const *)b);
}


static int files_list (lua_State *L) {
  DIR *dir;
  struct dirent *e;
  int n = 0, i, list;
  const char **names;
  const char *given = luaL_optstring(L, 1, ".");
  const char *why = NULL;
  const char *path = resolve(L, given, 0, &why);
  if (path == NULL) return refuse(L, given, why);
  dir = opendir(path);
  if (dir == NULL) return fail_errno(L, given, 0);
  lua_newtable(L);
  list = lua_gettop(L);
  errno = 0;
  while ((e = readdir(dir)) != NULL) {
    if (strcmp(e->d_name, ".") == 0 || strcmp(e->d_name, "..") == 0) continue;
    lua_pushstring(L, e->d_name);   /* may raise: 'dir' then leaks; rare */
    lua_rawseti(L, list, ++n);
  }
  closedir(dir);
  /* sort by byte order */
  names = (const char **)lua_newuserdatauv(L, sizeof(char *) * (size_t)(n + 1), 0);
  for (i = 0; i < n; i++) {
    lua_rawgeti(L, list, i + 1);
    names[i] = lua_tostring(L, -1);
    lua_pop(L, 1);  /* still anchored by 'list' */
  }
  qsort(names, (size_t)n, sizeof(char *), name_less);
  lua_createtable(L, n, 0);
  for (i = 0; i < n; i++) {
    lua_pushstring(L, names[i]);
    lua_rawseti(L, -2, i + 1);
  }
  return 1;
}


static int make_dirs (char *path) {
  char *p;
  struct stat st;
  for (p = path + 1; ; p++) {
    if (*p == '/' || *p == '\0') {
      char saved = *p;
      *p = '\0';
      if (mkdir(path, 0755) != 0 && errno != EEXIST) return 0;
      if (stat(path, &st) != 0) return 0;
      if (!S_ISDIR(st.st_mode)) { errno = ENOTDIR; return 0; }
      *p = saved;
      if (saved == '\0') return 1;
    }
  }
}


static int files_mkdir (lua_State *L) {
  char buf[PATH_MAX];
  RESOLVE(path, 1, WRITE);
  strcpy(buf, path);
  if (!make_dirs(buf)) return fail_errno(L, path_given, WRITE);
  lua_pushboolean(L, 1);
  return 1;
}


static int remove_tree (const char *path) {
  struct stat st;
  DIR *dir;
  struct dirent *e;
  if (lstat(path, &st) != 0) return 0;
  if (!S_ISDIR(st.st_mode)) return unlink(path) == 0;
  dir = opendir(path);
  if (dir == NULL) return 0;
  while ((e = readdir(dir)) != NULL) {
    char child[PATH_MAX];
    if (strcmp(e->d_name, ".") == 0 || strcmp(e->d_name, "..") == 0) continue;
    if (snprintf(child, sizeof(child), "%s/%s", path, e->d_name) >= (int)sizeof(child)) {
      closedir(dir);
      errno = ENAMETOOLONG;
      return 0;
    }
    if (!remove_tree(child)) {
      int saved = errno;
      closedir(dir);
      errno = saved;
      return 0;
    }
  }
  closedir(dir);
  return rmdir(path) == 0;
}


static int files_remove (lua_State *L) {
  struct stat st;
  int recursive = lua_toboolean(L, 2);
  RESOLVE(path, 1, WRITE);
  if (lstat(path, &st) != 0) return fail_errno(L, path_given, WRITE);
  if (S_ISDIR(st.st_mode)) {
    const char *why = recursive ? luart_script_guard(L, path, 1) : NULL;
    if (why != NULL) return refuse(L, path_given, why);
    if (recursive ? !remove_tree(path) : rmdir(path) != 0)
      return fail_errno(L, path_given, WRITE);
  }
  else if (unlink(path) != 0) return fail_errno(L, path_given, WRITE);
  lua_pushboolean(L, 1);
  return 1;
}


static int files_move (lua_State *L) {
  RESOLVE(from, 1, WRITE);
  {
    const char *why = luart_script_guard(L, from, 1);
    RESOLVE(to, 2, WRITE);
    if (why != NULL) return refuse(L, from_given, why);
    if (rename(from, to) != 0) return fail_errno(L, from_given, WRITE);
  }
  lua_pushboolean(L, 1);
  return 1;
}


static int files_copy (lua_State *L) {
  int in, out, ok = 1;
  char buf[16384];
  RESOLVE(from, 1, 0);
  {
    RESOLVE(to, 2, WRITE);
    in = open(from, O_RDONLY | O_CLOEXEC);
    if (in < 0) return fail_errno(L, from_given, 0);
    {
      struct stat st;
      if (fstat(in, &st) == 0 && S_ISDIR(st.st_mode)) {
        close(in);
        errno = EISDIR;
        return fail_errno(L, from_given, 0);
      }
    }
    out = open(to, O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC, 0644);
    if (out < 0) {
      int saved = errno;
      close(in);
      errno = saved;
      return fail_errno(L, to_given, WRITE);
    }
    for (;;) {
      ssize_t n = read(in, buf, sizeof(buf));
      if (n < 0 && errno == EINTR) continue;
      if (n <= 0) { ok = n == 0; break; }
      if (!write_all(out, buf, (size_t)n)) { ok = 0; break; }
    }
    {
      int saved = errno;
      close(in);
      if (close(out) != 0) ok = 0;
      else errno = saved;
    }
    if (!ok) return fail_errno(L, to_given, WRITE);
  }
  lua_pushboolean(L, 1);
  return 1;
}


static int files_roots (lua_State *L) {
  int n = luart_file_root_count(L), i;
  lua_createtable(L, n, 0);
  for (i = 0; i < n; i++) {
    lua_pushstring(L, luart_file_root(L, i, NULL));
    lua_rawseti(L, -2, i + 1);
  }
  return 1;
}

/* }====================================================== */


/*
** {======================================================
** Path names (no file access)
** =======================================================
*/

static int files_join (lua_State *L) {
  int n = lua_gettop(L), i;
  luaL_Buffer b;
  luaL_buffinit(L, &b);
  for (i = 1; i <= n; i++) {
    size_t len;
    const char *s = luaL_checklstring(L, i, &len);
    if (len == 0) continue;
    if (s[0] == '/') {         /* an absolute part starts again */
      luaL_pushresult(&b);
      lua_pop(L, 1);
      luaL_buffinit(L, &b);
    }
    else if (luaL_bufflen(&b) > 0 && luaL_buffaddr(&b)[luaL_bufflen(&b) - 1] != '/')
      luaL_addchar(&b, '/');
    luaL_addlstring(&b, s, len);
  }
  luaL_pushresult(&b);
  return 1;
}


/* Length of 'path' without trailing slashes (but keeping a lone "/"). */
static size_t trimmed (const char *s, size_t len) {
  while (len > 1 && s[len - 1] == '/') len--;
  return len;
}


static int files_basename (lua_State *L) {
  size_t len;
  const char *s = luaL_checklstring(L, 1, &len);
  size_t end = trimmed(s, len), start = end;
  while (start > 0 && s[start - 1] != '/') start--;
  if (end == 1 && s[0] == '/') start = 0;
  lua_pushlstring(L, s + start, end - start);
  return 1;
}


static int files_dirname (lua_State *L) {
  size_t len;
  const char *s = luaL_checklstring(L, 1, &len);
  size_t end = trimmed(s, len);
  while (end > 0 && s[end - 1] != '/') end--;
  if (end == 0) { lua_pushliteral(L, "."); return 1; }
  end = trimmed(s, end);
  lua_pushlstring(L, s, end);
  return 1;
}


static int files_extension (lua_State *L) {
  size_t len;
  const char *s = luaL_checklstring(L, 1, &len);
  size_t end = trimmed(s, len), i = end;
  while (i > 0 && s[i - 1] != '/' && s[i - 1] != '.') i--;
  /* no extension: no dot, or a leading dot (".profile") */
  if (i == 0 || s[i - 1] != '.' || i - 1 == 0 || s[i - 2] == '/')
    lua_pushliteral(L, "");
  else lua_pushlstring(L, s + i, end - i);
  return 1;
}

/* }====================================================== */


int luart_open_files (lua_State *L) {
  static const luaL_Reg funcs[] = {
    {"read", files_read},
    {"write", files_write},
    {"append", files_append},
    {"lines", files_lines},
    {"exists", files_exists},
    {"info", files_info},
    {"list", files_list},
    {"mkdir", files_mkdir},
    {"remove", files_remove},
    {"move", files_move},
    {"copy", files_copy},
    {"roots", files_roots},
    {"join", files_join},
    {"basename", files_basename},
    {"dirname", files_dirname},
    {"extension", files_extension},
    {NULL, NULL}
  };
  luaL_newlib(L, funcs);
  return 1;
}


const char *luart_resolve_path (lua_State *L, const char *given, int writing,
                                const char **why) {
  return resolve(L, given, writing ? WRITE : 0, why);
}
