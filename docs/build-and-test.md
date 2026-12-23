# Building and testing

## Platform and requirements

- **Architecture:** x86-32 (i386) only. Programs are 32-bit ELF executables
  that call Linux directly with `int 0x80`; there is no C library.
- **Operating system:** Linux. The programs also run on an x86-64 Linux
  kernel with 32-bit (IA-32) execution support, which is the norm on desktop
  distributions and WSL2. Developed on Ubuntu 24.04 under WSL2.
- x86-64 programs are not part of the repository yet.

| Tool | Used for | Tested version |
| --- | --- | --- |
| NASM | assembling | 2.16.01 |
| GNU binutils (`ld`, `ar`, `readelf`) | linking, ELF checks | 2.42 |
| GNU Make | building | 4.3 |
| bash and coreutils (`timeout`, `cmp`, `od`) | tests | Ubuntu 24.04 |
| GDB (optional) | debugging; binaries include DWARF debug info | not tested |

## Build

`make` assembles and links every `.asm` file under `programs/` and
`workbench/`:

| Step | Command (as run by make) |
| --- | --- |
| assemble | `nasm -f elf32 -g -F dwarf -w+all -w+error -I include/ -o <obj> <src>` |
| dependencies | `nasm <same flags> -M -MF <obj>.d -MT <obj> -MP <src>` |
| library | `ar rcs build/lib/libasm32.a build/lib/x86/*.o` |
| link | `ld -m elf_i386 -o <program> <obj> build/lib/libasm32.a` |

- **Output layout:** `programs/functions/division/multi_digit.asm` becomes
  `build/programs/functions/division/multi_digit`. The build tree mirrors the
  source tree, so programs that share a file name never collide.
- **Warnings are errors:** `-w+all -w+error`.
- **Debug info:** DWARF (`-g -F dwarf`), so binaries can be stepped in GDB.
- **Incremental builds:** a `nasm -M` pass records `%include` dependencies.
  Editing a source or an included file reassembles only the objects that
  depend on it. A change to the library relinks every program, because all
  programs link the archive. Editing the `Makefile` rebuilds everything.
  (NASM 2.16.01's `-MD`, which writes dependencies while assembling, omits
  included files, so the build uses a separate `-M` pass.)
- **Parallel builds:** `make -j` is safe; every rule creates its own output
  directory.
- **Library linking:** every program is linked against `libasm32.a`, and `ld`
  copies in only the archive members a program references. Self-contained
  programs therefore contain no library code.
- **Build directory:** override it with `make BUILD=/some/dir`.

### Building one file by hand

Self-contained programs (`workbench/exit.asm`, `pass-fail`, `division/main`,
`division/multi_digit`) still build exactly as their headers show, for
example:

```bash
nasm -f elf32 main.asm -o main.o
ld -m elf_i386 -o main main.o
```

