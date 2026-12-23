#!/usr/bin/env python3
"""Runs a command with its stdout connected to a pipe and reports the result.

    pipe_status.py MODE COMMAND [ARG]...

MODE is one of:
  open     the pipe is read to the end; the output is copied to stdout
  closed   the read end is closed before the command starts, and SIGPIPE has
           its default action, as when a shell pipeline's reader has exited
  ignored  as closed, but SIGPIPE is ignored by the invoking process, so the
           command inherits the ignored disposition

Then prints "exit N" or "signal NAME (shell status 128+N)" on stdout. The
command's stderr is passed through. Used by tests/tools/*.sh.
"""

import os
import signal
import subprocess
import sys


def main(argv):
    mode, command = argv[0], argv[1:]
    read_end, write_end = os.pipe()
    if mode != "open":
        os.close(read_end)

    def ignore_sigpipe():
        signal.signal(signal.SIGPIPE, signal.SIG_IGN)

    # restore_signals (the default) gives the child the default SIGPIPE
    # action, which Python itself does not use.
    child = subprocess.Popen(command, stdout=write_end,
                             preexec_fn=ignore_sigpipe if mode == "ignored"
                             else None)
    os.close(write_end)
    if mode == "open":
        with os.fdopen(read_end, "rb") as pipe:
            sys.stdout.buffer.write(pipe.read())
    status = child.wait()
    sys.stdout.flush()
    if status < 0:
        name = signal.Signals(-status).name
        print("signal %s (shell status %d)" % (name, 128 - status))
    else:
        print("exit %d" % status)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
