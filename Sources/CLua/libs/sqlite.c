/*
** sqlite.c
** The 'sqlite' library: SQLite databases, in files confined to the
** directories the host permits (as for 'files'), or in memory.
**
** sqlite.open returns nil and a message when the database cannot be
** opened, as io.open does. Errors in SQL raise errors.
*/

#include "luart_libs.h"

#include <sqlite3.h>
#include <stdlib.h>
#include <string.h>


#define DB_META "sqlite.database"
#define STMT_META "sqlite.statement"
#define NULL_KEY "luart.json.null"


typedef struct dbox {
  sqlite3 *db;
  lua_State *main;  /* for the progress handler */
} dbox;


typedef struct sbox {
  sqlite3_stmt *stmt;
} sbox;


/* Stops long queries when the script is cancelled or runs out of time. */
static int progress (void *L) {
  return !luart_keep_going(L);
}


static sqlite3 *checkdb (lua_State *L, int idx) {
  dbox *d = (dbox *)luaL_checkudata(L, idx, DB_META);
  if (d->db == NULL) luaL_error(L, "the database is closed");
  return d->db;
}


/* Raises the error of the last call on 'db'. */
static int db_error (lua_State *L, sqlite3 *db) {
  int code = sqlite3_errcode(db);
  if (code == SQLITE_INTERRUPT) luart_check_stop(L);
  return luaL_error(L, "%s", sqlite3_errmsg(db));
}


/*
** {======================================================
** Statements
** =======================================================
*/

static void finalize (sbox *s) {
  if (s->stmt != NULL) {
    sqlite3_finalize(s->stmt);
    s->stmt = NULL;
  }
}


static int stmt_gc (lua_State *L) {
  finalize((sbox *)luaL_checkudata(L, 1, STMT_META));
  return 0;
}


/*
** Compiles the first statement of 'sql' into a new statement object,
** pushed on the stack. '*tail' receives the rest of the text. Pushes nil
** when the text holds no statement (only spaces or comments).
*/
static sbox *prepare (lua_State *L, sqlite3 *db, const char *sql, size_t len,
                      const char **tail) {
  sbox *s = (sbox *)lua_newuserdatauv(L, sizeof(sbox), 0);
  s->stmt = NULL;
  luaL_setmetatable(L, STMT_META);
  if (sqlite3_prepare_v2(db, sql, (int)len, &s->stmt, tail) != SQLITE_OK)
    db_error(L, db);
  if (s->stmt == NULL) {
    lua_pop(L, 1);
    lua_pushnil(L);
    return NULL;
  }
  return s;
}


static int is_json_null (lua_State *L, int idx) {
  int result;
  if (lua_type(L, idx) != LUA_TTABLE) return 0;
  lua_getfield(L, LUA_REGISTRYINDEX, NULL_KEY);
  result = lua_rawequal(L, idx, -1);
  lua_pop(L, 1);
  return result;
}


static void bind_value (lua_State *L, sqlite3 *db, sqlite3_stmt *stmt,
                        int i, int idx) {
  int rc;
  switch (lua_type(L, idx)) {
    case LUA_TNIL: case LUA_TNONE:
      rc = sqlite3_bind_null(stmt, i);
      break;
    case LUA_TBOOLEAN:
      rc = sqlite3_bind_int(stmt, i, lua_toboolean(L, idx));
      break;
    case LUA_TNUMBER:
      if (lua_isinteger(L, idx))
        rc = sqlite3_bind_int64(stmt, i, (sqlite3_int64)lua_tointeger(L, idx));
      else
        rc = sqlite3_bind_double(stmt, i, (double)lua_tonumber(L, idx));
      break;
    case LUA_TSTRING: {
      size_t len;
      const char *s = lua_tolstring(L, idx, &len);
      if (luart_valid_utf8(s, len))
        rc = sqlite3_bind_text64(stmt, i, s, (sqlite3_uint64)len,
                                 SQLITE_TRANSIENT, SQLITE_UTF8);
      else
        rc = sqlite3_bind_blob64(stmt, i, s, (sqlite3_uint64)len,
                                 SQLITE_TRANSIENT);
      break;
    }
    default:
      if (is_json_null(L, idx)) {
        rc = sqlite3_bind_null(stmt, i);
        break;
      }
      luaL_error(L, "cannot store a %s in a database", luaL_typename(L, idx));
      return;
  }
  if (rc != SQLITE_OK) db_error(L, db);
}