Programs that `%include "asm32.inc"` need the include path and the library.
Use `make` for those, or see [library.md](library.md#using-the-library).

## Regression tests

```bash
make test                                  # program and library tests
make progtest                              # program tests only
tests/run.sh build calculator              # only cases whose id contains "calculator"
TEST_TIMEOUT=10 tests/run.sh build         # longer per-run timeout (default 5 s)
```

`tests/run.sh` sources every file in `tests/cases/`. A case looks like this:

```bash
prog programs/calculator/main
t div-by-zero --in '5\n0\n/\n' --out "$ALL" --err 'error: division by zero\n' --rc 2
```

Expected and input bytes are written with `printf '%b'` (so `\n`, `\r` and
`\0NNN` work) and compared with `cmp`. Outputs never pass through shell
command substitution. A case fails if any of these is true:

- stdout or stderr differs from the expected bytes;
- the exit status differs;
- the program was killed by a signal (reported by name, e.g. `SIGSEGV`);
- the program ran past the timeout;
- stdout or stderr contains NUL bytes that the expected output does not.

### Input modes

A case with input runs once in each mode:

| Mode | How stdin is supplied | What it exercises |
| --- | --- | --- |
| `file` | redirected from a regular file | redirection, EOF |
| `pipe` | `cat file \| program` | several lines arriving in one `read` |
| `paced` | one line at a time, 50 ms apart, into a pipe | line-at-a-time delivery, as from a terminal |

Use `--modes 'file pipe'` for inputs containing NUL bytes, which the paced
feeder cannot pass through. Use `--in-gen 'shell command'` for long
generated inputs.

### Assemble-time variants

Programs whose values are fixed in the source are tested at other values by
reassembling them with `-D` overrides:

```bash
variant md-int-min programs/functions/division/multi_digit.asm A_VALUE=-2147483648 B_VALUE=1
t int-min --out 'Result = -2147483648\n'
```

Variants are built under `build/test-variants/` with the same flags as
`make`.

## Library unit tests

```bash
make libtest
```

Each module of `libasm32` has a test program in `tests/lib/`
(`test_mem.asm`, `test_string.asm`, `test_arith.asm`, `test_int32.asm`). They
are linked with a small harness (`harness.asm`, `harness.inc`) that writes
with raw system calls, so a broken library routine cannot hide its own
failure. `tests/run-lib.sh` runs each one with stdin from `/dev/null` and a
10 s timeout (`TEST_TIMEOUT`).

A test program prints one line per check, `ok - ...` or `not ok - ...`, and
exits with 0 only if every check passed. A program fails if it prints a
`not ok` line, exits with another status, is killed by a signal or times
out.

What the checks cover:

- **Calling convention:** every library call goes through the `CCALL` macro.
  It loads canary values into `EBX`, `ESI`, `EDI` and `EBP` and junk into
  `EAX`, `ECX` and `EDX`. After the call it checks that the canaries are
  intact, that `ESP` is unchanged and that the direction flag is clear.
  Each call adds a `calling convention: <routine>` check.
- **Values:** normal cases, boundary values (`INT_MIN`, `INT_MAX`, empty
  strings, single bytes) and every documented error status.
- **Failure leaves outputs alone:** outputs are preset to a sentinel and
  must still hold it after a failed call.
- **Zero-length operations:** called with pointers to an inaccessible page,
  so any access faults.
- **Memory bounds:** destinations are surrounded by guard bytes that must
  stay unchanged. Buffers are also placed so they end on the last byte of a
  page that is followed by an inaccessible page (`mmap2` and `mprotect`).
  Any read or write past the end then raises SIGSEGV and the test fails.
- **memmove overlap:** both directions, adjacent regions and `dst == src`,
  including copies that end at the page boundary.

To add a check, call the routine with `CCALL` and assert the result with
`CHECK_EQ` or `ASSERT` (see `tests/lib/harness.inc`). A new
`tests/lib/test_<name>.asm` file is picked up by the Makefile automatically.

## ELF verification

```bash
make elfcheck
```

`tests/elfcheck.sh` checks every built program:

- ELF class `ELF32`, machine `Intel 80386`, type `EXEC`;
- a `PT_GNU_STACK` header is present and not executable;
- no `PT_LOAD` segment is both writable and executable.

For programs that block on stdin, it also samples the live process's
`/proc/PID/maps` and requires that no mapping is writable and executable and
that `[stack]` is not executable. Programs that exit without reading stdin
are reported as "not sampled".

Every source ends with:

```nasm
section .note.GNU-stack noalloc noexec nowrite progbits
```

Without it, `ld` emits no `PT_GNU_STACK` header. The kernel then maps the
stack and data of these i386 programs as executable.

These checks cover memory permissions only. They are not a general security
assessment.

## Continuous integration

`.github/workflows/ci.yml` runs on `ubuntu-24.04` for pushes to `main` and
for pull requests. It installs `nasm`, then verifies that the runner can
execute i386 binaries. If the runner cannot, the job fails; tests are not
skipped and no emulator is used. After that it runs `make all`, the program
regression tests (`make progtest`), the library unit tests
(`make libtest`), `make elfcheck`, and a rebuild from clean.

## Shared routines and calling convention

`lib/x86/` is built into `libasm32.a`. Every routine follows the i386
System V (cdecl) convention. [library.md](library.md) documents the
convention, the error codes and every routine.
