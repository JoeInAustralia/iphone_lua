#!/usr/bin/env python3
"""Compiles Lua sources into the runtime as C string literals.

Sources/CLua/libs/NAME.lua becomes Sources/CLua/libs/NAME_script.h, holding
`static const char NAME_script[]`. Run after changing a .lua file there;
CI checks that the headers are up to date (--check).
"""
import pathlib
import sys

LIBS = pathlib.Path(__file__).resolve().parent.parent / "Sources" / "CLua" / "libs"


def literal(line: str) -> str:
    out = []
    for ch in line:
        if ch == "\\":
            out.append("\\\\")
        elif ch == '"':
            out.append('\\"')
        elif ch == "\t":
            out.append("\\t")
        elif ch == "?":
            out.append("\\?")  # no trigraphs
        elif ord(ch) < 0x20:
            out.append("\\%03o" % ord(ch))
        else:
            out.append(ch)
    return '  "' + "".join(out) + '\\n"'


def header(source: pathlib.Path) -> str:
    name = source.stem + "_script"
    lines = source.read_text(encoding="utf-8").splitlines()
    body = "\n".join(literal(line) for line in lines)
    return (
        f"/* Generated from {source.name} by Scripts/embed-lua.py. Do not edit. */\n\n"
        f"static const char {name}[] =\n{body};\n"
    )


def main() -> int:
    check = "--check" in sys.argv[1:]
    stale = []
    for source in sorted(LIBS.glob("*.lua")):
        target = source.with_name(source.stem + "_script.h")
        text = header(source)
        if target.exists() and target.read_text(encoding="utf-8") == text:
            continue
        if check:
            stale.append(target.name)
        else:
            target.write_text(text, encoding="utf-8")
            print("wrote", target.name)
    if stale:
        print("out of date (run Scripts/embed-lua.py):", ", ".join(stale))
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
