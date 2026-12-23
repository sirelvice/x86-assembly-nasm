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
| library | `ar rcs build/lib/libx86.a build/lib/x86/*.o` |
| link | `ld -m elf_i386 -o <program> <obj> build/lib/libx86.a` |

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
- **Library linking:** every program is linked against `libx86.a`, and `ld`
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

Programs that `%include "lib.inc"` need the include path and the library.
Use `make` for those.

## Regression tests

```bash
make test                                  # everything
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
skipped and no emulator is used. After that it runs `make all`, `make test`,
`make elfcheck`, and a rebuild from clean.

## Shared routines and calling convention

`lib/x86/` holds the routines used by more than one program. Every routine
follows the i386 System V (cdecl) convention:

- arguments are pushed right to left;
- the result is returned in `EAX`;
- `EBX`, `ESI`, `EDI` and `EBP` are preserved.

[include/lib.inc](../include/lib.inc) lists each routine with its C-style
signature, return codes and exit statuses.
