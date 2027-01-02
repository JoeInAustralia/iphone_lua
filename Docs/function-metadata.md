# Function metadata format

Version 1. Each library is described by one JSON file. The IDE generates its documentation, function catalog, completion lists, call templates and argument checks from these files. The `LuaMetadata` package module loads and validates them, and bundles the descriptions of the Lua language and standard library in `Sources/LuaMetadata/Libraries`.

## Library file

```json
{
  "format": 1,
  "name": "string",
  "origin": "standard",
  "summary": "String manipulation and pattern matching.",
  "description": "Optional Markdown.",
  "types": [],
  "entries": []
}
```

| Field | Required | Meaning |
|---|---|---|
| `format` | yes | Format version. Files newer than the loader are refused. |
| `name` | yes | The library's global name. The base library is `_G`, the language is `lua`. |
| `origin` | yes | `language`, `standard`, `bundled` (shipped with the app) or `user`. |
| `summary` | yes | One sentence. |
| `description` | no | Markdown. |
| `shared` | no | Lists of parameters that several functions take besides their own: `{"widget": [...]}` for every `ui` widget. All are optional. |
| `capabilities` | no | What its functions and methods use of the phone, by the names of `app.capability`: `["bluetooth"]`. Entries can differ. |
| `types` | no | Named types the library defines: `{"name": "file", "luaType": "userdata", "summary": "..."}`. `luaType` is `table` or `userdata`. With `fields`, see [Tables](#tables). |
| `entries` | yes | The functions, methods, values, keywords and templates. |

## Entries

| Field | Applies to | Meaning |
|---|---|---|
| `name` | all | Unique across all libraries. Functions and values as Lua reaches them (`print`, `string.find`, `math.pi`). Methods as `type:method` (`file:read`). Keywords as the word. Templates by a descriptive name (`for-numeric`). |
| `kind` | all | `function`, `method`, `value`, `keyword` or `template`. |
| `category` | all | Heading in the catalog, such as `Searching`. |
| `summary` | all | One short sentence, shown beside completions. |
| `description` | all | Longer Markdown documentation. |
| `signatures` | functions, methods | One or more ways to call it, most common first. |
| `type` | values | Type expression of the value. |
| `stringMethod` | functions | `true` if it can be called as a method of a string (`s:upper()`). Its first parameter must accept `string`. |
| `trigger` | templates | The word that offers the template in completions, such as `for`. |
| `snippet` | templates, keywords; optional for functions | What is inserted, in LSP snippet syntax. Functions normally get theirs from their first signature; a `snippet` replaces that. |
| `examples` | all | `{"code": "...", "output": "...", "description": "..."}`. When `output` is given, the tests run the code and require exactly that output. |
| `unavailable` | all | The reason the entry exists in Lua but cannot be used in the app. |
| `capabilities` | functions, methods | What it always uses of the phone, in place of the library's; `[]` for nothing. The names and what each takes are in `Sources/LuaCapabilities`, from which `Catalog.requirements(of:)` makes the requirements that the catalog shows. |
| `capabilityChoices` | functions, methods | Of these it uses one, depending on its arguments or its object, such as the sensor of `sensors.read`. |
| `seeAlso` | all | Names of related entries. |

## Signatures

```json
{
  "summary": "Optional: what this form does, when it differs.",
  "parameters": [
    {"name": "s", "type": "string", "description": "The string."},
    {"name": "init", "type": "integer", "optional": true, "default": "1"},
    {"name": "...", "type": "any", "variadic": true}
  ],
  "returns": [
    {"type": "integer?", "description": "Start, or nil if not found."},
    {"type": "string", "variadic": true}
  ]
}
```

Parameters: `name` (the placeholder text), `type`, `description`, `optional`, `default` (Lua code, shown in documentation), `variadic`, `suggestions`. Only trailing parameters may be optional, only the last may be variadic, and only optional parameters have defaults. Methods do not list their receiver.

Every parameter of the libraries in the package needs a `description`; the tests check this. Say what the value is in the first few words, since the editor shows the description on one line, cut to fit, while the argument is filled in. Then say what is not obvious: whether an end position is included, what negative numbers mean, what happens out of range, and what leaving it out does when there is no `default`.

`suggestions` are values offered when the placeholder is selected: `{"insert": "\"set\"", "description": "From the start."}`. `insert` is a snippet, so a suggestion can be a nested template such as a callback: `{"insert": "function(a, b) return ${1:a < b} end", "label": "function(a, b) ... end"}`.

Return values: `type`, `name`, `description`, `variadic`.

### Tables

A `type` describes a table that a function returns or gives to a callback, so that the editor can offer its fields after a `.`:

```json
{
  "name": "sound.event",
  "luaType": "table",
  "summary": "A sound that was heard.",
  "fields": [
    {"name": "time", "type": "number", "description": "Seconds since the script started."},
    {"name": "level", "type": "number", "description": "How loud it was, in decibels."}
  ]
}
```

- `optional` marks a field that can be missing.
- `when` lists first arguments: the field is only there when the call had one of them, as `pitch` is for `sensors.read("tilt")`. Two fields may share a name when their lists have nothing in common.
- `fieldsFromArguments` on a type says that its values also have the arguments of the function that made them, as `ui` widgets do.

A result names the type: `"returns": [{"type": "sound.event?"}]`. A parameter that is a function says with `calledWith` what it gets, which is always one value:

```json
{"name": "on_event", "type": "function", "calledWith": [{"type": "sound.event"}]}
```

With several types there, the value has the fields of all of them. A `when` beside a `type` works as it does for a field. Tables that have no methods get dotted names with the library's name first.

### Named arguments

Lua's own functions take their arguments one after the other. Every function of a `bundled` library says with `arguments`, beside `parameters`, how it takes them:

| `arguments` | Call | Meaning |
|---|---|---|
| `named` | `files.write({"a.txt", data = "x"})` | By name in one table. The first parameter may be the `subject`: it can go first without its name, and without the table when it is alone. |
| `value` | `json.encode(data, {indent = 2})` | A value of any kind, then the others by name in a second table. |
| `list` | `graphics.rgb({255, 136, 0})` | Values in order in one table, which may be named too. |
| `fields` | `ui.label({text = "Hello"})` | The fields of a new thing, or the properties to change. |

```json
{
  "arguments": "named",
  "parameters": [
    {"name": "path", "type": "string", "subject": true, "description": "The file."},
    {"name": "data", "type": "string", "description": "What to write."}
  ]
}
```

- `subject` marks the thing that the function works on. Only the first of `named` parameters can be it, and not a list or another plain table: a table alone is always the arguments.
- `partOf` names another parameter that holds this one and others together, as `x` is part of `box`. A call gives the whole or its parts.
- `shared` names a list of the library's `shared` with more parameters.
- Optional parameters can stand anywhere, except in a `list`.

`NamedArgumentTests` checks the names: `seconds` for how long something lasts, `timeout` for the longest wait, `delay` before the start, `interval` between repeats, `rate` for how many a second, `color`, `center`, and `on_...` for functions that are told of an event, which get one table when there is more than one thing to tell.

`Scripts/embed-arguments.py` turns these descriptions into `Sources/CLua/libs/arguments_table.h`, with which `arguments.c` checks each call before the function runs. Run it after changing a signature, as well as `Scripts/embed-lua.py` after changing a library's Lua code; CI checks that both were run. A function written in C gets its arguments in the order of the description, and one written in Lua by the names of its own parameters, with the rest in a table if it has a parameter `options`.

## Type expressions

```
union   := item ('|' item)*
item    := primary ('[]')* '?'?
primary := name | '(' union ')'
```

Built-in names: `nil`, `boolean`, `number`, `integer`, `string`, `table`, `function`, `thread`, `userdata`, `any`. Libraries add names with `types`; dotted names such as `graphics.Color` are allowed. `T[]` is a sequence of `T`, `T?` is `T|nil`.

Five more names stand for tables of a known shape:

| Type | Values |
|---|---|
| `point` | `{10, 20}`, `{x = 10, y = 20}` |
| `size` | `{200, 100}`, `{width = 200, height = 100}` |
| `rectangle` | `{x = 0, y = 0, width = 200, height = 100}` |
| `color` | `"red"`, `"#FF8800"`, `{255, 136, 0}`, `{red = 255, green = 136, blue = 0, alpha = 0.5}` |
| `position` | `{latitude = -37.8, longitude = 145}` |

Argument checks follow the standard library's conversions: `string` accepts numbers, `number` accepts numeric strings, and `integer` accepts floats and numeric strings with an integer value.

## Templates and snippets

Snippets use the [LSP snippet syntax](https://microsoft.github.io/language-server-protocol/specifications/lsp/3.17/specification/#snippet_syntax): `$1`, `${1:placeholder}`, nested placeholders, `${1|a,b|}` choices, `$0` for the final position, and variables. Variable transforms are not supported. Escape `$`, `}` and `\` with `\`.

Function templates are built from a signature. Optional parameters go inside one placeholder with their comma, so a single delete removes them:

```
string.find(${1:s}, ${2:pattern}${3:, ${4:init}${5:, ${6:plain}}})
```

Templates with named arguments hold the ones that are needed, and completion offers the rest inside the table:

```
files.write({${1:path}, data = ${2:data}})
graphics.circle({center = {${1:x}, ${2:y}}, radius = ${3:radius}})
```

`Entry.snippet(optionalArguments:)` can also leave optional parameters out (`.omit`) or list them as ordinary placeholders (`.all`). `Snippet.expand()` gives the text to insert and each stop's UTF-16 ranges, in visiting order with `$0` last.

## Validation

`Catalog.validate()` reports duplicate names, bad or unknown types, bad fields, misplaced optional and variadic parameters, defaults on required parameters, bundled functions without `arguments`, misplaced `subject` and `partOf`, unknown `shared` lists, unknown capabilities, snippets that do not parse, missing signatures or value types, and `seeAlso` references to missing entries. The tests also check that the standard library descriptions match the functions the interpreter actually has, and run every example that states its output.

## Adding a library

1. Write `name.json` in this format. For a bundled library, put it in `Sources/LuaMetadata/Libraries` and run `python3 Scripts/embed-arguments.py`.
2. Load it with `Catalog.load(from:)`, or add it to a catalog with `adding(_:)`.
3. Run `swift test`; `testBundledLibrariesAreValid` fails on any validation issue.
