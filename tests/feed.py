#!/usr/bin/env python3
"""Input producer for the pipe and paced modes of tests/run.sh.

Usage: feed.py pipe FILE
       feed.py paced FILE PACE

Writes FILE to standard output: in 64 KiB blocks (pipe), or one line at a
time with PACE seconds between lines, a final line without a newline written
as it is (paced).

Exit status:
  0  all input was delivered, or the consumer closed its end of the pipe
     first (a write failed with EPIPE), which ends delivery at once
  3  the input could not be opened or read; the reason is on stderr

Python ignores SIGPIPE itself, so a closed pipe always shows up as
BrokenPipeError on our own write, whatever SIGPIPE disposition was
inherited. Output uses os.write on file descriptor 1 directly, so nothing is
left buffered to fail again at exit. Errors from reading the input are caught
separately and are never mistaken for a closed pipe.
"""
import os
import sys
import time


def deliver(data):
    """Writes DATA to stdout; returns False if the consumer has gone."""
    view = memoryview(data)
    while view:
        try:
            n = os.write(1, view)
        except BrokenPipeError:
            return False
        view = view[n:]
    return True


def main():
    mode, path = sys.argv[1], sys.argv[2]
    pace = float(sys.argv[3]) if mode == "paced" else 0.0
    try:
        fh = open(path, "rb")
    except OSError as exc:
        print("feed.py: cannot open %s: %s" % (path, exc.strerror),
              file=sys.stderr)
        return 3
    with fh:
        while True:
            try:
                chunk = fh.readline() if mode == "paced" else fh.read(65536)
            except OSError as exc:
                print("feed.py: cannot read %s: %s" % (path, exc.strerror),
                      file=sys.stderr)
                return 3
            if not chunk:
                return 0
            if not deliver(chunk):
                return 0
            if mode == "paced" and chunk.endswith(b"\n"):
                time.sleep(pace)


if __name__ == "__main__":
    sys.exit(main())
