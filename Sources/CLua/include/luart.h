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
  LUART_LIB_ALL       = 0x3FF
};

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

/*
** Creates a runtime and its Lua state, opening the libraries in 'libraries'.
** 'memory_limit' is in bytes; 0 means unlimited. Returns NULL on failure.
*/
luart_runtime *luart_new(unsigned libraries, size_t memory_limit,
                         luart_output_fn output, void *context);

/* Closes the Lua state and frees the runtime. */
void luart_close(luart_runtime *rt);

/* The underlying Lua state, for installing native bindings. */
lua_State *luart_state(luart_runtime *rt);

/* Sets the module provider consulted by 'require' (NULL to remove). */
void luart_set_module_provider(luart_runtime *rt, luart_module_fn provider);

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
