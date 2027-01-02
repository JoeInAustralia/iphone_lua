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
int luart_open_zip (lua_State *L);
int luart_open_storage (lua_State *L);
int luart_open_date (lua_State *L);
int luart_open_regex (lua_State *L);
int luart_open_crypto (lua_State *L);
int luart_open_http (lua_State *L);
int luart_open_sqlite (lua_State *L);
int luart_open_clipboard (lua_State *L);
int luart_open_notifications (lua_State *L);
int luart_open_ui (lua_State *L);
int luart_open_shortcuts (lua_State *L);
int luart_open_graphics (lua_State *L);
int luart_open_homekit (lua_State *L);
int luart_open_smart_home (lua_State *L);
int luart_open_bluetooth (lua_State *L);
int luart_open_widgets (lua_State *L);
int luart_open_sensors (lua_State *L);
int luart_open_sound (lua_State *L);
int luart_open_camera (lua_State *L);
int luart_open_nearby (lua_State *L);
int luart_open_trigger (lua_State *L);
int luart_open_app (lua_State *L);
int luart_open_secrets (lua_State *L);
int luart_open_haptics (lua_State *L);
int luart_open_music (lua_State *L);
int luart_open_speech (lua_State *L);
int luart_open_location (lua_State *L);
int luart_open_calendar (lua_State *L);
int luart_open_timers (lua_State *L);
int luart_open_vision (lua_State *L);
int luart_open_socket (lua_State *L);
int luart_open_websocket (lua_State *L);
int luart_open_mqtt (lua_State *L);
int luart_open_webserver (lua_State *L);
int luart_open_bonjour (lua_State *L);

/*
** Registers a library that receives events with the runtime: pops its idle
** function, called at the end of every successful execution, and below it
** its event dispatcher, called by luart_dispatch with the event's text.
*/
void luart_set_events (lua_State *L, const char *library);

/* Configuration, read from the runtime that owns 'L'. */
int luart_file_root_count (lua_State *L);
const char *luart_file_root (lua_State *L, int i, int *writable);
/* Where relative paths start. */
const char *luart_home (lua_State *L);
int luart_protects_scripts (lua_State *L);
const char *luart_storage_file (lua_State *L, int shared);
int luart_shows_all_storage (lua_State *L);
const char *luart_shortcut_input (lua_State *L, size_t *length);
luart_regex_fn luart_regex_engine (void);

/*
** Modules with names of their own (modules.c). luart_module_name is the name
** of the one whose function is running, and luart_module_home its folder:
** NULL when it is the script's, or not known. luart_own_function pops a
** function and its owner, a module's table or false for the script.
** luart_open_modules changes 'require'; 'provide' gives it the modules that
** the app has.
*/
const char *luart_module_name (lua_State *L);
const char *luart_module_home (lua_State *L);
void luart_own_function (lua_State *L);
void luart_note_modules (lua_State *L);
int luart_has_modules (lua_State *L);
void luart_open_modules (lua_State *L, lua_CFunction provide);

/*
** Resolves a path the way 'files' does: relative paths start in
** luart_home, and paths outside the permitted directories (or,
** when 'writing', in read-only ones) are refused. Pushes and returns the
** resolved path, or returns NULL, pushing nothing, with '*why' set.
*/
const char *luart_resolve_path (lua_State *L, const char *given, int writing,
                                const char **why);

/*
** Why the script may not change the file at 'path' (or, when 'whole', move
** or delete it, which for a directory takes what is inside along): it is a
** script, and luart_set_protects_scripts is on. NULL when it may.
*/
const char *luart_script_guard (lua_State *L, const char *path, int whole);

/*
** Execution limits for long native calls. luart_keep_going returns zero
** once the running script has been cancelled or has run out of time ('L'
** is any thread of the runtime's state, passed as void * so that it can
** serve as a luart_continue_fn token). luart_check_stop raises the error
** that stops the script in that case, and returns otherwise.
*/
int luart_keep_going (void *L);
void luart_check_stop (lua_State *L);

/*
** Calls the host (luart_set_host) with the request table on top of the
** stack, which is popped, and optional bytes. On success pushes the
** answer's value (nil when absent), then the answer's bytes as a string
** (nil when there are none), and returns 1. On failure pushes the reason and
** its code, which is nil when the script is to blame, and returns 0: see
** luart_host_failed. Raises the stopping error when the script was
** cancelled or ran out of time while the host was working.
*/
int luart_host_request (lua_State *L, const char *payload, size_t length);