/*
** Binds the parameters to the table at 'values', if there is one: its array
** items to '?' parameters and its fields to named ones (':name', '@name',
** '$name').
*/
static void bind (lua_State *L, sqlite3 *db, sqlite3_stmt *stmt, int values) {
  int count = sqlite3_bind_parameter_count(stmt), i, named = 0, given = 0;
  lua_Integer next = 1;
  if (lua_istable(L, values)) {
    lua_pushnil(L);
    while (lua_next(L, values)) {
      if (lua_isinteger(L, -2) && lua_tointeger(L, -2) > given &&
          lua_tointeger(L, -2) < 100000)
        given = (int)lua_tointeger(L, -2);
      lua_pop(L, 1);
    }
  }
  for (i = 1; i <= count; i++) {
    const char *name = sqlite3_bind_parameter_name(stmt, i);
    if (name != NULL) named = 1;
  }
  if (!named && given != count)
    luaL_error(L, "the statement has %d parameter%s, but %d value%s given%s",
               count, count == 1 ? "" : "s", given, given == 1 ? " was" : "s were",
               given < count && lua_istable(L, values) ? " (for NULL, give json.null)" : "");
  if (count > 0 && !lua_istable(L, values))
    luaL_error(L, "the statement needs 'values' for its parameters");
  for (i = 1; i <= count; i++) {
    const char *name = sqlite3_bind_parameter_name(stmt, i);
    if (name == NULL) lua_geti(L, values, next++);
    else if (name[0] == '?') lua_geti(L, values, (lua_Integer)strtol(name + 1, NULL, 10));
    else lua_getfield(L, values, name + 1);
    bind_value(L, db, stmt, i, lua_gettop(L));
    lua_pop(L, 1);
  }
}


/* Pushes the current row as a table of column names to values. */
static void push_row (lua_State *L, sqlite3_stmt *stmt) {
  int n = sqlite3_column_count(stmt), i;
  lua_createtable(L, 0, n);
  for (i = 0; i < n; i++) {
    switch (sqlite3_column_type(stmt, i)) {
      case SQLITE_NULL:
        continue;
      case SQLITE_INTEGER:
        lua_pushinteger(L, (lua_Integer)sqlite3_column_int64(stmt, i));
        break;
      case SQLITE_FLOAT:
        lua_pushnumber(L, (lua_Number)sqlite3_column_double(stmt, i));
        break;
      case SQLITE_TEXT:
        lua_pushlstring(L, (const char *)sqlite3_column_text(stmt, i),
                        (size_t)sqlite3_column_bytes(stmt, i));
        break;
      default: {
        const void *blob = sqlite3_column_blob(stmt, i);
        lua_pushlstring(L, blob != NULL ? (const char *)blob : "",
                        (size_t)sqlite3_column_bytes(stmt, i));
        break;
      }
    }
    lua_setfield(L, -2, sqlite3_column_name(stmt, i));
  }
}


/* Pushes the first column of the current row. */
static void push_first_column (lua_State *L, sqlite3_stmt *stmt) {
  push_row(L, stmt);
  lua_getfield(L, -1, sqlite3_column_name(stmt, 0));
  lua_remove(L, -2);
}


/* Steps a statement: 1 for a row, 0 when done; raises errors. */
static int step (lua_State *L, sqlite3 *db, sqlite3_stmt *stmt) {
  int rc = sqlite3_step(stmt);
  if (rc == SQLITE_ROW) return 1;
  if (rc == SQLITE_DONE) return 0;
  return db_error(L, db);
}


/* Is the rest of the text only spaces, semicolons and comments? */
static int only_spaces (const char *p) {
  for (;;) {
    while (*p == ' ' || *p == '\t' || *p == '\n' || *p == '\r' || *p == ';') p++;
    if (p[0] == '-' && p[1] == '-') {
      while (*p && *p != '\n') p++;
    }
    else if (p[0] == '/' && p[1] == '*') {
      const char *end = strstr(p + 2, "*/");
      if (end == NULL) return 1;
      p = end + 2;
    }
    else return *p == '\0';
  }
}


/*
** Compiles the one statement in the argument at 2 and binds the table of
** values at 3. Pushes and returns the statement object.
*/
static sbox *single (lua_State *L, sqlite3 *db) {
  size_t len;
  const char *sql = luaL_checklstring(L, 2, &len);
  const char *tail;
  sbox *s;
  lua_settop(L, 3);
  s = prepare(L, db, sql, len, &tail);
  if (s == NULL) luaL_error(L, "no SQL statement given");
  if (!only_spaces(tail))
    luaL_error(L, "only one statement can be run at a time with %s; use db:exec for several",
               "parameters or results");
  bind(L, db, s->stmt, 3);
  return s;
}

