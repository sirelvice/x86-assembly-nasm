#!/usr/bin/env python3
"""Reference implementation of the hexdump output format (docs/hexdump.md).

Written independently of tools/hexdump in plain Python and used only by the
tests to produce expected output. It accepts the same options for valid
command lines: [-w WIDTH] [-s OFFSET] [-n LENGTH] [--] FILE, where FILE may
be "-" for standard input.
"""
import sys


def main(argv):
    width, start, length, path = 16, 0, None, None
    i = 0
    while i < len(argv):
        arg = argv[i]
        if arg == "--":
            path = argv[i + 1]
            break
        if arg in ("-w", "-s", "-n"):
            value = int(argv[i + 1], 10)
            if arg == "-w":
                width = value
            elif arg == "-s":
                start = value
            else:
                length = value
            i += 2
            continue
        path = arg
        i += 1

    if path == "-":
        stream = sys.stdin.buffer
        stream.read(start)              # stdin may be a pipe: skip by reading
    else:
        stream = open(path, "rb")
        stream.seek(start)
    data = stream.read() if length is None else stream.read(length)

    out = []
    offset = start
    for pos in range(0, len(data), width):
        chunk = data[pos:pos + width]
        cells = ["%02x" % b for b in chunk] + ["  "] * (width - len(chunk))
        text = "".join(chr(b) if 0x20 <= b <= 0x7E else "." for b in chunk)
        out.append("%08x  %s  |%s|\n" % (offset, " ".join(cells), text))
        offset += len(chunk)
    out.append("%08x\n" % offset)
    sys.stdout.buffer.write("".join(out).encode("ascii"))


if __name__ == "__main__":
    main(sys.argv[1:])
