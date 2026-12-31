#!/usr/bin/env python3
"""Compiles the arguments of the app's functions into the runtime.

Sources/LuaMetadata/Libraries/*.json, which also give the documentation and
the code completion, say which arguments each function takes. This turns them
into Sources/CLua/libs/arguments_table.h, with which arguments.c checks calls.

The table also says where each argument goes in the function that does the
work. In the .lua files that is the function's own line, whose parameters must
have the names of the arguments; one called 'options' gets a table of all the
others. The functions in C get them in the order of the description, except
for those in C_PARAMETERS.

Run after changing a description or the parameters of a function; CI checks
that the header is up to date (--check).
"""
import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
LIBS = ROOT / "Sources" / "CLua" / "libs"
LIBRARIES = ROOT / "Sources" / "LuaMetadata" / "Libraries"
TARGET = LIBS / "arguments_table.h"

C_PARAMETERS = {
    "crypto.hmac": ["algorithm", "key", "data", "binary"],
    "date.add": ["time", "options", "utc"],
    "date.difference": ["to", "from", "unit"],
    "date.make": ["date", "utc"],
    "graphics.set_font": ["size", "name", "style"],
    "http.fingerprint": ["url", "options"],
    "http.get": ["url", "options"],
    "http.post": ["url", "body", "options"],
    "http.request": ["url", "options"],
    "json.encode": ["value", "options"],
    "notifications.schedule": ["options"],
}

# How many values of a function in C each of these fills.
WIDTHS = {"point": 2, "size": 2, "rectangle": 4}

TYPES = ["boolean", "number", "integer", "string", "table", "function", "any", "point", "size",
         "rectangle", "color", "position"]


class Mistake(Exception):
    pass


def lua_parameters():
    """The parameters of the functions in the .lua files, by the functions' full names."""
    found = {}
    pattern = re.compile(r"^function (\w+)([.:])(\w+)\(([^)]*)\)", re.M)
    for source in LIBS.glob("*.lua"):
        text = source.read_text(encoding="utf-8")
        # name_arguments(methods, "device") says whose methods a table holds.
        kinds = dict(re.findall(r'name_arguments\((\w+), "(\w+)"\)', text))
        for table, mark, name, listed in pattern.findall(text):
            names = [n.strip() for n in listed.split(",") if n.strip()]
            if table in kinds:
                key = kinds[table] + ":" + name
                if mark == ".":
                    names = names[1:]  # the object itself
            elif mark == "." and table == source.stem:
                key = table + "." + name
            else:
                continue
            found[key] = names
    return found


def type_of(expression, where):
    bits, kind = [], ""
    for item in expression.split("|"):
        if item.endswith("[]"):
            bits.append("LIST")
        elif item in TYPES:
            bits.append(item.upper())
        elif re.fullmatch(r"\w+", item):
            if kind:
                raise Mistake(f"{where} has two kinds of object")
            kind = item
            bits.append("OBJECT")
        else:
            raise Mistake(f"{where} has a type that cannot be checked: {expression}")
    return " | ".join("ARG_" + bit for bit in bits), kind


def quoted(text):
    return json.dumps(text)


def function(entry, signature, in_lua, number):
    name = entry["name"]
    parameters = signature["parameters"]
    names = [p["name"] for p in parameters]
    if len(set(names)) != len(names):
        raise Mistake(f"{name} has two arguments of the same name")
    kind = signature.get("arguments")
    if kind not in ("named", "value", "list"):
        raise Mistake(f"{name} does not say how it takes its arguments")
    order = in_lua if in_lua is not None else C_PARAMETERS.get(name)
    if order is None:
        order = [n for n, p in zip(names, parameters) if "partOf" not in p]
    for given in order:
        if given != "options" and given not in names:
            raise Mistake(f"the function for {name} has a parameter '{given}' that its description lacks")
    slots, options, count = {}, -1, 0
    for given in order:
        if given == "options":
            options = count
            count += 1
        else:
            slots[given] = count
            types = parameters[names.index(given)]["type"].split("|")
            count += 1 if in_lua is not None else WIDTHS.get(types[0], 1)
    lines = []
    for index, p in enumerate(parameters):
        where = f"'{p['name']}' of {name}"
        flags = []
        if p.get("optional"):
            flags.append("ARG_OPTIONAL")
        if p.get("subject"):
            flags.append("ARG_SUBJECT")
            if index != 0:
                raise Mistake(f"{where} is not the first, so it needs its name")
        if p.get("variadic"):
            flags.append("ARG_VARIADIC")
        whole = -1
        if "partOf" in p:
            if p["partOf"] not in names:
                raise Mistake(f"{where} is part of an argument that does not exist")
            whole = names.index(p["partOf"])
        slot = slots.get(p["name"], -1)
        if slot < 0 and whole < 0 and options < 0:
            raise Mistake(f"the function for {name} has no parameter for '{p['name']}'")
        types, kind_name = type_of(p["type"], where)
        lines.append(f"  {{{quoted(p['name'])}, {quoted(kind_name)}, {types}, {' | '.join(flags) or 0}, {whole}, {slot}}},")
    text = f"static const luart_argument args{number}[] = {{\n" + "\n".join(lines) + "\n};\n"
    record = (f"  {{{quoted(name)}, args{number}, {len(parameters)}, ARGS_{kind.upper()}, "
              f"{1 if entry['kind'] == 'method' else 0}, {1 if in_lua is None else 0}, {count}, {options}}},")
    return text, record


def header():
    in_lua = lua_parameters()
    unknown = set(C_PARAMETERS)
    tables, records = [], []
    for source in sorted(LIBRARIES.glob("*.json")):
        library = json.loads(source.read_text(encoding="utf-8"))
        if library["origin"] != "bundled":
            continue
        for entry in library["entries"]:
            for signature in entry.get("signatures", [])[:1]:
                if signature.get("arguments") == "fields" or not signature["parameters"]:
                    continue
                text, record = function(entry, signature, in_lua.get(entry["name"]), len(records))
                tables.append(text)
                unknown.discard(entry["name"])
                records.append(record)
    if unknown:
        raise Mistake("C_PARAMETERS has functions that no library has: " + ", ".join(sorted(unknown)))
    return ("/* Generated from Sources/LuaMetadata/Libraries by Scripts/embed-arguments.py. Do not edit. */\n\n"
            + "\n".join(tables)
            + "\nstatic const luart_function functions[] = {\n" + "\n".join(records) + "\n};\n")


def main() -> int:
    try:
        text = header()
    except Mistake as mistake:
        print("error:", mistake)
        return 1
    if TARGET.exists() and TARGET.read_text(encoding="utf-8") == text:
        return 0
    if "--check" in sys.argv[1:]:
        print("out of date (run Scripts/embed-arguments.py):", TARGET.name)
        return 1
    TARGET.write_text(text, encoding="utf-8")
    print("wrote", TARGET.name)
    return 0


if __name__ == "__main__":
    sys.exit(main())
