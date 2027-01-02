# Lua IDE

A self-contained Lua programming environment for macOS and iPhone. This repository holds the shared Swift packages, the runtime (Phase 1) and the function metadata used for code entry (Phase 3), and a thin iPhone editor prototype that uses the runtime.

## iPhone editor prototype

`App/` holds a minimal iOS 17 app: a code editor for Lua scripts, with a Run button, an output console, actions for the Shortcuts app and Home Screen widgets.

- Editor: [Runestone](https://github.com/simonbs/Runestone) with tree-sitter Lua syntax highlighting, line numbers, bracket and quote pairing, Lua auto-indentation and find and replace (Command-F with a hardware keyboard). Light and dark appearance.
- Completion bar, above the keyboard keys: completions for the word being typed (keywords, templates, standard library functions, local and global variables, your functions, table fields, the fields and methods of what functions return and give to callbacks, modules), best first, with the signature and summary of the top one. Tap one to insert it. Tab accepts the highlighted one with a hardware keyboard. Hold one to see its documentation.
- Templates with placeholders: functions insert a call with the arguments it needs, by name, and a placeholder for each value (inside the table, completion offers the names of the others), and `if`, `for`, `while`, `function`, `local` and others insert the whole statement. The first placeholder is selected; type to replace it, and move with the ⇤ ⇥ keys on the keyboard bar (Tab and Shift-Tab on a hardware keyboard). Optional arguments sit in one placeholder with their comma, so deleting it removes them. While a placeholder is selected, the bar shows the argument's type and description and offers values for it.
- Catalog (the book button, in the toolbar and on the keyboard bar, or Control-Space): every function, template and keyword, by library and category, with search, signatures, arguments, return values and examples. The ⊕ button or Insert puts the entry in the editor.
- Keyboard bar: previous and next placeholder, catalog, outdent, indent, cursor arrows, common Lua punctuation, undo, redo and hide keyboard.
- Run and Stop: each run gets a fresh `LuaInterpreter`; Stop cancels it. Command-R runs on a hardware keyboard.
- Console: standard output, standard error (orange) and errors (red). Tap an error to jump to its line. The console folds away while you type and opens again on Run.
- Console prompt, under the output: type a line of Lua and press Return to run it and see its value (blue), with tables written out. It works in the interpreter of the last run, so it sees the script's globals (not its `local` variables), and variables, `local` ones included, are kept from one entry to the next. Run starts afresh. Return adds a line to an entry that needs more, such as `for i = 1, 3 do`; ↑ brings back earlier entries. It has the editor's keyboard bar, completions and catalog.
- Interfaces and canvases: a script that shows a `ui` screen or a `graphics` canvas opens over the editor and keeps running until it is closed.
- Scripts, the screen the app opens on: the `.lua` files in the app's Documents folder, which the Files app shows, and its folders. Tap a script to open it and go back to close it, which also stops it if it is running; + makes a new one. The ⋯ button beside a script (or touching and holding it) shares, renames, moves, duplicates or deletes it; swiping left renames or deletes. Deleting asks first. The open script is saved as you type and when you close it.
- Folders: tap one to show or hide what is in it. New Folder is in the ⋯ menu at the top, and Move To in a script's own menu. A script in a folder starts there: relative paths, with every library, are in its folder (`"../notes.txt"` is one folder up), and `require` looks beside the script before it looks in the Documents folder. So a folder of scripts, pictures and data works under any name. From elsewhere, a module in a folder is `require "folder.module"`. Modules with names of their own are [below](#modules).
- Zipped folders: Share in a folder's menu makes a zip of it, without hidden files. Stored values and secrets are not in the folder, so they are not in the zip. A zip from another app, or from Import Scripts or Zip in the ⋯ menu, shows its files first and then becomes a folder, without running anything. When you have a different folder with that name, it asks whether to keep both or replace yours. In a replaced folder, scripts that are still there keep their stored values, and new ones start with none.
- Scripts from other apps: tap a `.lua` file in Mail, Messages or Files, or share it to this app, or use Import Scripts or Zip in the ⋯ menu. The app adds a copy and opens it in the editor, without running it. When you have a different script with that name, it asks whether to keep both or replace yours. A module with a name of its own counts as a version of yours only if the names are the same; the question then shows both versions. Another person's `tides.lua` goes to `ann/tides.lua`, for `ann.tides`.
- Shortcuts, widgets and `tap` addresses still find a script that was renamed or moved in the app (`ScriptMoves`), until another script gets its old name. They do not follow changes made in the Files app. Scripts that name other scripts, as in `require`, need the new name; the app says so when a module can no longer be found.

### Shortcuts

The app adds these actions to the Shortcuts app. The first and the last three run without opening the app.

| Action | What it does |
|---|---|
| Run Lua Script | Runs one of your scripts with an optional input and gives back its result |
| Run Lua Script on Screen | Opens the app and runs one of your scripts there, with an optional input |
| Open Lua Script | Opens the app with one of your scripts in the editor, without running it |
| Run Open Lua Script | Opens the app and runs the script that is open in the editor |
| Open Lua | Opens the app |
| Trigger Lua Script | Opens the app and signals the running script, if it uses the trigger "siri" (see Triggers) |
| Run Lua Code | Does what Run Lua Script does, for code typed into the action |
| Get Lua Value | Reads a value kept with `storage.set` (text as it is, other values as JSON): a script's own, or without a script one that all scripts share |
| Set Lua Value | Keeps text under a name for `storage.get`; without a value, removes it. A script's own, or without a script one that all scripts share, which they read with `scope = "shared"` |

Input and result, with the `shortcuts` library:

- `shortcuts.input()` is the action's input as text. Pass a Dictionary (or a list) and it arrives as JSON, which `shortcuts.input_json()` decodes into a table. Outside Shortcuts both return `nil`, so a script can fall back to test values: `local place = shortcuts.input_json() or {latitude = 31.78, longitude = 35.22}`.
- What the script returns is the action's result: text as it is, numbers and booleans as text, and tables as JSON. Get Dictionary from Input turns JSON into a Shortcuts dictionary, and Get Dictionary Value reads its fields. A script that returns nothing gives back what it printed.
- Scripts run from Shortcuts have 25 seconds and 128 MB, since Shortcuts gives an action about 30 seconds in the background. They cannot show `ui` screens, dialogs or a `graphics` canvas, but can draw into images and save them. Errors stop the shortcut with the Lua error message, such as `sunset.lua:12: attempt to index a nil value`.

Run Lua Script on Screen is for scripts that need the screen: `ui` interfaces, `graphics`, `homekit`, `sensors`, `sound`, `camera`, `nearby`, `bluetooth` and `trigger`. It has no time limit; the shortcut goes on without waiting and gets no result.

Siri knows these without a shortcut:

| Say | What it does |
|---|---|
| "LuaScript *shabbat*", "Run LuaScript *shabbat*", "Execute LuaScript *shabbat*", "Run *shabbat* in Lua" | Runs the script on screen |
| "Open LuaScript *shabbat*", "Open *shabbat* in Lua" | Opens the script without running it |
| "Run LuaScript", "Execute LuaScript" | Runs the script that is open in the editor; when none is, asks which |
| "Open LuaScript" | Opens the app |
| "Trigger LuaScript" | Sets off the trigger "siri" of the running script |
| "Run a script in Lua", "Open a script in Lua" | Asks which script |

The script's name is its file name without `.lua` and its folder, with `-` and `_` as spaces: "LuaScript *don't wake the dragon*" is `dont-wake-the-dragon.lua`. Short names such as "main" and "temp" are hard for Siri to match. "Lua", "LuaScript" and "Lua Editor" all mean the app. A shortcut with the Run Lua Script on Screen action also runs when you say the shortcut's own name.

Siri needs the phrases in the language it is set to (the `AppShortcuts.strings` files): any of its kinds of English.

For example, to pass the current location to a script: Get Current Location; Dictionary with `latitude` set to the location's Latitude and `longitude` to its Longitude; Run Lua Script with the Dictionary as input; Get Dictionary from Input; Get Dictionary Value.

`shortcuts.run({name, input = ...})` runs a shortcut from a script and returns its result. It uses the Shortcuts app's documented `x-callback-url` interface: Shortcuts comes to the front, runs the shortcut, then reopens this app (URL scheme `luaeditor`) with the result. So it works only while the app is on screen, not from a script a shortcut is running, and the script waits until Shortcuts returns.

The actions need no paid developer account: they work in the Simulator and on an iPhone with a free Personal Team. After installing a new build, open the app once so that Shortcuts sees the actions.

### Home Screen widgets

A script fills the app's widgets with contents made with `ui`:

```lua
widgets.show({
  ui.vstack({
    ui.label({text = "Shabbat", style = "headline"}),
    ui.label({text = "Candles 7:49 PM"}),
    ui.label({text = "Havdalah 8:51 PM", color = "secondary"}),
  }),
  refresh = 12 * 3600,
})
```

To set one up: run the script once in the app, add the **Lua** widget to the Home Screen (small, medium or large), then touch and hold it and choose **Edit Widget** to pick the script. A new widget starts with the script that last filled one.

| To | Use |
|---|---|
| Change what shows at set times, without running the script | `widgets.timeline({entries = {{at = time, contents}, ...}})` |
| Give a size its own contents | `small`, `medium`, `large` |
| Run a script in the app when the widget is tapped | `tap = "tasks.lua"` (or a web address). Without it, tapping opens the script in the editor |
| Run the script from a button, without opening the app | `ui.button({title = "Done", action = "done"})`; the script gets `"done"` as `app.event().button` |

The widget changes whenever the script shows something new: when you run it, when a shortcut runs it (the way to keep it right for your current location), when one of its buttons is tapped, and when iOS runs it after `refresh` seconds. iOS picks the exact time.

When iOS refreshes the widget the script runs in the widget extension, with 20 seconds and 12 MB. It works on a read-only copy of the scripts folder (scripts, and other files up to 1 MB each and 20 MB in all), so it can use `require` and read files but not write them; `storage` works as everywhere. An error leaves the widget as it was, and the script runs again an hour later. Buttons and shortcuts run the script in the app, with none of these restrictions.

[Examples/shabbat-widget.lua](Examples/shabbat-widget.lua) shows the next Shabbat and holiday times.

The app and the extension share an app group, `group.<prefix>.LuaEditor`, whose name comes from `App/Config` like the bundle identifiers. The values of `storage` are kept there, in a file for each script and `storage.json` for the shared ones, where values from before scripts had their own are. A free Personal Team can sign both.

### Run it in the iOS Simulator

You need a Mac with Xcode 16 or later; the `timers` library needs Xcode 26 and iOS 26. A paid Apple developer account is not needed.

1. Clone the repository: `git clone https://github.com/JoeInAustralia/iphone_lua.git`
2. Open `App/LuaEditor.xcodeproj` in Xcode (double-click it, or `open App/LuaEditor.xcodeproj`).
3. Wait for Xcode to fetch the packages (Runestone and TreeSitterLanguages); the status bar at the top shows the progress.
4. In the toolbar at the top, check that the scheme is **LuaEditor**, and choose an iPhone simulator, such as **iPhone 16**, as the run destination.
5. Press **Command-R** (or the ▶ button). The Simulator opens with the app.

In the Simulator the Mac keyboard types into the editor and the on-screen keyboard is hidden. To see the on-screen keyboard and the keyboard bar, choose **I/O > Keyboard > Toggle Software Keyboard** (Command-K).

If Xcode reports a package error, choose **File > Packages > Reset Package Caches**. The Simulator needs no development team.

Run the app's tests with **Command-U**.

### Run it on your iPhone

Any Apple ID works, as a free Personal Team (add it in **Xcode > Settings > Accounts**); the app then runs for 7 days at a time. Put your team and bundle identifier in a local file that git ignores, so pulls never conflict with them:

1. Copy `App/Config/Local.xcconfig.example` to `App/Config/Local.xcconfig`.
2. Set `DEVELOPMENT_TEAM` to your 10-character Team ID and `BUNDLE_ID_PREFIX` to a prefix of your own, such as `com.yourname` (the app becomes `com.yourname.LuaEditor`, and its widgets `com.yourname.LuaEditor.Widgets`).
3. Reopen the project in Xcode, choose your iPhone as the run destination and press Command-R.

Don't change the team or bundle identifier under **Signing & Capabilities**: Xcode writes those into the project file, which git tracks.

### Changing the Xcode project

The project is generated by [XcodeGen](https://github.com/yonaskolb/XcodeGen) from `App/project.yml`. Edit `project.yml`, then run `xcodegen` in `App/` (`brew install xcodegen`). Adding source files to the folders in `App` also needs a regeneration.

## LuaCompletion module

Code intelligence with no user interface code, so the macOS and iOS editors can share it. It depends only on `LuaMetadata`.

- `LuaLexer`: tokens with UTF-16 ranges; tolerates unfinished strings and comments.
- `DocumentIndex`: the document's locals (with their scopes), parameters, globals, functions and their parameters, table fields (`t.x = ...`, `function t:m()`, `local t = { x = 1 }`), aliases (`local s = string`), `require`d modules and simple value types (`local f = io.open(...)` is a `file`). It scans tokens rather than parsing, so half-typed code still gives results.
- `CompletionEngine.complete(text:cursor:explicit:)`: the context at the caret (a name, a member after `.` or `:`, a `require` string, a new name, or a comment or string) and the ranked completion items, each with the LSP snippet to insert, its signature or outline, summary and the parameter behind each placeholder. `TypeInference` finds out what a value is from what the descriptions say that functions return and call their callbacks with. `argumentSuggestions(for:text:cursor:)` gives values for a selected placeholder.
- `SnippetSession` and `SnippetNavigator`: the placeholders of inserted snippets, nested inside each other, kept up to date as the text changes, with next and previous, linked copies, and removal of placeholders whose text was deleted.

```swift
let engine = CompletionEngine(catalog: try Catalog.standard())
let result = engine.complete(text: "local s = 'x'\ns:up", cursor: 18)
result.items.first?.snippet          // "upper()"
result.context.replacement           // 16..<18, the range the item replaces
```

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
| Output capture | `print`, `io.write`, `io.stdout`, `io.stderr` and `warn` go to the output handler; `io.output(file)` sends `io.write` to a file instead, and `io.output(io.stdout)` switches back |
| Errors | `LuaError` with kind (syntax, runtime, limits, cancelled), message, source, line and traceback. The line is the one the message names, so `error(msg, 2)` points at the caller |
| Cancellation | `cancel()` or Task cancellation. A `pcall` in the script cannot swallow it |
| Limits | Memory (custom allocator), instructions and wall-clock time per execution. All three can be changed between executions |
| Modules | `require` searches `moduleDirectories` (`name.lua`, `name/init.lua`) and an optional `moduleProvider` closure, for example for unsaved editor buffers. Modules that give their name have their own globals, values, ids and folder ([below](#modules)); `LuaModuleInfo` reads the name and version |
| Isolation | Each `LuaInterpreter` is a separate Lua state |
| Bundled libraries | `json`, `files`, `storage`, `date`, `calendar`, `regex`, `crypto`, `http`, `sqlite`, `clipboard`, `notifications`, `ui`, `shortcuts`, `graphics`, `homekit`, `widgets`, `sensors`, `sound`, `camera`, `nearby`, `trigger`, `app`, `secrets`, `haptics`, `music`, `speech`, `location`, `timers`, `vision`, `socket`, `websocket`, `mqtt`, `webserver`, `bonjour`, `bluetooth`, `zip` and `smart_home` (below) |

### Bundled libraries

Opened by default alongside the standard libraries; choose with `LuaConfiguration.libraries` (`.standard`, `.bundled`, `.all`, or individual ones such as `.json`). Their functions are documented, with examples, in `Sources/LuaMetadata/Libraries`.

Unlike Lua's own functions, theirs take their arguments by name, in one table:

```lua
files.write({"notes.txt", data = "Milk"})
local text = assert(files.read("notes.txt"))
```

- The value that a function acts on, such as the file here, may go first without its name, and without the table when it is the only one. It may also be named.
- A table alone is always the arguments, so a list has a name: `music.play({tune = {60, 64, 67}})`. Functions that take any value (`json.encode`, `phone:ask`, `websocket:send`) have it in front, and the other arguments in a second table: `json.encode(data, {indent = 2})`.
- Points and sizes are `{10, 20}` or `{x = 10, y = 20}`, rectangles `{x = , y = , width = , height = }`, colors a name, `"#FF8800"`, `{255, 136, 0}` or `{red = , green = , blue = , alpha = }`, and places `{latitude = , longitude = }`.
- `seconds` is how long something lasts, `timeout` the longest wait, `delay` the time before it starts, `interval` the time between repeats and `rate` how many a second.
- A function of yours that is told more than one thing gets one table with named fields.
- A missing, unknown or unsuitable argument is an error that names it, before the function does anything (`arguments.c`). A call with its values one after another stops with an error that shows how to write it, and so does a name that a function had before.

They fail alike too:

```lua
local here, reason, code = location.current()
if not here then
  if code == "permission_denied" then print("Allow it in Settings") else print(reason) end
end
local photo = assert(camera.take_photo())   -- a failure ends the script
```

- A mistake in the script, such as a missing argument, is an error. What the phone, the user or the network refuses returns `nil`, the reason in words and a code: `permission_denied`, `unavailable` (not now or not here), `unsupported` (never on this device), `timeout`, `not_found`, `connection_failed`, `disconnected`, `invalid_data`, `read_failed`, `write_failed`, `busy`, `already_exists` or `failed`. The list is `LuaFailureCode` in `Failures.swift`, and in `luart.c`.
- When the script does not look at the results, the console shows the line and the reason, and the script goes on.
- A search for one thing that finds nothing, and a dialog or picker that the user cancels, return just `nil`. A search for all returns an empty list.
- Mistakes in SQL, and drawing where there is no canvas, stay errors.
- Events and readings have `timestamp` (Unix time, for comparing with other devices) and `elapsed` (seconds since the script started, as `app.elapsed` tells). Events of an object have that object: `event.device`, `event.accessory`, `event.websocket`, `event.widget`.
- Angles are in degrees, except in Lua's own `math`, and clockwise is positive:

| Angle | 0 is | Positive | Range |
|---|---|---|---|
| `graphics.rotate` | not turned | clockwise | any |
| `graphics.arc`, `graphics.sector` | to the right | clockwise: 90 is down | any |
| Compass `heading`, `course`, `location.bearing` | north | clockwise: 90 is east | 0 up to 360 |
| `yaw` of the phone and of AirPods | where it pointed when measuring began | clockwise, seen from above | above -180 to 180 |
| `yaw` of a face | towards the camera | turned to its own right | above -180 to 180 |
| `pitch` | level | up | -90 to 90 |
| `roll` | level | clockwise | above -180 to 180 |

The sensor "rotation" gives turning speeds around the phone's axes as physics has them, with the right-hand rule.

| Library | What it does | Configuration |
|---|---|---|
| `json` | `encode` (sorted keys, optional indent) and `decode`; `json.null`, `json.array`, `json.object` | |
| `files` | read, write, append, lines, list, info, mkdir, remove, move, copy, path helpers | `fileAccess`: the permitted directories, each writable or read-only. Relative paths start in `workingDirectory`, the script's folder in the app, or else in the first. Paths are resolved, symbolic links included, and refused outside them. Relative paths given to `io`, `os`, `loadfile` and `dofile` start there too, though those are not confined |
| `zip` | Zip archives: `create`, `list`, `read`, `extract` | `fileAccess`, with the same rules as `files` |
| `storage` | Persistent key-value store: `get`, `set`, `update` (atomic, by compare and retry), `remove`, `keys`, `clear`, each for the script's own values or with `scope = "shared"` | `storageURL` for the script's own values, `sharedStorageURL` for the shared ones: JSON files, shared by interpreters and processes that name them (file lock, atomic replace). In memory when `nil`. `ScriptStorage` in `LuaHomeWidget` gives each script its file, by an identifier that outlasts its name |
| `date` | ISO 8601 and strftime formatting and parsing, components, calendar arithmetic, local time or UTC | |
| `calendar` | Dates in the Hebrew, Islamic, Chinese, Persian and other calendars: `convert`, `components`, `make`, `next`, `months`, `add`, `difference`, `format`, `names` | |
| `regex` | ICU regular expressions with `string.find` conventions: `find`, `match`, `test`, `gmatch`, `gsub`, `split`, `escape` | |
| `crypto` | MD5, SHA-1, SHA-256, SHA-512, HMAC, CRC-32, Base64, hex, random bytes, UUIDs | |
| `http` | `get`, `post`, `request` (any method, headers, query, JSON or form bodies, timeout, `trust`), `fingerprint`, `url_encode`; responses with `status`, `ok`, `body`, `headers`, `url` and `:json()` | `http`: a `LuaHTTPClient`. By default `LuaURLSessionClient.shared` (an ephemeral `URLSession`) |
| `sqlite` | `open` (file or memory); `exec`, `query`, `rows`, `first`, `value`, `transaction`, `last_insert_id`, `close` with `?` and `:name` parameters | Files are confined like `files` (`fileAccess`); `ATTACH` is refused. Uses the system SQLite |
| `clipboard` | `get`, `set`, `clear`, `has_text` | `clipboard`: a `LuaClipboard`. By default the system's (`UIPasteboard`, `NSPasteboard`); none on Linux. `LuaMemoryClipboard` for tests |
| `notifications` | `notify`, `schedule` (after seconds or at a time, with ids, a picture and buttons), `cancel`, `cancel_all`, `pending`, `authorize`; each for the script's own or with `scope = "shared"` | `notifications`: a `LuaNotificationScheduler`. By default the system's in an app (`UNUserNotificationCenter`); none on Linux or in test processes |
| `shortcuts` | `input`, `input_json` (the input from a shortcut) and `run` (run a shortcut) | `shortcutInput`: the input text. `shortcuts`: a `LuaShortcutRunner` for `run`; none by default. `executeReturningText` gives returned values as a shortcut takes them (tables as JSON) |

| `graphics` | Shapes, text, images, transformations, clipping, blending and pixels, on a full-screen canvas with frames, touches and keys, or into images (PNG, JPEG) and PDF documents | `graphics`: makes a `LuaGraphicsRenderer`, by default Core Graphics; none on Linux. `canvas`: a `LuaCanvasHost`, none by default. In a SwiftUI app use `LuaInterfaceSession.canvasHost` |
| `homekit` | `find`, `accessories`, `homes`, `scenes`, `run_scene`, `authorize`; accessories with `get`, `set`, `has`, `turn_on`, `turn_off`, `toggle`, `characteristics`, `on_change` and their `services` | `homes`: a `LuaHomeController`; none by default. `on_change` also needs `sensing`. The app's uses HomeKit (`HomeKitController.swift`) |
| `smart_home` | `pair`, `connect`; homes with `find`, `accessories`, `scenes`, `run_scene`, and accessories as in `homekit` | `smartHomes`: a `LuaSmartHomes`, which keeps the keys to the hubs in a `LuaSecretStore`; none by default. `on_change` also needs `sensing` |
| `widgets` | What Home Screen widgets show: `show`, `timeline` and `action` | `widgets`: a `LuaHomeWidgetHost`, none by default. `HomeWidgetHost` in the `LuaHomeWidget` module keeps the contents in a `HomeWidgetStore`; `HomeWidgetRunner` runs due scripts in a widget extension, and `LuaHomeWidgetView` in `LuaInterface` draws them |
| `sensors` | Motion, tilt, magnetic field, compass, air pressure, height, battery, proximity, activity and AirPods head movement: `read`, `watch`, `record` (with CSV), `graph`; triggers (`picked_up`, `shaken`, `dropped`, `steps`, `covered`, `activity`, `nod`...) with `on` and `wait_for`; `steps` taken | `sensing`: a `LuaSensing`, none by default, made with a `LuaMotionSource`, a `LuaPedometer` and a `LuaSurroundingsSource`. The app's use Core Motion, Core Location and UIDevice (`MotionSource.swift`, `Pedometer.swift`, `Surroundings.swift`) |
| `sound` | Loudness (`level`, `watch`, `graph`), pitch (`pitch`, `watch_pitch`), what a sound is (`classify`, `watch_sounds`, `names`), claps, whistles, loud noises and recognized sounds with `on` and `wait_for`, recordings (`record`, `start_recording`, `recording`), playing files and `beep` | `sensing`, made with a `LuaMicrophone`. The app's uses AVAudioEngine (`Microphone.swift`). Sounds are recognized by a `LuaSoundRecognizer`: by default Apple's Sound Analysis (`SystemSounds.swift`), none on Linux |
| `camera` | Photos (`take_photo`), videos (`record`, `start_recording`), movement, barcodes, light and dark with `on` and `wait_for`, a light meter (`brightness`, `watch_brightness`, `graph_brightness`), a live view (`show`, `ui.camera`), settings (`set`), `save_to_photos`, and the shape of surfaces, for height and bump maps (`depth`, `relief`) | `sensing`, made with a `LuaCameraSource`. The app's uses AVFoundation (`Camera.swift`) |
| `nearby` | Messages between scripts on phones near each other: `host`, `join`, `me`; phones with `send`, `ask`, `read_position`, `on_position` and `disconnect` | `nearby`: a `LuaNearby`, none by default, made with a `LuaNearbyNetwork` (`LuaSystemNearbyNetwork.shared` uses the Network framework), a `LuaNearbyMemory` and, to measure distances, a `LuaNearbyRanger` (the app's, `NearbyRanger.swift`, uses Nearby Interaction). The app's keeps the phone's key and the allowed phones in the keychain (`NearbyPhones.swift`) |
| `bluetooth` | Bluetooth Low Energy devices: `devices`, `find`, `connect`, `watch`, `state`, `authorize`; devices with `read`, `write`, `ask`, `on_value`, `on_connection`, `characteristics` and more; `advertise` makes the iPhone a device for others | `sensing`, made with a `LuaBluetoothRadio`. The app's uses Core Bluetooth (`BluetoothController.swift`) |
| `trigger` | Functions that respond to triggers (`on`), apart from the choice of what counts as one (`use`); `fire` for the script's own | `sensing`. `LuaSensing.signal(_:)` passes signals on from outside, such as Siri's |
| `app` | What started the script (`event`) and whether the app `is_on_screen`; what it can use (`capability`, `is_available`); how long it has run (`elapsed`) | `execution`: a `LuaExecution`; `capabilities`: a `LuaCapabilitySource` |
| `secrets` | Passwords and keys: `ask` (once, hidden as you type), `get`, `set`, `remove`, `names` | `secrets`: `LuaSecrets`, for one script, with a `LuaSecretStore`; none by default. The app's store is `LuaKeychainSecrets`, in a keychain group that it shares with its widgets |
| `haptics` | Taps and vibrations: `play`, `vibrate`, `pattern`, `stop`, `is_available` | `haptics`: a `LuaHapticPlayer`, none by default. The app's uses Core Haptics (`Haptics.swift`) |
| `music` | Tunes and songs from text or lists of notes, on several instruments and drums: `play`, `stop`, `length`, `save` (WAV and MIDI); `chord`, `scale`, `number`, `name`, `pitch`, `instruments`, `drums` | `music`: a `LuaMusicPlayer`, for playing only; none by default. The app's uses AVAudioPlayer (`MusicPlayer.swift`) |
| `speech` | Reads text aloud: `say`, `stop`, `is_speaking`, `voices` | `speech`: a `LuaSpeaker`, none by default. The app's uses `AVSpeechSynthesizer` (`Speaker.swift`) |
| `location` | Where the phone is (`current`, `watch`), `distance`, `bearing`, `destination`, and addresses (`find`, `address`) | `sensing`, made with a `LuaLocationSource`. The app's uses Core Location (`LocationSource.swift`). Distances need none |
| `timers` | Timers and alarms that ring when the phone is silent and the app closed: `start`, `at` (once or weekly), `pending`, `cancel`, `cancel_all`, `authorize`; each for the script's own or with `scope = "shared"` | `timers`: a `LuaTimerScheduler`, none by default. The app's uses AlarmKit (`AppTimers.swift`) |
| `vision` | Reads text (`text`), says what a picture shows (`classify`) and finds `faces`, `animals`, `bodies` and `hands`, in files, images and the camera's view; triggers with `on` and `wait_for`, and `watch` | `sensing`, with a `LuaPictureReader`: by default Apple's Vision framework (`SystemVision.swift`), none on Linux |
| `socket` | TCP connections (`connect`, `listen`) with `send`, `read_line`, `read` and `receive`; UDP messages (`udp`); this phone's `address` | `networking`: a `LuaNetworking`, none by default, for this and the four below. It connects through a `LuaNetwork`, by default the system's (`SystemNetwork.swift`, with the Network framework) |
| `websocket` | WebSocket connections: `connect`, then `send`, `receive` and `close` | `networking` |
| `mqtt` | Messages through an MQTT broker: `connect`, then `publish`, `subscribe`, `unsubscribe` and `receive` | `networking` |
| `webserver` | Web pages that the script makes, for browsers on the same network: `start` | `networking` |
| `bonjour` | Finding services on the network (`services`, `watch`) and announcing one (`advertise`) | `networking` |

They are written in C (`Sources/CLua/libs`) so that Lua errors never unwind through Swift frames. The one exception is matching in `regex`, which calls NSRegularExpression through a C callback that does not touch the Lua state, so patterns behave the same on Apple platforms and Linux. `calendar`, `http`, `zip`, `clipboard`, `notifications`, `ui`, `graphics`, `homekit`, `sensors`, `sound`, `camera`, `vision`, `nearby`, `bluetooth`, `smart_home` and `shortcuts.run` reach Swift through one host callback that exchanges JSON (and raw bytes for HTTP bodies); while the host waits, stopping the script or its time limit ends the wait. Long SQLite queries are stopped the same way.

### Calendars

```lua
print(calendar.format("hebrew"))                               -- 20 Tevet 5787
local d = calendar.convert({from = "hebrew", year = 5787, month = "Nisan", day = 15, to = "gregorian"})
print(d.day, d.month_name, d.year)                             -- 22 April 2027
local purim = calendar.next({"hebrew", month = "Adar", day = 14})
print(calendar.format({"gregorian", time = purim, style = "full"}))
```

- All arithmetic is Foundation's `Calendar` (`CalendarConversions.swift`), so it needs no internet or permission and works in shortcuts and widgets. Times are the same numbers as in `date`.
- Foundation moves dates that do not exist, such as 30 February, on to another day. The library returns nil and the reason instead.
- Days change at midnight in every calendar, not at sunset.
- The calendars `dangi` and `vietnamese` need iOS 26. Left out are the Ethiopic calendar with Amete Alem years, which Foundation does not have everywhere, and the Indian regional calendars of iOS 26, in which a day can come twice.
- `Examples/calendars.lua` shows a day in several calendars, and the holidays to come.

### Zip archives

```lua
assert(zip.create({"backup.zip", files = {"notes.txt", "photos"}}))
for _, entry in ipairs(assert(zip.list("backup.zip"))) do print(entry.name, entry.size) end
print(zip.read({"backup.zip", file = "notes.txt"}))
assert(zip.extract({"backup.zip", to = "restored"}))
```

- `LuaZipArchive` (`ZipArchive.swift`) reads and writes the archives, for this library and for importing and sharing folders in the app; the compression is the system's zlib (`deflate.c`).
- An archive is refused as a whole when a name leads outside its folder or is there twice, or when it holds links, more than 10,000 files or more than 1 GB. What it says about its sizes is checked while unpacking.
- `extract` unpacks everything aside first, so a damaged archive changes nothing. It replaces files only with `overwrite = true`, and `.lua` files never.
- Archives with a password are not supported.

### Devices on the home network

```lua
local trust = storage.get("hub") or assert(http.fingerprint("https://192.168.1.20:8443"))
storage.set({"hub", value = trust})
local r = assert(http.get({"https://192.168.1.20:8443/status", trust = trust}))
```

- Many home devices make their own certificate, which iOS refuses. A request with `trust` accepts the certificate with that SHA-256 fingerprint and no other, even one that iOS trusts. It is checked before anything is sent.
- Each such request has a `URLSession` of its own (`LuaURLSessionClient`), so its connection, cache and credentials are never used by a request without `trust`. Redirections to plain `http` are not followed.
- iOS asks for the Local Network permission the first time, but only while the app is on screen. In the background (a widget button or a shortcut) it refuses without asking, so run the script in the app once.
- `NSAllowsLocalNetworking` in the app's `Info.plist` lets App Transport Security pass these connections on to the check above. It also allows plain `http` to local devices.
- The Simulator has no Local Network permission, so that part can only be tested on a phone. On Linux `trust` and `fingerprint` are not available.

### Connections, web pages and MQTT

```lua
local server = assert(webserver.start({port = 8080, on_request = function(request)
  if request.path == "/" then return "<h1>Hello</h1>" end
end}))
print(server.url)

local client = assert(mqtt.connect("192.168.1.5"))
client:subscribe({"home/+/temperature", on_message = function(event) print(event.topic, event.message) end})
client:publish({"home/lamp/set", message = "ON"})

assert(websocket.connect({"wss://example.com/live", on_message = function(event) print(event.message) end}))

for _, service in ipairs(assert(bonjour.services("_http._tcp"))) do print(service.name, service.host, service.port) end

local c = assert(socket.connect({"192.168.1.20", port = 7000}))
c:send("status\n")
print(c:read_line())
```

- What arrives goes to the script's functions, or, without any, waits for calls such as `receive`. Functions need the app on screen; the calls that wait also work in shortcuts and widgets. `webserver` always needs the screen.
- UDP messages, WebSockets and MQTT give `receive` the same table as `on_message`. TCP has no messages, only a stream of `data`.
- `LuaNetworking` keeps what a script has open, and `WebSocket.swift`, `MQTT.swift` and `WebServer.swift` speak the protocols (RFC 6455; MQTT 3.1.1 with qualities of service 0 and 1; HTTP/1.1). They only need a `LuaNetwork`, so `NetworkingTests` runs them on Linux too. UDP uses the system's sockets directly (`DatagramSocket.swift`), as the Network framework has only connections between two addresses.
- `trust` accepts one certificate, as in `http`.
- When a script takes nothing in, the other side is slowed down after 1 MB; for UDP, messages are lost instead.
- The web server is open to everyone on the same network while the script runs, without encryption. It leaves out the mobile network.
- iOS lets an app look only for the Bonjour types in its `Info.plist`, under `NSBonjourServices`. To look for another, add it there.
- Sending to broadcast and multicast addresses needs an entitlement that Apple gives on request to paid accounts, so it does not work on a phone. Nothing else here needs one.
- iOS suspends the app soon after it leaves the screen, which ends the connections.
- `Examples/score-board.lua` is a score board that others change from their browsers.

### Sensors and sound

```lua
sensors.on({"picked_up", on_event = function() print("Put me down!") end})
sound.on({"clap", on_event = function() print("Heard you!") end})
sound.on({"whistle", on_event = function(whistle) print(whistle.note) end})
sound.on({"sound", on_event = function() print("Woof!") end, name = "dog bark"})
sound.watch_pitch(function(reading) print(reading.note, reading.cents) end)
sensors.record({"acceleration", seconds = 10, save = "swing.csv"})
sensors.graph("magnetic_field")
print(sensors.read("compass").heading, sensors.read("battery").level)
sensors.on({"activity", on_event = function(event) print("You are " .. event.activity) end})
sensors.on({"nod", on_event = function() print("Yes!") end}) -- with AirPods
```

- The app gives the package raw samples; the package recognizes the triggers (`MotionDetector.swift`, `SoundDetector.swift`), so they are tested without a phone.
- A script that listens keeps running after its last line. `LuaInterfaceSession` delivers its events: give the session the `LuaSensing`, and the interpreter `session.sensing`.
- iOS stops the sensors and the microphone when the app leaves the screen, so scripts that a shortcut runs in the background can use neither the motion sensors nor `sound`'s microphone. In the Simulator the motion readings are made up.
- The compass gives the heading from the true north once the app may know the location, and otherwise from the magnetic north; `north` says which. It asks for the location the first time.
- `height` is worked out from the air pressure, from where the script first measured it. iOS measures the pressure once a second.
- Air pressure, activity and head movement need the Motion & Fitness permission. While a script uses the proximity sensor, iOS turns the screen off when something is close.
- Scripts that a shortcut runs in the background can read the battery, the air pressure and the activity, but not listen to them.
- `HeadGestureDetector` recognizes nodding and shaking the head. Its limits are estimates, tested with made-up movements.
- `pitch.c` finds pitches with the YIN method, from 40 to 5000 hertz. A whistle (`WhistleDetector` in `Pitch.swift`) is a tone without overtones; its limits are estimates, tested with made-up sounds.
- Sounds are recognized on the phone, a second at a time, twice a second. What counts as a new sound is in `Sensing.swift`, tested without a phone.
- `Examples/tuner.lua` tunes an instrument, and `Examples/what-was-that.lua` keeps a list of the sounds it hears.
- `Examples/dont-wake-the-dragon.lua` is a game made with both, and `Examples/explorer.lua` shows the compass and the rest at once.

### Beeps, taps, speech, steps and location

```lua
sound.beep()                                    -- a short chime
sound.beep({"C5", seconds = 0.5, tone = "square"})        -- or a pitch in hertz
haptics.play("success")
speech.say({"Shabbat shalom", speed = 0.9})
print(sensors.steps().steps, "steps today")
sensors.on({"steps", on_event = function() sound.beep() end, every = 100})
local here = location.current()
local home = location.find("1 Example St, Sydney")
print(location.distance({from = here, to = home}), location.bearing({from = here, to = home}))
```

- `LuaTone` makes the beeps as samples, so they are tested without a phone. A note is a letter, an accidental and an octave, tuned to A4 = 440 Hz. Beeps sound over each other and over other apps' music.
- Distances and directions use Vincenty's formulas on the WGS 84 ellipsoid (`LuaCoordinate`), which agree with GPS.
- A position is the best one that iOS gives within about four seconds of the first, or the first that is good to 20 meters. Positions older than 10 seconds are ignored.
- Addresses come from Apple's geocoder, which needs the internet and limits how often it answers.
- `sensors.steps`, `location.current` and addresses also work in scripts that a shortcut runs in the background, as far as iOS allows; it may refuse the location there. The trigger "steps" and `location.watch` need the app on screen.
- None of these needs a paid developer account. The Simulator makes up the steps, and has no haptics.
- `Examples/treasure-hunt.lua` is an outdoor game made with all of them.

### Music

```lua
music.play("E4 E4 F4 G4 | G4 F4 E4 D4 | C4 C4 D4 E4 | E4:1.5 D4:1/2 D4:2")
music.play({"(Am):4 (F):4 (C):4 (G):4", instrument = "guitar", tempo = 160})
music.play({tune = {60, {64, 2}, {"C4", "E4", "G4"}}})  -- numbers, beats, a chord
local song = {tempo = 100, tracks = {
  {tune = "C5 G4 A4 E4", instrument = "flute"},
  {tune = "kick hat snare hat", length = 1/2, repeats = 2},
}}
local playing = music.play({tune = song, loop = true, wait = false})
music.save({tune = song, path = "song.mid"})
music.play({"C4 E4 G4", instrument = music.instrument({"me.m4a", note = "A3"})})     -- your own recording
music.play({"C4 E4 G4", instrument = music.instrument({"big.sf2", name = "harp"})})  -- a SoundFont
```

- The instruments are recordings from the Fluid SoundFont by Frank Wen ([MIT license](App/LuaEditor/Instruments/Instruments-license.txt)), in `Instruments.sf2` (13 MB), which `Scripts/make-instruments.py` made. Only the app has it: widgets, and "synth", use computed sounds (`synth.c`).
- Scripts can add their own: recordings of one or more notes or drums, or any SoundFont 2 file (`Recordings.swift`), which goes in the app's folder with the Files app. Filters that change during a note, and the modulators of SoundFonts, are left out.
- Notes come from the recordings in C (`sampler.c`), so that a song is ready at once in a debug build too. The players sit at different places, are never quite exactly in time or equally loud, and the room has a little echo. MIDI files have none of that.
- The package reads the notes (`Music.swift`, `MusicTheory.swift`) and makes a whole piece as one WAV file before it plays, so the timing is exact. All of that is tested without a phone; the app only plays the result.
- Music that loops goes round without a gap, and its last notes ring on into the next round.
- Playing needs the app on screen. `music.save` and the functions for notes also work in shortcuts.
- `Examples/ode-to-joy.lua` is a song for four players, `Examples/my-instrument.lua` records a sound and plays a tune on it, and `Examples/music-maker.lua` is a board of squares to tap, which play round and round.

### What started the script

```lua
local event = app.event()
if event.source == "shortcut" then
  return "Hello, " .. (event.input or "you")
elseif event.source == "widget" and event.action == "refresh" then
  widgets.show({ui.label({text = os.date("%H:%M")})})
end
```

| `source` | `action` | Other fields |
|---|---|---|
| `"editor"` | | |
| `"shortcut"` | | `input` |
| `"widget"` | `"refresh"`, `"tap"`, `"button"` | `button` (the `action` of the button) |
| `"notification"` | `"tap"`, `"button"` | `id`, `button`, `text` |
| `"timer"` | `"button"` | `id`, `button` |

- `timestamp` is when the app was told to start the script. What does not apply is nil.
- `id` comes with `scope = "shared"` when all scripts share it, and with `module` when a [module](#modules) made it.
- It is the same for the whole run. The app fills it in with `LuaConfiguration.execution` (`LuaExecution`).

### What a script can use

```lua
local camera_state = app.capability("camera")
if camera_state.available then
  camera.take_photo()
else
  print(camera_state.reason)
end
if app.is_available("haptics") then haptics.play("success") end
```

| Field | |
|---|---|
| `available` | False when something is known to prevent it now |
| `supported` | Whether the device and its iOS have it; nil if that cannot be told here |
| `permission` | `"granted"`, `"denied"`, `"not_determined"`, `"restricted"`, `"not_required"` or `"unknown"` |
| `reason` | What prevents it, or what is uncertain although `available` is true |
| `limitation` | `"hardware"`, `"ios_version"`, `"permission"`, `"context"` (where the script runs), `"setup"` (such as pairing) or `"temporary"` |
| `code` | The failure code that the library's functions would give |

- Checking asks for no permission and switches nothing on. Until you have been asked, `available` is true, so that a script that checks first does get to ask.
- iOS does not tell whether the app may reach the local network or measure distances, and for HomeKit only once a script has used it since the app was opened. `permission` is `"unknown"` then.
- The names are in `LuaCapability` (module `LuaCapabilities`), with what each takes. Library descriptions name them (see [the format](Docs/function-metadata.md)), and the catalog makes the Requirements of each function from that.
- `LuaSystemCapabilities` knows the network, the passcode and notifications; the app's `AppCapabilities` knows the rest.
- `Examples/what-can-it-do.lua` lists them all, in the app and for a shortcut.

### Modules

A module is a `.lua` file that returns a value. To share one, give it a name of its own and a version in the comment at its start:

```lua
-- module: joe.tides
-- version: 1.2

local tides = {}

function tides.next_high(options)
  local known = storage.get({"tides", default = {}})  -- the module's own value
  return known[options.place] or {time = "06:42"}
end

return tides
```

```lua
local tides = require("joe.tides", {version = "1.2"})  -- 1.2 or later
print(tides.next_high({place = "Melbourne"}).time)
```

- Globals: it starts with Lua's and the app's, and what it sets stays in it. The libraries themselves (`string`, `table`, ...) are the same tables for all.
- `storage`, `timers` and `notifications`: its values and ids are its own in each script that uses it, and go with the script when that is renamed or deleted. `scope = "shared"` is the one set for all scripts and modules. Stored Values shows a module's values under the script.
- Folder: its relative paths, with every library, and its own `require` start where its file is. It finds modules in the script's folder too.
- Name: small letters, digits, `_` and `-`, with at least one dot. `require("joe.tides")` finds `joe/tides.lua`, and `tides.lua` or `tides/init.lua` if they give that name. Each is loaded once in a run, however it was found.
- A module without a name works as ever: it is a part of what loads it, with the same globals, values and folder. The name is only a comment, so a module also works in other Lua programs.
- What counts is who wrote a function, not who calls it: a callback that the script gives to a module uses the script's values (`modules.c`).
- This keeps modules out of each other's way, but protects from nothing: a module can do all that the script may, its secrets included.

### Notifications and timers

```lua
local event = app.event()
if event.action == "button" then
  print("You tapped", event.button, event.text)
else
  notifications.schedule({title = "Tea", body = "Pour it?", delay = 240, image = "tea.jpg", run = true,
                         buttons = {"Done", {title = "Show", open = true}, {title = "Note", reply = true}}})
  timers.start({seconds = 240, title = "Tea", button = "Pour it"})
  timers.at({"06:45", title = "Wake up", snooze = 540, repeats = {"monday", "friday"}})
end
```

- A button runs the script that made the notification or timer, even when the app is closed (`TappedScripts.swift`): on screen, or out of sight with the same 25 seconds as in a shortcut. An error there comes as a notification.
- When the script is running and uses the trigger "notification" or "timer", it gets the tap as an event instead, with the fields of `app.event`.
- Every script has its own ids, so two can both have a timer `"tea"`; `pending`, `cancel` and `cancel_all` are about the script's own. With `scope = "shared"` they are about those that all scripts share, as in `storage`. The fields `scope` (`"shared"`) and `module` of `app.event` tell them apart.
- iOS keeps all of an app's together, so there the ids say whose they are (`LuaScopedID`), by the identifier that the script's stored values have. Those from before scripts had their own count as shared, and a script replaces or cancels one when it uses its id. When a script is deleted, the app cancels its notifications and timers; for one deleted in the Files app, the next time the app is open.
- iOS starts no script when a notification appears or a timer rings, only when something is tapped.
- Pictures may be JPEG, PNG or GIF; others, such as HEIC, and those above 10 MB are converted.
- While a timer rings and the app is open, the app asks what to do (`RingingTimers.swift`): iOS goes on ringing when its alert is tapped rather than stopped.
- Timers use AlarmKit, which needs no entitlement, so a free Personal Team is enough. The countdown on the Lock Screen is a Live Activity in the widget extension (`TimerActivity.swift`).
- `Examples/tablets.lua` asks every evening whether you have taken your tablets.

### Secrets

```lua
local key = secrets.ask({"weather key", message = "It is on your account page."})
```

- The first run asks for the secret; later ones, also in shortcuts and widgets, read it from the keychain. So the key is never in the script, which can be shared.
- A secret belongs to the script that saved it. When another script wants to read, change or remove it, the app asks once whether it may (`LuaSecrets`). In shortcuts and widgets nobody can be asked, so there it is refused until you have run the script in the app. `secrets.names` leaves out what the script may not use.
- Scripts keep their secrets when you rename or move them in the app. A deleted, replaced or duplicated script has to ask again. The console counts as the open script, and all code in "Run Lua Code" actions as one script.
- Settings lists the secrets and who may use them, and deletes them.
- `secrets.ask({name, message = ..., confirm = true})`, or `secrets.set` with the same option, makes a secret that needs Face ID, Touch ID or the passcode every time a script reads, changes or removes it. Its value is in a keychain item that iOS itself protects this way (`.userPresence`). It works only on screen, on a phone with a passcode.
- Scripts cannot change, replace, move or delete `.lua` files that are there (`LuaConfiguration.protectsScripts`), so they cannot make another script hand over its secrets. They can make new ones.
- This stops a script from simply collecting your keys, no more: code that a script loads with `require` can use what the script can, and a script could make a new module that is found before the one you meant.
- They stay on this phone (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`).

### Camera

```lua
camera.take_photo()                                 -- all automatic
camera.take_photo({"group.jpg", delay = 10})
sound.on({"clap", on_event = function() camera.take_photo() end})
camera.on({"movement", on_event = function() camera.record({seconds = 20}) end, sensitivity = 0.7, area = {y = 0.5}})
camera.on({"barcode", on_event = function(code) print(code.type, code.text) end})
camera.set({camera = "front", zoom = 2, shutter = 1/500})
print(camera.brightness(), "lux")
camera.on({"dark", on_event = function() print("Lights out") end, level = 5})
```

- The app sends about ten coarse frames a second (a grid of brightness, the exposure, and the barcodes iOS found). The package finds movement, measures the light and decides which barcodes are new (`CameraDetectors.swift`), so that is tested without a phone.
- The camera is on only while a listener, a photo, a video or a live view needs it, and for 3 seconds more. A photo waits until focus and exposure have settled.
- The back camera is the phone's combination of lenses, so it changes lens as the Camera app does. Manual focus, shutter, ISO and white balance need a single lens, which the app then switches to.
- iOS gives the camera only to apps on the screen, so scripts that a shortcut runs in the background cannot use it. The Simulator has none: there the app makes up a scene with a moving ball and a QR code, without video.
- `camera.set({focus = {x = 0.5, y = 0.2}})` focuses on a place in the picture. `on_touch` of `ui.camera` gives such places as `picture_x` and `picture_y`: `Examples/touch-camera.lua` focuses where you touch.
- Brightness is worked out as in a light meter that looks at things: from the picture and the aperture, shutter and ISO it was taken with, as if all it shows were medium gray. It is an estimate in lux, good for comparing: always point the phone at the same sheet of paper. `Examples/light-meter.lua` does so, and can be set to agree with a real meter.
- `Examples/camera-triggers.lua` takes photos on a tap, a clap, a request to Siri, movement or a QR code.

### Surfaces

```lua
local surface = assert(camera.depth({camera = "front", delay = 5}))   -- or "back", for LiDAR
surface:save_height_map({"height.png", smooth = 1})
surface:save_normal_map("normal.png")
print(surface:height_range().difference * 1000, "mm from black to white")

local texture = assert(camera.relief({
  photos = {"top.jpg", "right.jpg", "bottom.jpg", "left.jpg"},
  lights = {{angle = 0, height = 45}, {angle = 90, height = 45}, {angle = 180, height = 45}, {angle = 270, height = 45}},
}))
texture:save_height_map("texture.png")
```

- `camera.depth` averages frames of the Face ID camera or the LiDAR scanner, which measure real distances but miss fine texture. `camera.relief` works out fine texture from photos lit from different sides (photometric stereo); its heights are only relative, and broad shapes can be off.
- Both give a surface. Its heights are measured from the flat plane that most of it agrees on, unless `flatten = false`, so the phone need not be held straight. Gaps are filled from what is around them.
- Height maps are PNGs with 16 bits for each pixel. Normal maps have green pointing up (OpenGL); `flip_green` turns it down (DirectX).
- The calculations are in C (`Sources/CLua/relief.c`) and tested with made-up surfaces. The app measures in `DepthCapture.swift`, with a capture session of its own, so a live view stops for a moment. In the Simulator it makes up a coin.
- `Examples/height-map.lua` measures things, and `Examples/bump-map.lua` leads you through the photos.

### Recordings

```lua
local path = assert(sound.start_recording())      -- its name, at once
print(sound.recording().elapsed)
print(assert(sound.stop_recording()))             -- the finished file
camera.record({"door.mov", seconds = 10, overwrite = true})
```

- `sound` and `camera` record alike. Without a name a recording gets one of its own. A file that is there already is never replaced without `overwrite = true` (`already_exists`), and a second recording at the same time is `busy`.
- A recording ends by itself when the script does, however that comes, when another app or a call takes the microphone, when the app leaves the screen and when there is no room left. `stop_recording` still returns its path then, and `nil` if there was none.
- What has been recorded is on the disk all the time (`RecordingFiles.swift`): sound as a WAV file next to the M4A file, which is worth nothing without its end, and videos in pieces of two seconds. If iOS or a crash ends the app, the next start saves what there is under the name it was to have, or with a number after it.
- iOS plays much more quietly while the microphone measures loudness. So playing a sound, music or speech first switches off a microphone that is only still on after a reading or a recording; one that a listener or a recording uses stays on. A recording alone uses the ordinary mode, in which speech is louder than in the one for measuring.
- Until it is complete a recording is in the app's own folder, so half of one never replaces a file.

### Vision

```lua
print(vision.text("receipt.jpg"))
print(assert(vision.classify())[1].name)                    -- what the camera sees now
vision.on({"hand", on_event = function() camera.take_photo() end, fingers = 2})
vision.on({"text", on_event = function(event) print(event.text) end, text = "open sesame"})
vision.watch({"bodies", on_event = function(people) print(#people) end})
```

- Everything is recognized on the phone by Apple's Vision framework. It finds faces but does not say whose they are.
- `SystemVision.swift` turns Vision's results into `LuaSeen`. What counts as coming into view, how many fingers are stretched out and which listeners share a look is in `Vision.swift`, which is tested without a phone.
- For triggers the camera's picture is looked at about four times a second, one request at a time, and only for what the listeners want.
- Files and images also work in scripts that a shortcut runs in the background; if iOS refuses the graphics chip there, the processor does the work. The camera needs the app on screen.
- The tests run Vision on the photos in `Tests/Pictures`. In the Simulator it reads text and finds faces and animals, but no hands or bodies, and `classify` is unreliable; a Mac and a phone do it all.
- `Examples/look-around.lua` shows live what the camera sees, and `Examples/rock-paper-scissors.lua` is a game played with your hand.

### Triggers

```lua
trigger.on(function(event)
  print("Set off by " .. event.source)
  camera.take_photo()
end)
trigger.use("siri")                             -- "Trigger LuaScript"
trigger.use({"clap", level = -40})
trigger.use({"movement", sensitivity = 0.7})
ui.show(ui.screen({ui.button({title = "Photo", on_tap = function() trigger.fire("button") end})}))
trigger.fire({"visitor", data = {name = "Alice"}})  -- event.data.name
```

- `trigger.fire` calls the functions at once and returns when they have finished. An event fired by one of them waits until all have had the current one, so everyone sees the events in the same order. An error in one of them reaches the caller of `trigger.fire`, and drops the events that wait.

- `trigger.use` takes every trigger of `sound.on`, `camera.on`, `vision.on` and `sensors.on`, with the same options and event fields, "siri", "homekit", "bluetooth", and "notification" and "timer" (taps on what the script's own show). Those functions work as before, for scripts that respond to one thing only.
- "tap", "double_tap" and "long_press" (with `fingers`) are touches on the canvas or the script's screens. The app only watches for them (`LuaTouchController.swift`), so buttons and scrolling work as ever. Touches on controls, bars and the Close button never count, and the Close button stays while touches are triggers.
- `on_touch`, of the canvas, `ui.image` and `ui.camera`, says where a touch was and works beside these triggers. It hears of every touch at once; the touch that completes a double tap or long press ends as "cancelled" for it.
- "siri" is the Trigger Lua Script action, so a shortcut or an automation can set it off too. The action opens the app, and the script gets the signal once the app is in front, when iOS lets it use the camera again. When no script waits for the signal, the action says so.
- Siri has the microphone while it listens, so claps may be missed then. What that does to a video being recorded can only be tried on a phone.

### Phones nearby

```lua
-- On one phone
nearby.host({"group camera", on_message = function(event)
  print(event.phone.name .. " says " .. event.message)
  return "done"
end})
-- On another
local camera = assert(nearby.join("group camera"))
print(camera:ask("take photo"))
```

- Phones find each other with Bonjour, on the same Wi-Fi network or directly over peer-to-peer Wi-Fi, and connect over TCP. This needs `NSBonjourServices` and `NSLocalNetworkUsageDescription` in the app's `Info.plist` but no entitlement, so a free Apple account will do.
- Every phone has a permanent Curve25519 signing key, and its ID is a hash of the public key. Both phones prove their IDs with signatures at the start of each connection, and everything after the first key exchange is encrypted (`NearbyChannel.swift`, on CryptoKit).
- When either phone does not know the other, both show a six-digit code to compare. The key exchange starts with a commitment, so that someone in between has one chance in a million to get the same code on both screens.
- Answers are remembered for each script separately. A script with an `allow` function decides by itself; returning `"ask"` shows the library's question.
- A script that hosts, or listens to the host it joined, keeps running after its last line. `LuaInterfaceSession` delivers its events and shows the questions: give the session the `LuaNearby`, and the interpreter `session.nearby`.
- iOS suspends the app soon after it leaves the screen, which ends the connections. Scripts that a shortcut runs in the background do without the library.
- `NearbyLibraryTests` and `NearbyRangingTests` connect simulated phones in memory. They need CryptoKit, so they do not run on Linux.
- `Examples/dice-table.lua` is a dice table for role-playing games.

Connected phones can measure how far apart they are, and in which direction:

```lua
local other = assert(nearby.join("treasure"))
print(assert(other:read_position()).distance)          -- in meters
other:on_position(function(event)
  print(event.distance, event.angle, event.reason)     -- degrees to the side, right is positive
end)
```

- This uses Nearby Interaction and the phones' Ultra Wideband chips. It needs `NSNearbyInteractionUsageDescription` in the app's `Info.plist` but no entitlement.
- Both phones have to take part, so each sends the other a token over their encrypted connection (`NearbyRanging.swift`). The other phone's app does so by itself, without its script; iOS asks its user the first time. When a session breaks down, a new one is made.
- `angle` and `elevation` are known while the back of the phone points roughly at the other, with the phone upright. With `camera = true`, ARKit helps, and they are known in more cases. iPhone 14 and later know no direction without it.
- An iPhone can measure only a few others at once, and the number depends on the model.
- The Simulator makes up a phone that walks around.
- `Examples/find-a-phone.lua` points an arrow at the other phone.

### Bluetooth devices

```lua
local strap = assert(bluetooth.connect({services = {"heart_rate"}}))
print(strap:read("battery_level"))
strap:on_value({"heart_rate", on_event = function(event) print(event.value) end})

local board = assert(bluetooth.connect("My Board"))   -- an ESP32, say
board:write({"uart", value = "led on\n"})
board:on_value({"FFE1", on_event = function() print("pressed") end, format = "uint8", value = 1})
```

- Phones reach each other more easily with `nearby`.
- bluetooth.lua knows the names and layouts of common standard values. Others go by UUID, with a format: "text", "uint16" or anything `string.unpack` takes.
- A device that does not answer is a failure. A name the device does not have is an error that lists what it has.
- While a script listens to a device, `BluetoothService` makes a lost connection again and listens anew. That, finding, time limits and formats are in the package, so they are tested without a radio.
- `trigger.use({"bluetooth", device = "My Board", name = "FFE1", format = "uint8", value = 1})` makes a value a trigger.
- iOS neither finds devices nor passes on their values while the app is in the background, so scripts that a shortcut runs there do without the library.
- iOS gives each device an ID of its own on each phone, not its Bluetooth address. Headphones and other classic Bluetooth devices are out of reach.
- This needs `NSBluetoothAlwaysUsageDescription` in the app's `Info.plist` but no entitlement. The Simulator has no Bluetooth: there the app makes up a heart rate strap.
- `Examples/bluetooth-explorer.lua` lists the devices around you and what they have.

The iPhone can be such a device itself, for computers, boards and other phones:

```lua
local phone = assert(bluetooth.advertise({"Joe", values = {
  {"temperature", value = 21.5},                                  -- a standard value
  {"FFE1", value = 0, format = "uint8", writable = true},         -- one of your own
  {"uart"},                                                       -- a serial line, both ways
}}))
phone:write({"temperature", value = 22})                          -- sent to those that subscribed
phone:on_value({"FFE1", on_event = function(event) print(event.value) end})
```

- Every value can be read and subscribed to; `writable` ones can be changed by anyone nearby. Nothing is paired or encrypted: where it matters, have the other side prove that it knows a secret (`crypto.hmac`).
- Standard values go in their usual services, and others in `449D9A7C-D607-4BEC-ABA2-E60E75B9C0CF`, unless a `service` is given. iOS keeps some services to itself, such as the battery's, and refuses them.
- `peripheral:on_subscription` tells who listens. iOS does not tell of devices that connect without subscribing.
- The script goes on until `peripheral:stop`, and needs the app on screen. There is one offer at a time, as the iPhone has one name and one set of services.
- `BluetoothOfferService` in the package keeps the offer and its listeners, and the app's `BluetoothPeripheral.swift` is Core Bluetooth. In the Simulator a made-up visitor subscribes to everything and says hello on the serial line.
- `Examples/bluetooth-remote.lua` makes the iPhone a remote control, and `Examples/bluetooth-remote.py` is the other end for a Raspberry Pi or a computer.

### Home accessories

```lua
local lamp = assert(homekit.find("Desk Lamp"))
lamp:turn_on()
lamp:set({brightness = 40})
print(assert(homekit.find("Hall Sensor")):get("temperature"))
homekit.run_scene("Good Night")
assert(homekit.find("Front Door")):on_change({"contact", on_event = function(event)
  print(event.value and "closed" or "open")
end})
```

- iOS lets apps reach accessories only while they are on screen. In a script that a shortcut runs in the background, `homekit` functions fail as `unavailable`. There, return a value and let Shortcuts' own Home actions act on it, or use the Run Lua Script on Screen action, which opens the app.
- An accessory that does not answer is a failure. A name or value the accessory does not have is an error that lists what it has.
- `on_change` uses HomeKit's notifications (`HMAccessoryDelegate`), which leave out what the app itself changes and come only while it is on screen. Coming back to the app, or an accessory that can be reached again, has the values read anew. The package decides which values are changes (`HomeWatchService`), so that is tested without a home.
- `button_press` is an event rather than a state: every press counts, and there is nothing to read.
- `trigger.use({"homekit", accessory = "Front Door", name = "contact", value = false})` makes a change a trigger.
- `Examples/home-dashboard.lua` is a panel for the wall that follows your lights and sensors.
- The Simulator has no accessories, so what HomeKit itself sends can only be tried on a phone.
- The app needs the HomeKit capability (`LuaEditor.entitlements`), which free Apple accounts may use. The first use asks for permission.

### Smart home hubs

```lua
-- Once, at home. The app asks you to press the hub's button.
local home = assert(smart_home.pair({type = "dirigera"}))

-- From then on, in any script:
local home = assert(smart_home.connect())
local lamp = assert(home:find({"Desk lamp", room = "Study"}))
lamp:set({on = true, brightness = 40})
home:run_scene("Good night")
```

- `smart_home` controls hubs directly over the home network, without Apple Home. So far it knows one type: `"dirigera"`, IKEA's hub. Scripts are the same for every type.
- Accessories have the same functions, names and values as in `homekit`. One difference: `color_temperature` is in kelvins.
- Unlike `homekit`, it also works in scripts that run in the background: from shortcuts, widget buttons and a widget's refresh. `on_change` needs the app on screen.
- The phone has to be on the same network as the hub.
- Bulbs that the IKEA app controls as one are also one accessory, with `members`; each bulb's `group` names it.
- Keys to the hubs are in the keychain, and Settings lists the hubs, to remove them. The app remembers the hub's certificate when pairing and talks to no other.
- IKEA does not document the hub's interface, so an update of the hub may break this. `Dirigera.swift` follows what others have found out (the `dirigera` packages of npm and PyPI).
- `LuaSimulatedHub` is a made-up hub with a few devices, for the tests and the Simulator. To add a type of hub, write a `SmartHomeSystem` and a `LuaHomeController`, as `Dirigera.swift` does.
- `Examples/lights.lua` is a panel for your lights, with a Home Screen widget that has a button for each.

### Drawing

```lua
local x = 0
graphics.show({
  title = "Moving",
  on_draw = function(frame)
    x = (x + 120 * frame.dt) % graphics.width()
    graphics.clear()
    graphics.circle({center = {x, 200}, radius = 30, color = "blue"})
  end,
})
```

- Coordinates are in points from the top left, y downwards. Angles are in degrees, clockwise from the right. `math.sin` and `math.cos` take radians: `math.sin(math.rad(90))`.
- Shapes take an optional color and line width: `graphics.circle({center = {x, y}, radius = 30, color = "red", line_width = 2})`. With a line width they are outlined, otherwise filled.
- The canvas keeps what is drawn until `graphics.clear`. Transformations and clipping end with each callback.
- `graphics.new_image({size = {w, h}}):draw(function() ... end)` draws into memory. It needs no canvas, so it works in scripts that shortcuts run.
- Drawing functions append binary commands to a buffer (`graphics.c`), which goes to the renderer in one piece at the end of each callback. The renderer (`CoreGraphicsRenderer`) draws on the script's thread and hands the finished picture to the main thread. A frame that is late is skipped, not queued.

### Interfaces

A script builds its interface from widgets, and the app draws them with native controls (`Sources/LuaInterface`):

```lua
ui.show(ui.tabs({
  tint = "indigo",
  ui.screen({
    title = "Notes", icon = "note.text", large_title = true,
    on_search = function() end,
    ui.toolbar({ui.button({title = "Add", icon = "plus", on_tap = function()
      ui.sheet({ui.screen({title = "New Note", ui.text_field({lines = 4})}), size = "medium"})
    end})}),
    ui.list({items = {"Shopping", "Ideas"}, on_select = function(event)
      ui.push(ui.screen({title = event.item}))
    end}),
  }),
  ui.screen({title = "Settings", icon = "gearshape"}),
}))
```

| Part | Functions |
|---|---|
| Moving around | `ui.tabs`, `ui.push` and `ui.pop`, `ui.sheet` and `ui.dismiss` |
| Bars | `ui.toolbar`, `ui.menu`; a screen's `large_title`, `on_search` and `on_refresh` |
| Layout | `ui.vstack`, `ui.hstack`, `ui.scroll`, `ui.grid`, `ui.form`, `ui.section`, `ui.card`, `ui.empty`, `ui.spacer`, `ui.divider` |
| Contents | `ui.label`, `ui.button`, `ui.row`, `ui.list`, `ui.text_field`, `ui.number_field`, `ui.slider`, `ui.switch`, `ui.checkbox`, `ui.stepper`, `ui.picker`, `ui.date_picker`, `ui.color_picker`, `ui.image`, `ui.progress` |
| Richer contents | `ui.chart`, `ui.canvas`, `ui.map`, `ui.video`, `ui.webview`, `ui.qrcode`, `ui.camera` |
| Questions | `ui.alert`, `ui.confirm`, `ui.prompt` |
| Sharing and choosing | `ui.share`, `ui.photo_picker`, `ui.file_picker` |

- The pickers and `ui.share` are functions that wait for the person, as `ui.alert` does. The pickers are the system's own, so they need no permission: the script gets copies of what was chosen, in the folder `Picked`.
- `ui.canvas` draws with the `graphics` library inside a screen. Its `on_draw` runs when it appears, when its size changes, on `canvas:redraw()`, and `frame_rate` times a second if it has one. `canvas:draw(fn)` adds to the picture.
- `ui.map` takes `markers` and `lines`; each line is a list of `points` with a `color` and a `line_width`.
- JavaScript in a `ui.webview` page calls `lua.send(value)` to send the script a message, which its `on_message` gets. Only the page that the script opens and others from the same site can do so.
- A map, web page or canvas that is alone on its screen fills it.

The first screen has a Close button that returns to the editor; `close_button = false` removes it, for a script that calls `ui.close` itself, but not while touches are triggers (see Triggers). Without either, quit the app from the app switcher.

[Examples/tasks.lua](Examples/tasks.lua) is a complete to-do app made this way, and [Examples/elements.lua](Examples/elements.lua) shows the charts, canvas, map and the rest. The interface tests run both.

### Restrictions

- `os.exit`, `os.execute`, `io.popen`, `package.loadlib` and `debug.sethook` raise "not supported" errors.
- `load`, `loadfile`, `dofile` and `require` accept source text only. Binary chunks can crash the interpreter.
- Native (C) modules cannot be loaded, and Lua's default search paths are cleared.
- Limits are checked every 1,000 VM instructions. A single long C call, such as a pathological pattern match, is not interrupted until it returns. Memory use still stops at the memory limit.
- Executions on one interpreter run one at a time. Output and module callbacks run on the executing thread and must not call back into the same interpreter.

### Layout

- `Sources/CLua/lua`, `Sources/CLua/include`: Lua 5.4.9, unmodified, from [github.com/lua/lua](https://github.com/lua/lua) at tag `v5.4.9` (commit `312b9ef`). The standalone `lua.c`, `luac.c`, `onelua.c` and the test files `ltests.*` are left out. Lua is MIT licensed; the notice is at the end of `lua.h`.
- `Sources/CLua/luart.c`: the host runtime in C (allocator, hook, output, sandbox, protected execution).
- `Sources/CLua/libs`: the bundled libraries.
- `Sources/LuaRuntime`: the Swift API.
- `Sources/LuaHomeWidget`: what an app and its widget extension share: the widgets' contents, a copy of the scripts, and running them.
- `Tests/LuaRuntimeTests`: XCTest suite.

To update Lua, replace the files in `Sources/CLua/lua` and the four public headers in `Sources/CLua/include` (`lua.h`, `luaconf.h`, `lualib.h`, `lauxlib.h`) from a newer 5.4 tag and run the tests.

## LuaMetadata module

Machine-readable descriptions of functions, from which the IDE builds documentation, the function catalog, completion lists, call templates with placeholders, and argument checks. It depends only on Foundation. The format is described in [Docs/function-metadata.md](Docs/function-metadata.md).

```swift
import LuaMetadata

let catalog = try Catalog.standard()                 // Lua keywords, templates, standard and bundled libraries
let find = catalog.entry(named: "string.find")!
find.callLabel()      // "string.find(s, pattern [, init [, plain]])"
find.snippet()        // "string.find(${1:s}, ${2:pattern}${3:, ${4:init}${5:, ${6:plain}}})"
let insertion = try Snippet(parsing: find.snippet()).expand()   // text and placeholder ranges
catalog.search("sqrt")                               // catalog search
catalog.members(of: "math")                          // completions after "math."
catalog.checkArguments([.string("x")], toFunction: "string.find")
// bad argument #2 to 'find' (string expected, got no value)
```

The descriptions are in `Sources/LuaMetadata/Libraries`, one JSON file per library. The tests check that they cover exactly the functions the interpreter has and run every example that states its output.

### Testing

```sh
swift test
```

On Linux, the `sqlite` library needs the SQLite headers: `apt-get install libsqlite3-dev`.

CI runs the package tests on Linux, macOS and the iOS Simulator, builds the package for iOS devices, and builds and tests the editor app in the iOS Simulator.
