# Building and testing

This document covers requirements, the build, and the test runners. For an
overview of the verification layers and current test counts, see
[testing.md](testing.md).

## Platform and requirements

- **Architectures:** i386 and x86-64. The i386 programs are 32-bit ELF
  executables that call Linux with `int 0x80`; the x86-64 programs are
  64-bit ELF executables that use `syscall`. All are statically linked and
  use no C library.
- **Operating system:** Linux only. The i386 programs need an x86-64 kernel
  with 32-bit (IA-32) execution support, which is the norm on desktop
  distributions and WSL2, or a 32-bit kernel. Developed on Ubuntu 24.04
  under WSL2.

| Tool | Used for | Tested version |
| --- | --- | --- |
| NASM | assembling | 2.16.01 |
| GNU binutils (`ld`, `ar`, `readelf`, `strip`) | linking, ELF checks, elfinspect fixtures and cross-check | 2.42 |
| GNU Make | building | 4.3 |
| bash and coreutils (`timeout`, `cmp`, `od`, `truncate`, `dd`) | tests | Ubuntu 24.04 |
| Python 3 | reference implementations, fixtures and mutation tests for the tools | 3.12 |
| GDB (optional) | debugging; binaries include DWARF debug info | not tested |

## Build

`make` (or `make all`) builds both architectures. `make all32` builds only
the i386 programs in `programs/` and `workbench/`; `make all64` builds only
the x86-64 programs in `programs64/` and the tools in `tools/` (each
`tools/<name>/main.asm` becomes `build/tools/<name>`).

| Step | i386 (as run by make) | x86-64 (as run by make) |
| --- | --- | --- |
| assemble | `nasm -f elf32 -g -F dwarf -w+all -w+error -I include/ -o <obj> <src>` | the same with `-f elf64` |
| dependencies | `nasm <same flags> -M -MF <obj>.d -MT <obj> -MP <src>` | the same |
| library | `ar rcs build/lib/libasm32.a build/lib/x86/*.o` | `ar rcs build/lib/libasm64.a build/lib/x86_64/*.o` |
| link | `ld -m elf_i386 -o <program> <obj> build/lib/libasm32.a` | `ld -m elf_x86_64 -o <program> <obj> build/lib/libasm64.a` |

