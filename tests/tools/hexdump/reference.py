#!/usr/bin/env python3
"""Reference implementation of the hexdump output format (docs/hexdump.md).

Written independently of tools/hexdump in plain Python and used only by the
tests to produce expected output. It accepts the same options for valid
command lines: [-w WIDTH] [-s OFFSET] [-n LENGTH] [--] FILE, where FILE may
be "-" for standard input.
"""
import sys

CHUNK = 65536          # bytes read at a time: memory use does not grow with input


def skip(stream, start):
    """Moves to absolute offset START. A seekable stream is repositioned;
    otherwise START bytes are read and discarded in CHUNK-sized pieces.
    Returns True if the stream ended first."""
    try:
        stream.seek(start)
        return False
    except OSError:                 # a pipe or terminal cannot seek
        pass
    left = start
    while left:
        got = stream.read(min(left, CHUNK))
        if not got:
            return True
        left -= len(got)
    return False


def rows(data, offset, width):
    """The formatted rows for DATA, the first byte being at OFFSET."""
    out = []
    for pos in range(0, len(data), width):
        chunk = data[pos:pos + width]
        cells = ["%02x" % b for b in chunk] + ["  "] * (width - len(chunk))
        text = "".join(chr(b) if 0x20 <= b <= 0x7E else "." for b in chunk)
        out.append("%08x  %s  |%s|\n" % (offset + pos, " ".join(cells), text))
    return "".join(out).encode("ascii")


def main(argv):
    width, start, length, path = 16, None, None, None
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

    stream = sys.stdin.buffer if path == "-" else open(path, "rb")
    out = sys.stdout.buffer
    # With -s the offset is absolute, even -s 0; without it, standard input
    # is read from wherever its descriptor already is, and offsets count from
    # there.
    ended = skip(stream, start) if start is not None else False
    offset = start or 0
    pending = b""
    while not ended and length != 0:
        got = stream.read(CHUNK if length is None else min(CHUNK, length))
        if not got:
            break
        if length is not None:
            length -= len(got)
        pending += got
        full = len(pending) - len(pending) % width
        out.write(rows(pending[:full], offset, width))
        offset += full
        pending = pending[full:]
    out.write(rows(pending, offset, width))
    out.write(b"%08x\n" % (offset + len(pending)))


if __name__ == "__main__":
    main(sys.argv[1:])