/* }====================================================== */


/*
** {======================================================
** Database methods
** =======================================================
*/

/* db:exec(sql, values) */
static int db_exec (lua_State *L) {
  sqlite3 *db = checkdb(L, 1);
  size_t len;
  const char *sql = luaL_checklstring(L, 2, &len);
  const char *end = sql + len;
  sqlite3_int64 before = sqlite3_total_changes64(db);
  if (lua_istable(L, 3)) {
    sbox *s = single(L, db);
    while (step(L, db, s->stmt)) {}
    finalize(s);
  }
  else {
    while (sql < end) {
      const char *tail;
      sbox *s = prepare(L, db, sql, (size_t)(end - sql), &tail);
      if (s != NULL) {
        while (step(L, db, s->stmt)) {}
        finalize(s);
      }
      lua_pop(L, 1);
      if (tail == NULL || tail <= sql) break;
      sql = tail;
    }
  }
  lua_pushinteger(L, (lua_Integer)(sqlite3_total_changes64(db) - before));
  return 1;
}


/* db:query(sql, values) */
static int db_query (lua_State *L) {
  sqlite3 *db = checkdb(L, 1);
  sbox *s = single(L, db);
  lua_Integer i = 0;
  lua_newtable(L);
  while (step(L, db, s->stmt)) {
    push_row(L, s->stmt);
    lua_rawseti(L, -2, ++i);
  }
  finalize(s);
  return 1;
}


/* db:first(sql, values) */
static int db_first (lua_State *L) {
  sqlite3 *db = checkdb(L, 1);
  sbox *s = single(L, db);
  if (step(L, db, s->stmt)) push_row(L, s->stmt);
  else lua_pushnil(L);
  finalize(s);
  return 1;
}


/* db:value(sql, values) */
static int db_value (lua_State *L) {
  sqlite3 *db = checkdb(L, 1);
  sbox *s = single(L, db);
  if (step(L, db, s->stmt) && sqlite3_column_count(s->stmt) > 0)
    push_first_column(L, s->stmt);
  else lua_pushnil(L);
  finalize(s);
  return 1;
}


static int rows_next (lua_State *L) {
  sbox *s = (sbox *)luaL_checkudata(L, lua_upvalueindex(1), STMT_META);
  sqlite3 *db;
  if (s->stmt == NULL) return 0;
  db = sqlite3_db_handle(s->stmt);
  if (step(L, db, s->stmt)) {
    push_row(L, s->stmt);
    return 1;
  }
  finalize(s);
  return 0;
}


/* db:rows(sql, values) */
static int db_rows (lua_State *L) {
  sqlite3 *db = checkdb(L, 1);
  single(L, db);
  lua_pushvalue(L, -1);
  lua_pushcclosure(L, rows_next, 1);
  lua_pushnil(L);
  lua_pushnil(L);
  lua_pushvalue(L, -4);  /* closing value: finalized when the loop ends */
  return 4;
}


static int run_simple (lua_State *L, sqlite3 *db, const char *sql) {
  if (sqlite3_exec(db, sql, NULL, NULL, NULL) != SQLITE_OK)
    return db_error(L, db);
  return 0;
}


/* db:transaction(run) */
static int db_transaction (lua_State *L) {
  sqlite3 *db = checkdb(L, 1);
  int status;
  lua_settop(L, 2);
  run_simple(L, db, "SAVEPOINT lua_transaction");
  lua_pushvalue(L, 2);
  lua_pushvalue(L, 1);
  status = lua_pcall(L, 1, LUA_MULTRET, 0);
  if (status != LUA_OK) {
    /* roll back even when the script is being stopped */
    dbox *d = (dbox *)lua_touserdata(L, 1);
    sqlite3_progress_handler(db, 0, NULL, NULL);
    sqlite3_exec(db, "ROLLBACK TO lua_transaction; RELEASE lua_transaction",
                 NULL, NULL, NULL);
    sqlite3_progress_handler(db, 1000, progress, d->main);
    return lua_error(L);
  }
  run_simple(L, db, "RELEASE lua_transaction");
  return lua_gettop(L) - 2;
}