- **Output layout:** `programs/functions/division/multi_digit.asm` becomes
  `build/programs/functions/division/multi_digit`. The build tree mirrors the
  source tree, so programs that share a file name never collide. The two
  architectures use separate source trees (`programs/`, `lib/x86/`,
  `tests/lib/` and `programs64/`, `lib/x86_64/`, `tests/lib64/`), so their
  objects and binaries never mix.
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
- **Library linking:** every program is linked against its architecture's
  archive (`libasm32.a` or `libasm64.a`), and `ld`
  copies in only the archive members a program references. Self-contained
  programs therefore contain no library code. The build keeps a list of each
  archive's members (`build/lib/libasm32.members`, `libasm64.members`) and
  rebuilds the archive from scratch when a library source is added, removed
  or renamed, so no stale member survives. `tests/build/archive-members.sh`
  checks this in a scratch copy of the tree.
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
make test                                  # every suite, both architectures
make test32                                # i386 program and library tests
make test64                                # x86-64 program, library and tool tests
make tooltest                              # tool tests only (tests/tools/)
make progtest                              # i386 program tests only
make progtest64                            # x86-64 program tests only
tests/run.sh build calculator              # only cases whose id contains "calculator"
TEST_TIMEOUT=10 tests/run.sh build         # longer per-run timeout (default 5 s)
```

`tests/run.sh` sources every file in `tests/cases/` (i386), or the files
matching `TEST_CASES` (`make progtest64` uses `tests/cases64/*.sh` and
`make tooltest` uses `tests/tools/*.sh`). A case
looks like this:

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

Command-line arguments are given with `--arg`, one per argument, and are
passed to the program unchanged. `--out-file FILE` takes the expected stdout
from a file, for output that is long or contains backslashes, and
`--err-file FILE` the expected stderr. The tool tests are described in
[hexdump.md](hexdump.md#testing) and [elfinspect.md](elfinspect.md#testing).
`--in-file FILE` redirects stdin from an existing file instead of a copy of
the input, for large or sparse fixtures; the file may be empty. A missing,
unreadable or non-regular `--in-file`, `--out-file` or `--err-file`, a
failing `--in-gen` command, or an input producer that fails during a pipe or
paced run is a harness failure, reported in every mode of the case. A
fixture that fails validation is never opened or copied, so a FIFO given as
expected output fails at once instead of blocking. Pipe and paced input is
written by `tests/feed.py`: it stops at once when the program closes its
stdin (the write fails with EPIPE; Python ignores SIGPIPE, so this holds
whatever disposition the runner inherited), which is not a failure, and
exits with status 3 when the input cannot be opened or read, which is. Case
files may create fixture files under `$WORK`, which the runner deletes at
the end. Files a failing case should leave for inspection go under
`$ARTIFACTS` (`build/test-artifacts/`, or `$TEST_ARTIFACTS`; a relative
`TEST_ARTIFACTS` is taken from the directory the runner is started in),
which the runner keeps:

```bash
prog programs64/files/cat/main
t missing-file --arg "$FIX/missing" \
  --err 'error: cannot open file: no such file or directory\n' --rc 3
```

### Input modes

A case with input runs once in each mode:

| Mode | How stdin is supplied | What it exercises |
| --- | --- | --- |
| `file` | redirected from a regular file | redirection, EOF |
| `pipe` | written into a pipe at once by `tests/feed.py` | several lines arriving in one `read` |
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
make libtest      # libasm32, tests/lib/
make libtest64    # libasm64, tests/lib64/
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

### x86-64 library tests

`tests/lib64/` has one test program per area (`test_mem`, `test_string`,
`test_arith`, `test_int64`, `test_sys`, `test_io`) and its own harness,
`harness.inc` and `harness.asm`. It works like the i386 one, with these
differences:

- `CCALL` calls with `RSP` 16-byte aligned. It loads canaries into `RBX`,
  `RBP` and `R12` to `R15`, then checks them, the stack pointer and the
  direction flag after the call. Arguments are loaded into registers first,
  usually through the `CALL1` to `CALL4` macros.
- `test_sys` runs against the real kernel. It opens, reads, seeks and maps
  `/proc/self/exe` and opens `/`, checks `fstat` and `pread` on the open
  file, and checks error results such as -ENOENT, -EBADF, -EISDIR and
  -EINVAL. It also checks `asm64_errno_text`.
- `test_io` is linked with `ld --wrap` for `asm64_sys_read`,
  `asm64_sys_write`, `asm64_sys_pread`, `asm64_read` and `asm64_write_all`. Every call to them,
  including calls the library makes between its own modules, reaches a test
  wrapper first. The wrapper records whether `RSP` was 16-byte aligned at
  the call. In fake mode the system call wrappers are replaced by a script
  that delivers data in small pieces, returns -EINTR on every other call or
  returns a chosen error, so partial transfers, retries and failures are
  tested deterministically.


## ELF verification

```bash
make elfcheck
```

`tests/elfcheck.sh` checks every built program of both architectures. The
Makefile passes `--arch i386` before the i386 programs and `--arch x86_64`
before the x86-64 programs. Each binary must have:

- the class and machine of its architecture: `ELF32` and `Intel 80386`, or
  `ELF64` and `Advanced Micro Devices X86-64`; and type `EXEC`;
- no `PT_INTERP` or `PT_DYNAMIC` header, so it is statically linked and
  needs no C library or dynamic loader;
- a `PT_GNU_STACK` header that is present and not executable;
- no `PT_LOAD` segment is both writable and executable.

For programs that block on stdin, it also samples the live process's
`/proc/PID/maps` and requires that no mapping is writable and executable and
that `[stack]` is not executable. The sampler, `tests/runtime_sample.py`,
uses the process's actual termination information rather than a shell
status, which cannot tell `exit(141)` from SIGPIPE. A program that exits
normally before it can be sampled is reported as "not sampled" with its
exit status, whatever that status is, and so is a running program whose maps
cannot be read; neither counts as verified. A program that cannot be
executed (`execve` fails) or that is terminated by a signal before sampling
fails. The summary counts binaries checked,
sampled, not sampled and failed.

Every source ends with:

```nasm
section .note.GNU-stack noalloc noexec nowrite progbits
```

Without it, `ld` emits no `PT_GNU_STACK` header. The kernel then maps the
stack and data of i386 programs as executable.

These checks cover memory permissions only. They are not a general security
assessment.

## Continuous integration

`.github/workflows/ci.yml` runs on `ubuntu-24.04` for pushes to `main` and
for pull requests. It installs `nasm`, then verifies that the runner can
execute i386 binaries. If the runner cannot, the job fails; tests are not
skipped and no emulator is used. It then runs `make tooltest` on the clean
tree, so a missing dependency of the tool tests fails the job instead of
being hidden by an earlier build. After that it runs `make all` (both
architectures), then each remaining suite as its own step: `make progtest`,
`make libtest`, `make progtest64` and `make libtest64`. It ends with
`make elfcheck`, the archive membership check and a rebuild from clean. When
a step fails, `build/test-artifacts/` is uploaded as the
`test-failure-artifacts` artifact.

## Shared routines and calling conventions

`lib/x86/` is built into `libasm32.a` and follows the i386 System V (cdecl)
convention; see [library.md](library.md). `lib/x86_64/` is built into
`libasm64.a` and follows the AMD64 System V ABI; see
[library64.md](library64.md), which also compares the two.
