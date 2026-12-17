"""Apply a unified diff (as written by difflib / git) to one file, strictly.

usage: apply_patch.py <file> <patch>
Every hunk's context and removed lines must match exactly, otherwise nothing
is written. Line endings of the original file are kept.
"""
import re
import sys

HUNK = re.compile(r"^@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@")


def apply(src_lines, patch_lines):
    out, pos, i = [], 0, 0
    while i < len(patch_lines) and not patch_lines[i].startswith("@@"):
        i += 1
    while i < len(patch_lines):
        m = HUNK.match(patch_lines[i])
        if not m:
            raise SystemExit(f"bad hunk header: {patch_lines[i]!r}")
        start = int(m.group(1)) - 1
        if m.group(2) == "0":
            start += 1
        out.extend(src_lines[pos:start])
        pos = start
        i += 1
        while i < len(patch_lines) and not patch_lines[i].startswith("@@"):
            line = patch_lines[i]
            tag, text = line[:1], line[1:]
            if tag in (" ", "-"):
                if pos >= len(src_lines) or src_lines[pos] != text:
                    got = src_lines[pos] if pos < len(src_lines) else "<EOF>"
                    raise SystemExit(f"patch does not match at line {pos + 1}:\n  want {text!r}\n  got  {got!r}")
                if tag == " ":
                    out.append(text)
                pos += 1
            elif tag == "+":
                out.append(text)
            elif line.startswith("\\"):
                pass
            i += 1
    out.extend(src_lines[pos:])
    return out


def main(path, patch):
    with open(path, encoding="utf-8", newline="") as f:
        src = f.read().splitlines(keepends=True)
    with open(patch, encoding="utf-8", newline="") as f:
        pl = f.read().splitlines(keepends=True)
    result = apply(src, pl)
    with open(path, "w", encoding="utf-8", newline="") as f:
        f.writelines(result)
    print(f"patched {path}")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
