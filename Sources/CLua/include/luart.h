/*
** luart.h
** Host runtime support for the embedded Lua interpreter: resource-limited
** allocation, cancellation and execution limits, output capture, sandboxed
** standard libraries and protected execution with error details.
**
** Everything here is plain C so that it can be shared by every platform
** target and tested independently of the Swift layer.
*/

#ifndef luart_h
#define luart_h

#include <stddef.h>
#include <stdint.h>

#include "lua.h"
#include "lauxlib.h"
#include "lualib.h"

#ifdef __cplusplus
extern "C" {
#endif

/* Output streams passed to the output callback. */
typedef enum luart_stream {
  LUART_STDOUT = 1,
  LUART_STDERR = 2
} luart_stream;

/* Outcome of luart_execute. */
typedef enum luart_status {
  LUART_OK = 0,
  LUART_SYNTAX_ERROR = 1,
  LUART_RUNTIME_ERROR = 2,
  LUART_MEMORY_LIMIT = 3,
  LUART_INSTRUCTION_LIMIT = 4,
  LUART_TIME_LIMIT = 5,
  LUART_CANCELLED = 6,
  LUART_OUT_OF_MEMORY = 7,
  LUART_ERROR_IN_HANDLER = 8
} luart_status;

/* Standard library selection (bit mask). */
enum {
  LUART_LIB_BASE      = 1 << 0,   /* always opened */
  LUART_LIB_PACKAGE   = 1 << 1,
  LUART_LIB_COROUTINE = 1 << 2,
  LUART_LIB_TABLE     = 1 << 3,
  LUART_LIB_IO        = 1 << 4,
  LUART_LIB_OS        = 1 << 5,
  LUART_LIB_STRING    = 1 << 6,
  LUART_LIB_MATH      = 1 << 7,
  LUART_LIB_UTF8      = 1 << 8,
  LUART_LIB_DEBUG     = 1 << 9,
  LUART_LIB_STANDARD  = 0x3FF,
  /* bundled libraries (see Sources/CLua/libs) */
  LUART_LIB_JSON      = 1 << 10,
  LUART_LIB_FILES     = 1 << 11,
  LUART_LIB_STORAGE   = 1 << 12,
  LUART_LIB_DATE      = 1 << 13,
  LUART_LIB_REGEX     = 1 << 14,
  LUART_LIB_CRYPTO    = 1 << 15,
  LUART_LIB_HTTP      = 1 << 16,
  LUART_LIB_SQLITE    = 1 << 17,
  LUART_LIB_CLIPBOARD = 1 << 18,
  LUART_LIB_NOTIFICATIONS = 1 << 19,
  LUART_LIB_UI        = 1 << 20,
  LUART_LIB_SHORTCUTS = 1 << 21,
  LUART_LIB_GRAPHICS  = 1 << 22,
  LUART_LIB_HOMEKIT   = 1 << 23,
  LUART_LIB_WIDGETS   = 1 << 24,
  LUART_LIB_SENSORS   = 1 << 25,
  LUART_LIB_SOUND     = 1 << 26,
  LUART_LIB_CAMERA    = 1 << 27,
  LUART_LIB_NEARBY    = 1 << 28,
  LUART_LIB_TRIGGER   = 1 << 29,
  LUART_LIB_APP       = 1 << 30
};
/* These do not fit in an enum's constants. */
#define LUART_LIB_SECRETS   (UINT64_C(1) << 31)
#define LUART_LIB_HAPTICS   (UINT64_C(1) << 32)
#define LUART_LIB_MUSIC     (UINT64_C(1) << 43)
#define LUART_LIB_SPEECH    (UINT64_C(1) << 33)
#define LUART_LIB_LOCATION  (UINT64_C(1) << 34)
#define LUART_LIB_TIMERS    (UINT64_C(1) << 35)
#define LUART_LIB_VISION    (UINT64_C(1) << 36)
#define LUART_LIB_SOCKET    (UINT64_C(1) << 37)
#define LUART_LIB_WEBSOCKET (UINT64_C(1) << 38)
#define LUART_LIB_MQTT      (UINT64_C(1) << 39)
#define LUART_LIB_WEBSERVER (UINT64_C(1) << 40)
#define LUART_LIB_BONJOUR   (UINT64_C(1) << 41)
#define LUART_LIB_BLUETOOTH (UINT64_C(1) << 42)
#define LUART_LIB_CALENDAR  (UINT64_C(1) << 44)
#define LUART_LIB_ZIP       (UINT64_C(1) << 45)
#define LUART_LIB_SMART_HOME (UINT64_C(1) << 46)
#define LUART_LIB_ALL       ((UINT64_C(1) << 47) - 1)
#define LUART_LIB_BUNDLED   (LUART_LIB_ALL & ~(uint64_t)LUART_LIB_STANDARD)

/* Receives text written by print, io.write, io.stdout and io.stderr. */
typedef void (*luart_output_fn)(void *context, luart_stream stream,
                                const char *data, size_t length);

/*
** Supplies the source of a module for 'require', or NULL when the provider
** does not know the module. The returned buffer must be allocated with
** malloc; the runtime frees it.
*/
typedef char *(*luart_module_fn)(void *context, const char *name,
                                 size_t *length);

typedef struct luart_runtime luart_runtime;

/* The codes of the failures that the libraries' functions return, from 0;
   NULL after the last. */
const char *luart_failure_code(int i);

/*
** Creates a runtime and its Lua state, opening the libraries in 'libraries'.
** 'memory_limit' is in bytes; 0 means unlimited. Returns NULL on failure.
*/
luart_runtime *luart_new(uint64_t libraries, size_t memory_limit,
                         luart_output_fn output, void *context);

/* Closes the Lua state and frees the runtime. */
void luart_close(luart_runtime *rt);

/* The underlying Lua state, for installing native bindings. */
lua_State *luart_state(luart_runtime *rt);

/* Sets the module provider consulted by 'require' (NULL to remove). */
void luart_set_module_provider(luart_runtime *rt, luart_module_fn provider);

/*
** What a module says about itself in the comment that its source starts with:
** "-- module: joe.tides" and "-- version: 1.2". Empty when it does not, and
** 'problem' says what is wrong with them, or is NULL.
*/
#define LUART_MODULE_NAME 60
#define LUART_MODULE_VERSION 30
typedef struct luart_module_info {
  char name[LUART_MODULE_NAME + 1];
  char version[LUART_MODULE_VERSION + 1];
  const char *problem;
} luart_module_info;
void luart_module_header(const char *source, size_t length,
                         luart_module_info *info);

/* Whether version 'a' comes before 'b': "1.9" before "1.10". */
int luart_module_older(const char *a, const char *b);

/* Sets package.path. */
void luart_set_module_path(luart_runtime *rt, const char *path);

/* Memory accounting. 0 means unlimited. */
void luart_set_memory_limit(luart_runtime *rt, size_t limit);
size_t luart_memory_used(luart_runtime *rt);

/*
** Per-execution limits. 0 disables a limit. Limits apply to each call of
** luart_execute and are measured from its start.
*/
void luart_set_instruction_limit(luart_runtime *rt, uint64_t instructions);
void luart_set_time_limit(luart_runtime *rt, double seconds);

/*
** When the script began, which the times that its libraries give count from:
** seconds on the clock of ProcessInfo.systemUptime. By default that is when
** the runtime was made.
*/
void luart_set_started(luart_runtime *rt, double seconds);

/*
** Requests cancellation of the running execution. Safe to call from any
** thread. The request stays pending until luart_reset_cancel is called, so
** a request made just before an execution starts is not lost; callers reset
** it before starting work that should not see an old request.
*/
void luart_cancel(luart_runtime *rt);
void luart_reset_cancel(luart_runtime *rt);
int luart_cancel_requested(luart_runtime *rt);

/* Instructions executed by the last (or current) execution (approximate). */
uint64_t luart_instruction_count(luart_runtime *rt);

/*
** Compiles and runs 'code'. When 'repl' is non-zero the code is first tried
** as an expression ("return <code>"), the way the standalone interpreter
** does. On LUART_OK the returned values are left on the stack, followed by
** the same number of display strings (made with __tostring where present);
** '*nresults' receives the number of returned values, so the stack holds
** 2 * nresults new slots. On failure nothing is left on the stack and the
** error details are available from the luart_error_* functions until the
** next execution.
*/
luart_status luart_execute(luart_runtime *rt, const char *code,
                           size_t length, const char *chunkname, int repl,
                           int *nresults);

/*
** Delivers an event from the app (JSON text) to a library that takes them,
** 'ui' or 'graphics', which runs the script's callback for it. Limits,
** cancellation and error details work as for luart_execute; nothing is
** left on the stack. Fails with LUART_RUNTIME_ERROR when the library is not
** open.
*/
luart_status luart_dispatch(luart_runtime *rt, const char *library,
                            const char *event, size_t length);

/*
** Non-zero when the last execution (or dispatch) ended because the script
** called os.exit, which counts as success.
*/
int luart_exited(luart_runtime *rt);

/*
** Pushes the JSON text of the value at 'index' (on the stack left by
** luart_execute) and returns it, with its length in '*length'. Returns NULL,
** pushing nothing, when the value cannot be encoded (a function, or a table
** holding one, for example).
*/
const char *luart_json_text(luart_runtime *rt, int index, size_t *length);

/*
** {======================================================
** Configuration of the bundled libraries
** =======================================================
*/

/*
** Directories the 'files' library may use. Relative paths start in the first
** one added, unless luart_set_home says otherwise. Paths are resolved (symbolic links included) when
** added. 'writable' zero makes a directory read-only.
*/
void luart_clear_file_roots(luart_runtime *rt);
int luart_add_file_root(luart_runtime *rt, const char *path, int writable);

/*
** The directory in which relative paths start, such as the script's own. It
** gives no access by itself. NULL for the first permitted directory.
*/
void luart_set_home(luart_runtime *rt, const char *path);

/*
** Whether to keep the script from changing, replacing, moving or deleting
** the .lua files that are there, with any library ('io' and 'os' too). It
** can still make new ones. Off at first.
*/
void luart_set_protects_scripts(luart_runtime *rt, int protects);

/*
** Files holding the 'storage' library's values (a JSON object each): the
** script's own, and those that all scripts share. NULL keeps the values in
** memory for the life of the runtime.
*/
void luart_set_storage_path(luart_runtime *rt, const char *path,
                            const char *shared_path);

/*
** Whether 'storage' works with all values in a file, those of modules
** included, by the keys that they have there: "\x1Fjoe.tides\x1Fkey". For an
** app that lists them.
*/
void luart_set_shows_all_storage(luart_runtime *rt, int shows);

/*
** The input that a shortcut passed to the script, which 'shortcuts.input'
** returns. NULL for none. Returns zero when out of memory.
*/
int luart_set_shortcut_input(luart_runtime *rt, const char *text,
                             size_t length);

/* The 20 bytes of the SHA-1 digest, which opening a WebSocket needs. */
void luart_sha1(const void *data, size_t length, unsigned char *digest);

/* The 32 bytes of the SHA-256 digest, for pairing with smart home hubs. */
void luart_sha256(const void *data, size_t length, unsigned char *digest);

/* Flags for regular expressions. */
enum {
  LUART_REGEX_CASELESS  = 1 << 0,   /* i */
  LUART_REGEX_MULTILINE = 1 << 1,   /* m: ^ and $ match at line breaks */
  LUART_REGEX_DOTALL    = 1 << 2,   /* s: . matches line breaks */
  LUART_REGEX_EXTENDED  = 1 << 3    /* x: whitespace and # comments ignored */
};

/*
** Result of a regular expression search. Offsets are in bytes from the
** start of the subject. 'ranges' holds, for each match, (groups + 1) pairs
** of start and end offsets: the whole match first, then each group. A group
** that did not take part in the match has LUART_REGEX_NONE for both. The
** engine allocates 'ranges' and 'error' with malloc; the runtime frees them.
*/
#define LUART_REGEX_NONE ((size_t)-1)

typedef struct luart_regex_result {
  char *error;          /* set when the pattern is invalid */
  size_t groups;
  size_t matches;
  size_t *ranges;
} luart_regex_result;

/*
** Finds up to 'max_matches' successive matches (0 for all) in 'subject',
** starting at byte offset 'start'. Pattern and subject are valid UTF-8.
*/
typedef void (*luart_regex_fn)(const char *pattern, size_t pattern_length,
                               unsigned flags, const char *subject,
                               size_t subject_length, size_t start,
                               size_t max_matches, luart_regex_result *result);

/*
** Installs the regular expression engine used by the 'regex' library, for
** every runtime. Without one, 'regex' functions raise errors.
*/
void luart_set_regex_engine(luart_regex_fn engine);

/*
** Services of the host (network, clipboard, notifications, interface,
** shortcuts, graphics, homekit, smart_home, widgets, sensors, sound, camera, nearby,
** trigger, app, secrets, haptics, music, speech, location), reached through one
** callback. The runtime fills in a request: JSON text naming the service and
** the call, with its arguments, and optional bytes (such as an HTTP body). The host
** answers with JSON text, {"value": ...} or
** {"error": "message"}, and optional bytes, allocated with malloc; the
** runtime frees them.
**
** The host may wait for an answer, for example from the network, but
** should call 'keep_going' (with 'token') every few tenths of a second and
** give up, answering anything, once it returns zero: the script has been
** cancelled or has run out of time.
*/
typedef int (*luart_continue_fn)(void *token);

typedef struct luart_host_call {
  const char *request;          /* JSON */
  size_t request_length;
  const char *payload;          /* may be NULL */
  size_t payload_length;
  luart_continue_fn keep_going;
  void *token;
  /* answered by the host */
  char *result;                 /* JSON */
  size_t result_length;
  char *result_payload;         /* may be NULL */
  size_t result_payload_length;
} luart_host_call;

typedef void (*luart_host_fn)(void *context, luart_host_call *call);

/*
** Sets the host service callback, called with the runtime's context.
** Without one, the 'http', 'clipboard' and 'notifications' functions fail
** with "not available".
*/
void luart_set_host(luart_runtime *rt, luart_host_fn host);

/* }====================================================== */


/* Error details of the last failed execution. */
const char *luart_error_message(luart_runtime *rt);
const char *luart_error_traceback(luart_runtime *rt);   /* may be NULL */
const char *luart_error_source(luart_runtime *rt);      /* may be NULL */
int luart_error_line(luart_runtime *rt);                /* -1 if unknown */
int luart_error_incomplete(luart_runtime *rt);   /* syntax error at <eof> */

#ifdef __cplusplus
}
#endif

#endif
