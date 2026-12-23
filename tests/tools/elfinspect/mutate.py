#!/usr/bin/env python3
"""Seeded mutation testing for elfinspect.

    mutate.py BIN WORKDIR KEEPDIR SEED COUNT FILE...

For each FILE, writes COUNT mutants (random byte changes, header and table
fields set to boundary values, truncations), runs BIN on each with a random
option set and a timeout, and compares stdout, stderr and exit status with
reference.inspect(). The same SEED always produces the same mutants.

A crash, any signal, a timeout or any difference is a failure. Each failing
mutant is copied to KEEPDIR, which should outlive the test run, with a .txt
file beside it that gives the seed, base file, mutant number, option, the
commands that reproduce the result, and the expected and actual results.
KEEPDIR is created only when a mutant fails. Prints "N mutants checked" and
exits 0 only if every mutant passed.
"""

import os
import random
import shutil
import subprocess
import sys

sys.dont_write_bytecode = True     # keep the source tree clean
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import reference  # noqa: E402

TIMEOUT = 5
OPTIONS = [("-a", 7), ("-h", 1), ("-l", 2), ("-S", 4), ("-lS", 6)]
WIDTHS = (1, 2, 4, 8)


def interesting(rng, size):
    """A value likely to hit a boundary check."""
    return rng.choice([
        0, 1, 2, 3, 0x7f, 0x80, 0xff, 0x100, 0xfffe, 0xffff, 0x10000,
        0x7fffffff, 0x80000000, 0xffffffff, 1 << 32, (1 << 63) - 1, 1 << 63,
        (1 << 64) - 1, (1 << 64) - 8, size, size - 1, size + 1, size // 2,
        rng.randrange(0, 1 << 64), rng.randrange(0, max(size, 1) * 2)])


def table_offsets(data):
    """Offsets of the program and section header tables, if readable."""
    found = []
    if len(data) < 64 or data[:4] != b"\x7fELF":
        return found
    if data[4] == 2:
        phoff = int.from_bytes(data[32:40], "little")
        shoff = int.from_bytes(data[40:48], "little")
    else:
        phoff = int.from_bytes(data[28:32], "little")
        shoff = int.from_bytes(data[32:36], "little")
    for off in (phoff, shoff):
        if 0 < off < len(data):
            found.append(off)
    return found


def mutate(rng, data):
    d = bytearray(data)
    size = len(d)
    hot = [0] + table_offsets(data)    # header, program and section tables
    for _ in range(rng.randint(1, 4)):
        kind = rng.randrange(6)
        if kind == 0 and size:          # flip random bytes anywhere
            for _ in range(rng.randint(1, 8)):
                d[rng.randrange(size)] = rng.randrange(256)
        elif kind in (1, 2):            # a field near a table start
            width = rng.choice(WIDTHS)
            base = rng.choice(hot)
            off = base + rng.randrange(0, 256) // width * width
            if off + width <= len(d):
                value = interesting(rng, size) & ((1 << 8 * width) - 1)
                d[off:off + width] = value.to_bytes(width, "little")
        elif kind == 3 and size:        # an ELF header field
            width = rng.choice((2, 4, 8))
            off = rng.randrange(16, 64 - width + 1, 2)
            if off + width <= len(d):
                value = interesting(rng, size) & ((1 << 8 * width) - 1)
                d[off:off + width] = value.to_bytes(width, "little")
        elif kind == 4 and size:        # truncate
            del d[rng.choice([rng.randrange(size), rng.randrange(min(size, 128))]):]
            size = len(d)
        elif kind == 5 and size > 16:   # an identification byte
            d[rng.randrange(4, 16)] = rng.choice([0, 1, 2, 3, 0xff])
    return bytes(d)


def retain(keep, target, seed, base, n, option, problem, expected, run):
    """Copies a failing mutant to KEEP with a description; returns its path."""
    os.makedirs(keep, exist_ok=True)
    name = "seed%d-%s-%d" % (seed, os.path.basename(base), n)
    kept = os.path.abspath(os.path.join(keep, name + ".elf"))
    shutil.copyfile(target, kept)
    here = os.path.dirname(os.path.abspath(__file__))
    with open(kept[:-4] + ".txt", "w") as fh:
        fh.write("problem:  %s\n" % problem)
        fh.write("seed:     %d (mutant %d of %s)\n" % (seed, n, base))
        fh.write("option:   %s\n" % option)
        fh.write("reproduce:\n  %s %s %s\n" % (sys.argv[1], option, kept))
        fh.write("  python3 %s/reference.py %s %s\n" % (here, option, kept))
        fh.write("expected (exit %d):\n%s%s" % (expected[2], expected[0],
                                                expected[1]))
        if run is not None:
            fh.write("actual (exit %d):\n%s%s" % (
                run.returncode, run.stdout.decode(errors="replace"),
                run.stderr.decode(errors="replace")))
    return kept


def main():
    binary, work, keep = sys.argv[1:4]
    seed, count = int(sys.argv[4]), int(sys.argv[5])
    os.makedirs(work, exist_ok=True)
    rng = random.Random(seed)
    checked = failed = 0
    for path in sys.argv[6:]:
        with open(path, "rb") as fh:
            base = fh.read()
        for n in range(count):
            data = mutate(rng, base)
            option, want = rng.choice(OPTIONS)
            target = os.path.join(work, "mutant")
            with open(target, "wb") as fh:
                fh.write(data)
            exp_out, exp_err, exp_rc = reference.inspect(data, want)
            problem, run = None, None
            try:
                run = subprocess.run([binary, option, target],
                                     capture_output=True, timeout=TIMEOUT)
            except subprocess.TimeoutExpired:
                problem = "timed out after %ds" % TIMEOUT
            else:
                if run.returncode < 0:
                    problem = "killed by signal %d" % -run.returncode
                elif run.returncode != exp_rc:
                    problem = "exit status %d, expected %d" % (
                        run.returncode, exp_rc)
                elif run.stdout != exp_out.encode():
                    problem = "stdout differs"
                elif run.stderr != exp_err.encode():
                    problem = "stderr differs"
            checked += 1
            if problem:
                failed += 1
                kept = retain(keep, target, seed, path, n, option, problem,
                              (exp_out, exp_err, exp_rc), run)
                sys.stderr.write("mutant %d of %s (%s): %s; kept as %s\n" % (
                    n, path, option, problem, kept))
    if failed:
        sys.stderr.write("%d of %d mutants failed (seed %d)\n" % (
            failed, checked, seed))
        return 1
    print("%d mutants checked" % checked)
    return 0


if __name__ == "__main__":
    sys.exit(main())