/* db:last_insert_id() */
static int db_last_insert_id (lua_State *L) {
  lua_pushinteger(L, (lua_Integer)sqlite3_last_insert_rowid(checkdb(L, 1)));
  return 1;
}


/* db:close() */
static int db_close (lua_State *L) {
  dbox *d = (dbox *)luaL_checkudata(L, 1, DB_META);
  if (d->db != NULL) {
    sqlite3_close_v2(d->db);
    d->db = NULL;
  }
  return 0;
}


static int db_tostring (lua_State *L) {
  dbox *d = (dbox *)luaL_checkudata(L, 1, DB_META);
  if (d->db == NULL) lua_pushliteral(L, "database (closed)");
  else {
    const char *file = sqlite3_db_filename(d->db, "main");
    lua_pushfstring(L, "database (%s)", file != NULL && *file ? file : ":memory:");
  }
  return 1;
}

/* }====================================================== */


/* sqlite.open(path, readonly) */
static int sqlite_open (lua_State *L) {
  const char *path = luaL_optstring(L, 1, ":memory:");
  int readonly = lua_toboolean(L, 2), flags;
  dbox *d;
  lua_settop(L, 1);
  if (strcmp(path, ":memory:") == 0) {
    lua_pushstring(L, path);
  }
  else {
    const char *why = NULL;
    if (luart_resolve_path(L, path, !readonly, &why) == NULL) {
      lua_pushfstring(L, "%s: %s", path, why);
      return luart_fail(L, LUART_PERMISSION_DENIED);
    }
  }
  d = (dbox *)lua_newuserdatauv(L, sizeof(dbox), 0);
  d->db = NULL;
  d->main = NULL;
  luaL_setmetatable(L, DB_META);
  flags = (readonly ? SQLITE_OPEN_READONLY : SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE)
          | SQLITE_OPEN_NOMUTEX;
  if (sqlite3_open_v2(lua_tostring(L, 2), &d->db, flags, NULL) != SQLITE_OK) {
    const char *msg = d->db != NULL ? sqlite3_errmsg(d->db) : "out of memory";
    lua_pushfstring(L, "%s: %s", path, msg);
    sqlite3_close_v2(d->db);
    d->db = NULL;
    return luart_fail(L, readonly ? LUART_READ_FAILED : LUART_WRITE_FAILED);
  }
  /* no other database files, whatever the SQL says */
  sqlite3_limit(d->db, SQLITE_LIMIT_ATTACHED, 0);
  sqlite3_busy_timeout(d->db, 5000);
  sqlite3_extended_result_codes(d->db, 0);
  lua_rawgeti(L, LUA_REGISTRYINDEX, LUA_RIDX_MAINTHREAD);
  d->main = lua_tothread(L, -1);
  lua_pop(L, 1);
  sqlite3_progress_handler(d->db, 1000, progress, d->main);
  return 1;
}


int luart_open_sqlite (lua_State *L) {
  static const luaL_Reg funcs[] = {
    {"open", sqlite_open},
    {NULL, NULL}
  };
  static const luaL_Reg methods[] = {
    {"exec", db_exec},
    {"query", db_query},
    {"first", db_first},
    {"value", db_value},
    {"rows", db_rows},
    {"transaction", db_transaction},
    {"last_insert_id", db_last_insert_id},
    {"close", db_close},
    {NULL, NULL}
  };
  if (luaL_newmetatable(L, DB_META)) {
    luaL_newlib(L, methods);
    luart_name_arguments(L, "database", ':');
    lua_setfield(L, -2, "__index");
    lua_pushcfunction(L, db_close);
    lua_setfield(L, -2, "__gc");
    lua_pushcfunction(L, db_close);
    lua_setfield(L, -2, "__close");
    lua_pushcfunction(L, db_tostring);
    lua_setfield(L, -2, "__tostring");
    lua_pushliteral(L, "database");
    lua_setfield(L, -2, "__name");
  }
  lua_pop(L, 1);
  if (luaL_newmetatable(L, STMT_META)) {
    lua_pushcfunction(L, stmt_gc);
    lua_setfield(L, -2, "__gc");
    lua_pushcfunction(L, stmt_gc);
    lua_setfield(L, -2, "__close");
  }
  lua_pop(L, 1);
  luaL_newlib(L, funcs);
  lua_pushstring(L, sqlite3_libversion());
  lua_setfield(L, -2, "version");
  return 1;
}
