#!/usr/bin/env python3
"""Cross-checks elfinspect against GNU readelf on well-formed files.

    readelf_check.py BIN FILE...

For each FILE, compares the ELF header fields, every program header (type,
offset, address, sizes, flags, alignment) and every section header (name,
type, address, offset, size, flags, alignment) shown by `BIN -a FILE` with
`readelf -W -h -l -S FILE`. Prints "N files agree with readelf" and exits 0,
or describes each disagreement on stderr and exits 1.
"""

import os
import re
import subprocess
import sys

HEADER_KEYS = {
    "Class": "Class", "Entry point address": "Entry point",
    "Start of program headers": "Program header offset",
    "Start of section headers": "Section header offset",
    "Flags": "Flags", "Size of this header": "Header size",
    "Size of program headers": "Program header size",
    "Number of program headers": "Program header count",
    "Size of section headers": "Section header size",
    "Number of section headers": "Section header count",
    "Section header string table index": "Section name table index",
}
RE_SECTION = re.compile(
    r"^\s*\[\s*(\d+)\]\s(.*?)\s+(\S+)\s+([0-9a-f]{8}|[0-9a-f]{16})\s"
    r"([0-9a-f]{6,})\s([0-9a-f]{6,})\s([0-9a-f]{2})\s(.*?)\s+(\d+)\s+(\d+)"
    r"\s+(\d+)$")
RE_OWN_PROGRAM = re.compile(r"^  (\d+)\s+(\S+)((?:\s+0x[0-9a-f]+){5})\s*(.*)$")
RE_OWN_SECTION = re.compile(
    r"^  (\d+)\s+(.*?)\s+(\S+)((?:\s+0x[0-9a-f]+){4})\s*(.*)$")


def number(text):
    text = text.split()[0]
    return int(text, 16) if text.startswith("0x") else int(text)


def readelf(path):
    env = dict(os.environ, LC_ALL="C")
    text = subprocess.run(["readelf", "-W", "-h", "-l", "-S", path],
                          capture_output=True, text=True, env=env,
                          check=True).stdout
    header, programs, sections, part = {}, [], [], None
    for line in text.splitlines():
        if line.startswith("ELF Header:"):
            part = "h"
        elif line.startswith("Section Headers:"):
            part = "S"
        elif line.startswith("Program Headers:"):
            part = "l"
        elif not line.strip() or line.startswith("Key to Flags"):
            part = None if part != "h" else part
        elif part == "h" and ":" in line:
            key, value = (s.strip() for s in line.split(":", 1))
            extended = re.search(r"\((\d+)\)$", value)
            if key == "Class":
                header["Class"] = value
            elif key.startswith(("Number", "Section header")) and extended:
                header[HEADER_KEYS[key]] = int(extended[1])   # from section 0
            elif key in HEADER_KEYS:
                header[HEADER_KEYS[key]] = number(value)
            elif key == "Type":
                header["Type"] = value.split()[0]
        elif part == "S":
            m = RE_SECTION.match(line)
            if m:
                sections.append((int(m[1]), m[2], m[3], int(m[4], 16),
                                 int(m[5], 16), int(m[6], 16),
                                 set(m[8].strip()), int(m[11])))
        elif part == "l":
            words = line.split()
            if words and words[0] != "Type" and not line.lstrip().startswith("["):
                flags = set("".join(words[6:-1]))
                programs.append((words[0], int(words[1], 16),
                                 int(words[2], 16), int(words[4], 16),
                                 int(words[5], 16), flags, int(words[-1], 16)))
    return header, programs, sections


def own(binary, path):
    text = subprocess.run([binary, "-a", path], capture_output=True,
                          text=True, check=True).stdout
    header, programs, sections, part = {}, [], [], None
    for line in text.splitlines():
        if line == "ELF header":
            part = "h"
        elif line.startswith("Program headers"):
            part = "l"
        elif line.startswith("Section headers"):
            part = "S"
        elif part == "h" and line.startswith("  "):
            key, value = line[2:28].strip(), line[28:]
            if key == "Class":
                header[key] = value
            elif key == "Type":
                header[key] = value.split()[0]
            elif key in HEADER_KEYS.values():
                header[key] = number(value)
        elif part in ("l", "S"):
            m = (RE_OWN_PROGRAM if part == "l" else RE_OWN_SECTION).match(line)
            if not m:
                continue
            nums = [int(x, 16) for x in m[m.lastindex - 1].split()]
            rest = m[m.lastindex].split()
            flags = set(rest[0].split("+")[0]) - {"-"} if rest else set()
            if part == "l":
                programs.append((m[2], nums[0], nums[1], nums[2], nums[3],
                                 flags, nums[4]))
            else:
                sections.append((int(m[1]), m[2], m[3], nums[0], nums[1],
                                 nums[2], flags, nums[3]))
    return header, programs, sections


def main():
    binary, failures = sys.argv[1], 0
    for path in sys.argv[2:]:
        theirs, ours = readelf(path), own(binary, path)
        for label, a, b in zip(("ELF header", "program headers",
                                "section headers"), ours, theirs):
            if a != b:
                failures += 1
                sys.stderr.write("%s: %s differ\n  elfinspect: %r\n"
                                 "  readelf:    %r\n" % (path, label, a, b))
    if failures:
        return 1
    print("%d files agree with readelf" % (len(sys.argv) - 2))
    return 0


if __name__ == "__main__":
    sys.exit(main())