/*
** Failures. What the script does wrong, such as an argument that cannot be,
** raises an error. What it cannot help, such as a refused permission or a
** missing file, makes a function return nil, the reason in words and one of
** these codes. A person who cancels, and a search that finds nothing, give
** just nil.
*/
#define LUART_PERMISSION_DENIED "permission_denied"
#define LUART_UNAVAILABLE "unavailable"      /* not now, or not here */
#define LUART_UNSUPPORTED "unsupported"      /* never on this device */
#define LUART_TIMEOUT "timeout"
#define LUART_NOT_FOUND "not_found"          /* what an action needs */
#define LUART_CONNECTION_FAILED "connection_failed"
#define LUART_DISCONNECTED "disconnected"
#define LUART_INVALID_DATA "invalid_data"
#define LUART_READ_FAILED "read_failed"
#define LUART_WRITE_FAILED "write_failed"
#define LUART_BUSY "busy"
#define LUART_ALREADY_EXISTS "already_exists"
#define LUART_FAILED "failed"                /* anything else */

/*
** Pops the reason and pushes nil, the reason and the code; returns 3, for the
** function to return. When the script ignores what the function returns, the
** console shows the reason.
*/
int luart_fail (lua_State *L, const char *code);

/* The same for what a failed luart_host_request left; raises an error when
   the script is to blame. */
int luart_host_failed (lua_State *L);

/* Pops a message and shows it in the console, with the line of the script that
   called the running function. The script goes on. */
void luart_note (lua_State *L);
/* The same without the line. */
void luart_tell (lua_State *L);

/* For libraries written in Lua: fail(reason, code) returns the three. */
int luart_script_fail (lua_State *L);

/*
** For libraries written in Lua: clock(elapsed) returns the time since 1970 and
** the seconds since the script began, of now or of the moment with that many
** elapsed. Readings and events have both, as 'timestamp' and 'elapsed'.
*/
int luart_script_clock (lua_State *L);

/* Which code goes with 'errno' for a file at hand; 'writing' or reading. */
const char *luart_file_code (int error, int writing);

/*
** For libraries written in Lua: request(call, fields, payload) calls the
** host's service named by the function's first upvalue. Returns true and the
** answer's value, or false, the reason and its code (nil when the script is to
** blame). luart_script_exchange
** also returns the answer's bytes, after the value.
*/
int luart_script_request (lua_State *L);
int luart_script_exchange (lua_State *L);

/* For 'camera': pushes a table with the functions that make surfaces. */
int luart_open_surfaces (lua_State *L);

/*
** For libraries written in Lua: resolve(path, writing) returns the full path
** (see luart_resolve_path), or nil, a reason and a code.
*/
int luart_script_resolve (lua_State *L);

/*
** Registry key of the function of 'graphics' that shows an image in a canvas
** widget: show_image(image, widget id).
*/
#define LUART_SHOW_IMAGE_KEY "luart.graphics.show_image"

/* Registry key of the function with which 'ui' describes a widget tree. */
#define LUART_DESCRIBE_KEY "luart.ui.describe"

/*
** JSON, shared with 'storage'. luart_json_encode encodes the value at
** stack index 1 (with an optional options table at 2) and returns the
** text. luart_json_decode decodes the string at index 1; it raises an
** error for malformed text.
*/
int luart_json_encode (lua_State *L);
int luart_json_decode (lua_State *L);

/*
** Named arguments (arguments.c). luart_name_arguments wraps the functions in
** the table on top of the stack, so that scripts call them with one table of
** named arguments, while they still get these one after another. 'owner' and
** 'mark' are how their names start: "files" and '.', or "image" and ':'.
** luart_script_name_arguments(methods, kind) does the same for the methods of
** libraries written in Lua.
*/
void luart_name_arguments (lua_State *L, const char *owner, char mark);
int luart_script_name_arguments (lua_State *L);

/*
** A library's functions in Lua are called through one in C, which
** luart_stands_in knows; stand_in(f) makes one without named arguments. The
** libraries get luart_script_error as 'error', which leaves it out when it
** counts levels.
*/
int luart_stands_in (lua_CFunction f);
struct CallInfo;
int luart_is_library (const struct CallInfo *ci);
int luart_script_stand_in (lua_State *L);
int luart_script_error (lua_State *L);

/* Raises an error about an argument, by its name in functions that were
   wrapped. Stands in for luaL_argerror in the libraries. */
int luart_argerror (lua_State *L, int arg, const char *message);
#define luaL_argerror luart_argerror

/* How far a misspelled name is from a known one: 3 is too far to suggest. */
int luart_close_name (const char *given, const char *known);

/* Pushes the text of a color given as {255, 136, 0} or {red = 255, ...} and
   returns 1, or returns 0 when the value is no such table. */
int luart_push_color (lua_State *L, int index);

/* The same two for the parts in Lua: color(value) and closest(name, ...). */
int luart_script_color (lua_State *L);
int luart_script_closest (lua_State *L);

/* Has the library on top of the stack say what its functions are called now,
   when a script uses a name that they had before (renamed.c). */
void luart_tell_renamed (lua_State *L, const char *library);

/* Returns 1 if s[0..len) is valid UTF-8. */
int luart_valid_utf8 (const char *s, size_t len);

#endif
