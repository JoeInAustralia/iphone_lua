/*
** luart_libs.h
** Internal interface between luart.c and the bundled libraries.
*/

#ifndef luart_libs_h
#define luart_libs_h

#include "lua.h"
#include "lauxlib.h"
#include "luart.h"

int luart_open_json (lua_State *L);
int luart_open_files (lua_State *L);
int luart_open_storage (lua_State *L);
int luart_open_date (lua_State *L);
int luart_open_regex (lua_State *L);
int luart_open_crypto (lua_State *L);

/* Configuration, read from the runtime that owns 'L'. */
int luart_file_root_count (lua_State *L);
const char *luart_file_root (lua_State *L, int i, int *writable);
const char *luart_storage_file (lua_State *L);
luart_regex_fn luart_regex_engine (void);

/*
** JSON, shared with 'storage'. luart_json_encode encodes the value at
** stack index 1 (with an optional options table at 2) and returns the
** text. luart_json_decode decodes the string at index 1; it raises an
** error for malformed text.
*/
int luart_json_encode (lua_State *L);
int luart_json_decode (lua_State *L);

/* Returns 1 if s[0..len) is valid UTF-8. */
int luart_valid_utf8 (const char *s, size_t len);

#endif
