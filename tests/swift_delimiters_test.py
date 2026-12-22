"""Portable delimiter sanity check for the project's Swift sources.

Not a Swift compiler: checks matching (), [], {} outside comments and string
literals, including interpolated expressions. CI also runs the real Swift parser.
"""
from pathlib import Path
import sys
import re


def check(source, filename="<source>"):
    n = len(source)
    pairs = {"(": ")", "[": "]", "{": "}"}
    string_start = re.compile(r'(#*)("""|")')

    def err(pos, msg):
        last_line = source.rfind("\n", 0, pos)
        raise ValueError(f"{filename}:{source.count(chr(10), 0, pos)+1}:{pos-last_line}: {msg}")

    def code(pos, expected=None, opening=None):
        while pos < n:
            if source.startswith("//", pos):
                end = source.find("\n", pos)
                pos = n if end == -1 else end + 1
            elif source.startswith("/*", pos):
                start, depth = pos, 1
                pos += 2
                while pos < n and depth:
                    if source.startswith("/*", pos):
                        depth += 1
                        pos += 2
                    elif source.startswith("*/", pos):
                        depth -= 1
                        pos += 2
                    else:
                        pos += 1
                if depth:
                    err(start, "unterminated block comment")
            elif (match := string_start.match(source, pos)):
                hashes, quotes = match.groups()
                start = pos
                pos += len(match.group())
                escape = "\\" + hashes
                while pos < n:
                    if source.startswith(quotes + hashes, pos):
                        pos += len(quotes + hashes)
                        break
                    if source.startswith(escape + "(", pos):
                        begin = pos + len(escape)
                        pos = code(begin + 1, ")", begin)
                    elif source.startswith(escape, pos):
                        pos += len(escape) + 1
                    elif source[pos] == "\n" and quotes == '"':
                        err(start, "unterminated string")
                    else:
                        pos += 1
                else:
                    err(start, "unterminated string")
            elif source[pos] in pairs:
                pos = code(pos + 1, pairs[source[pos]], pos)
            elif source[pos] in ")]}":
                if source[pos] != expected:
                    err(pos, f"unexpected {source[pos]!r}; expected {expected!r}")
                return pos + 1
            else:
                pos += 1
        if expected is not None:
            err(opening, f"unclosed delimiter; expected {expected!r}")
        return pos

    code(0)


def main():
    # Verify the checker handles interpolation, nested comments and literal brackets.
    check(r'let x = "text ) \(f("nested", [1,2]))" /* /* } */ ( */')
    try:
        check('struct V { func f() { Text("Sin permiso")) } }')
    except ValueError:
        pass
    else:
        raise AssertionError("Checker did not reject the v34 extra parenthesis")
    root = Path(__file__).resolve().parents[1]
    files = sorted((root / "GolfCaddy").rglob("*.swift")) + sorted((root / "tests").rglob("*.swift"))
    assert files, "No Swift files found"
    for path in files:
        check(path.read_text(encoding="utf-8"), str(path.relative_to(root)))
    print(f"Swift delimiter check: {len(files)} source files balanced")


if __name__ == "__main__":
    try:
        main()
    except ValueError as exc:
        sys.exit(str(exc))
