/*
** renamed.c
** The names that functions of the app's libraries had before. A script that
** uses one stops with an error that shows the new name. One that moved to
** another library has its new name in full, with a dot.
*/

#include <string.h>

#include "luart_libs.h"


static const struct { const char *library, *before, *now; } renamed[] = {
  {"app", "context", "app.event().source"},
  {"app", "on_screen", "is_on_screen"},
  {"bonjour", "find", "services"},
  {"crypto", "base64decode", "base64_decode"},
  {"crypto", "base64encode", "base64_encode"},
  {"crypto", "hexdecode", "hex_decode"},
  {"crypto", "hexencode", "hex_encode"},
  {"crypto", "randombytes", "random_bytes"},
  {"date", "diff", "difference"},
  {"date", "startof", "start_of"},
  {"graphics", "set_colour", "set_color"},
  {"haptics", "available", "is_available"},
  {"http", "urlencode", "url_encode"},
  {"notifications", "action", "app.event(), whose source is \"notification\""},
  {"sensors", "available", "is_available"},
  {"speech", "speaking", "is_speaking"},
  {"timers", "action", "app.event(), whose source is \"timer\""},
  {"ui", "colourpicker", "color_picker"},
  {"ui", "datepicker", "date_picker"},
  {"ui", "filepicker", "file_picker"},
  {"ui", "numberfield", "number_field"},
  {"ui", "photopicker", "photo_picker"},
  {"ui", "textfield", "text_field"},
  {"widgets", "action", "app.event().button"},
  {NULL, NULL, NULL}
};


/* __index of a library: library, key. The upvalue is the library's name. */
static int before (lua_State *L) {
  const char *library = lua_tostring(L, lua_upvalueindex(1));
  int i;
  if (lua_type(L, 2) != LUA_TSTRING) return 0;
  for (i = 0; renamed[i].library != NULL; i++)
    if (strcmp(renamed[i].library, library) == 0 &&
        strcmp(renamed[i].before, lua_tostring(L, 2)) == 0)
      return strchr(renamed[i].now, '.') != NULL
        ? luaL_error(L, "%s.%s is now %s", library, renamed[i].before,
                     renamed[i].now)
        : luaL_error(L, "%s.%s is now %s.%s", library, renamed[i].before,
                     library, renamed[i].now);
  return 0;
}


void luart_tell_renamed (lua_State *L, const char *library) {
  int i = 0;
  while (renamed[i].library != NULL && strcmp(renamed[i].library, library) != 0) i++;
  if (renamed[i].library == NULL || !lua_istable(L, -1)) return;
  lua_createtable(L, 0, 1);
  lua_pushstring(L, library);
  lua_pushcclosure(L, before, 1);
  lua_setfield(L, -2, "__index");
  lua_setmetatable(L, -2);
}
