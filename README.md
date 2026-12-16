# Lua IDE

A self-contained Lua programming environment for macOS and iPhone. This repository holds the shared Swift packages: the runtime (Phase 1) and the function metadata used for code entry (Phase 3).

## LuaRuntime package

A Swift package that embeds the official Lua 5.4 interpreter and runs Lua code with output capture, error details, cancellation and resource limits. It targets iOS 17 and macOS 14, and also builds on Linux so the tests can run anywhere.

```swift
import LuaRuntime

let lua = try LuaInterpreter(
    configuration: LuaConfiguration(
        memoryLimit: 64 * 1024 * 1024,
        timeLimit: 10,
        moduleDirectories: [projectURL]
    ),
    output: { stream, text in console.append(text, isError: stream == .standardError) }
)

try lua.execute("print('hello')")              // runs a chunk
let values = try lua.evaluate("1 + 1")         // REPL entry: [.integer(2)]
try await lua.execute(fileAt: mainURL)         // cancelling the Task stops the script
lua.cancel()                                   // from any thread
```

### What it provides

| Feature | How |
|---|---|
| Execution | `execute(_:chunkName:)`, `execute(fileAt:)`, synchronous and `async` |
| REPL | `evaluate(_:)` tries the entry as an expression first, as the `lua` program does. Globals persist between calls; `isIncompleteInput` on a syntax error means the entry needs more lines |
| Output capture | `print`, `io.write`, `io.stdout`, `io.stderr` and `warn` go to the output handler |
| Errors | `LuaError` with kind (syntax, runtime, limits, cancelled), message, source, line and traceback. The line is the one the message names, so `error(msg, 2)` points at the caller |
| Cancellation | `cancel()` or Task cancellation. A `pcall` in the script cannot swallow it |
| Limits | Memory (custom allocator), instructions and wall-clock time per execution. All three can be changed between executions |
| Modules | `require` searches `moduleDirectories` (`name.lua`, `name/init.lua`) and an optional `moduleProvider` closure, for example for unsaved editor buffers |
| Isolation | Each `LuaInterpreter` is a separate Lua state |

### Restrictions

- `os.exit`, `os.execute`, `io.popen`, `package.loadlib` and `debug.sethook` raise "not supported" errors.
- `load`, `loadfile`, `dofile` and `require` accept source text only. Binary chunks can crash the interpreter.
- Native (C) modules cannot be loaded, and Lua's default search paths are cleared.
- Limits are checked every 1,000 VM instructions. A single long C call, such as a pathological pattern match, is not interrupted until it returns. Memory use still stops at the memory limit.
- Executions on one interpreter run one at a time. Output and module callbacks run on the executing thread and must not call back into the same interpreter.

### Layout

- `Sources/CLua/lua`, `Sources/CLua/include`: Lua 5.4.9, unmodified, from [github.com/lua/lua](https://github.com/lua/lua) at tag `v5.4.9` (commit `312b9ef`). The standalone `lua.c`, `luac.c`, `onelua.c` and the test files `ltests.*` are left out. Lua is MIT licensed; the notice is at the end of `lua.h`.
- `Sources/CLua/luart.c`: the host runtime in C (allocator, hook, output, sandbox, protected execution).
- `Sources/LuaRuntime`: the Swift API.
- `Tests/LuaRuntimeTests`: XCTest suite.

To update Lua, replace the files in `Sources/CLua/lua` and the four public headers in `Sources/CLua/include` (`lua.h`, `luaconf.h`, `lualib.h`, `lauxlib.h`) from a newer 5.4 tag and run the tests.

## LuaMetadata module

Machine-readable descriptions of functions, from which the IDE builds documentation, the function catalogue, completion lists, call templates with placeholders, and argument checks. It depends only on Foundation. The format is described in [Docs/function-metadata.md](Docs/function-metadata.md).

```swift
import LuaMetadata

let catalog = try Catalog.standard()                 // Lua keywords, templates and standard library
let find = catalog.entry(named: "string.find")!
find.callLabel()      // "string.find(s, pattern [, init [, plain]])"
find.snippet()        // "string.find(${1:s}, ${2:pattern}${3:, ${4:init}${5:, ${6:plain}}})"
let insertion = try Snippet(parsing: find.snippet()).expand()   // text and placeholder ranges
catalog.search("sqrt")                               // catalogue search
catalog.members(of: "math")                          // completions after "math."
catalog.checkArguments([.string("x")], toFunction: "string.find")
// bad argument #2 to 'find' (string expected, got no value)
```

The descriptions are in `Sources/LuaMetadata/Libraries`, one JSON file per library. The tests check that they cover exactly the functions the interpreter has and run every example that states its output.

### Testing

```sh
swift test
```

CI runs the tests on Linux, macOS and the iOS Simulator, and builds for iOS devices.
