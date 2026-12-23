#!/usr/bin/env python3
"""Runtime sampler for tests/elfcheck.sh.

Usage: runtime_sample.py BINARY

Starts BINARY with stdin connected to an open pipe, so a program that reads
stdin blocks, waits 0.3 s and reports how the process stands, using the
process's actual termination information rather than a shell status:

  running            still running; /proc/PID/maps follows
  running-unreadable still running, but /proc/PID/maps could not be read
  exited N           exited normally with status N before sampling
  signal N NAME      terminated by signal N before sampling
  exec-failed REASON could not be executed (execve failed)

After sampling, the pipe is closed; a program still running 5 s later is
killed. Its later outcome is not reported.
"""
import os
import signal
import subprocess
import sys
import time


def main():
    binary = os.path.abspath(sys.argv[1])    # never searched in PATH
    rfd, wfd = os.pipe()
    try:
        proc = subprocess.Popen([binary], stdin=rfd, stdout=subprocess.DEVNULL,
                                stderr=subprocess.DEVNULL, close_fds=True)
    except OSError as exc:
        print("exec-failed", exc.strerror or exc)
        return
    finally:
        os.close(rfd)
    time.sleep(0.3)
    if proc.poll() is None:
        try:
            with open("/proc/%d/maps" % proc.pid) as fh:
                maps = fh.read()
        except OSError:
            maps = ""
        os.close(wfd)
        try:
            proc.wait(timeout=5)
        except subprocess.TimeoutExpired:
            proc.kill()
            proc.wait()
        if maps:
            print("running")
            sys.stdout.write(maps)
        else:
            print("running-unreadable")
        return
    os.close(wfd)
    if proc.returncode < 0:
        sig = -proc.returncode
        print("signal", sig, signal.Signals(sig).name)
    else:
        print("exited", proc.returncode)


if __name__ == "__main__":
    main()
