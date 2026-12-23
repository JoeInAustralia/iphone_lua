# Function metadata format

Version 1. Each library is described by one JSON file. The IDE generates its documentation, function catalogue, completion lists, call templates and argument checks from these files. The `LuaMetadata` package module loads and validates them, and bundles the descriptions of the Lua language and standard library in `Sources/LuaMetadata/Libraries`.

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
| `types` | no | Named types the library defines: `{"name": "file", "luaType": "userdata", "summary": "..."}`. `luaType` is `table` or `userdata`. |
| `entries` | yes | The functions, methods, values, keywords and templates. |

## Entries

| Field | Applies to | Meaning |
|---|---|---|
| `name` | all | Unique across all libraries. Functions and values as Lua reaches them (`print`, `string.find`, `math.pi`). Methods as `type:method` (`file:read`). Keywords as the word. Templates by a descriptive name (`for-numeric`). |
| `kind` | all | `function`, `method`, `value`, `keyword` or `template`. |
| `category` | all | Heading in the catalogue, such as `Searching`. |
| `summary` | all | One short sentence, shown beside completions. |
| `description` | all | Longer Markdown documentation. |
| `signatures` | functions, methods | One or more ways to call it, most common first. |
| `type` | values | Type expression of the value. |
| `stringMethod` | functions | `true` if it can be called as a method of a string (`s:upper()`). Its first parameter must accept `string`. |
| `trigger` | templates | The word that offers the template in completions, such as `for`. |
| `snippet` | templates, keywords; optional for functions | What is inserted, in LSP snippet syntax. Functions normally get theirs from their first signature; a `snippet` replaces that. |
| `examples` | all | `{"code": "...", "output": "...", "description": "..."}`. When `output` is given, the tests run the code and require exactly that output. |
| `unavailable` | all | The reason the entry exists in Lua but cannot be used in the app. |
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

## Type expressions

```
union   := item ('|' item)*
item    := primary ('[]')* '?'?
primary := name | '(' union ')'
```

Built-in names: `nil`, `boolean`, `number`, `integer`, `string`, `table`, `function`, `thread`, `userdata`, `any`. Libraries add names with `types`; dotted names such as `graphics.Colour` are allowed. `T[]` is a sequence of `T`, `T?` is `T|nil`.

Argument checks follow the standard library's conversions: `string` accepts numbers, `number` accepts numeric strings, and `integer` accepts floats and numeric strings with an integer value.

## Templates and snippets

Snippets use the [LSP snippet syntax](https://microsoft.github.io/language-server-protocol/specifications/lsp/3.17/specification/#snippet_syntax): `$1`, `${1:placeholder}`, nested placeholders, `${1|a,b|}` choices, `$0` for the final position, and variables. Variable transforms are not supported. Escape `$`, `}` and `\` with `\`.

Function templates are built from a signature. Optional parameters go inside one placeholder with their comma, so a single delete removes them:

```
string.find(${1:s}, ${2:pattern}${3:, ${4:init}${5:, ${6:plain}}})
```

`Entry.snippet(optionalArguments:)` can also leave optional parameters out (`.omit`) or list them as ordinary placeholders (`.all`). `Snippet.expand()` gives the text to insert and each stop's UTF-16 ranges, in visiting order with `$0` last.

## Validation

`Catalog.validate()` reports duplicate names, bad or unknown types, misplaced optional and variadic parameters, defaults on required parameters, snippets that do not parse, missing signatures or value types, and `seeAlso` references to missing entries. The tests also check that the standard library descriptions match the functions the interpreter actually has, and run every example that states its output.

## Adding a library

1. Write `name.json` in this format. For a bundled library, put it in `Sources/LuaMetadata/Libraries`.
2. Load it with `Catalog.load(from:)`, or add it to a catalogue with `adding(_:)`.
3. Run `swift test`; `testBundledLibrariesAreValid` fails on any validation issue.
