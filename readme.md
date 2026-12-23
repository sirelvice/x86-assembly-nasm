# x86 Assembly Language – Learning & Experiments

This repository documents my personal exploration of x86 Assembly
Language using NASM.

The goal is to understand low-level programming concepts such as:

- CPU registers and flags
- Instruction execution flow
- Arithmetic and logic at the hardware level
- Control flow, loops, and comparisons
- Function calls and calling conventions
- Basic input/output using system calls

This is a hands-on learning space focused on clarity, experimentation,
and building strong mental models of how programs execute at the CPU level.
Every program is built by one Makefile, checked by an automated regression
suite, and verified for basic ELF memory-permission properties.

## Platform

- **Architecture:** x86-32 (i386) only. Programs are 32-bit ELF executables
  that call Linux directly with `int 0x80`; there is no C library.
- **Operating system:** Linux. They also run on an x86-64 Linux kernel with
  32-bit (IA-32) execution support, which is the norm on desktop
  distributions and WSL2. Developed on Ubuntu 24.04 under WSL2.
- x86-64 programs are not part of the repository yet.

## Requirements

| Tool | Used for | Tested version |
| --- | --- | --- |
| NASM | assembling | 2.16.01 |
| GNU binutils (`ld`, `ar`, `readelf`) | linking, ELF checks | 2.42 |
| GNU Make | building | 4.3 |
| bash and coreutils (`timeout`, `cmp`, `od`) | tests | Ubuntu 24.04 |
| GDB (optional) | debugging; binaries include DWARF debug info | – |

On Ubuntu or Debian:

```bash
sudo apt-get install nasm binutils make
```

## Build, test, verify

```bash
make              # build every program into build/ (make -j works)
make test         # build, then run the regression suite
make elfcheck     # build, then verify ELF properties
make clean        # remove build/
```

Each program is built from `<dir>/<name>.asm` to `build/<dir>/<name>`:

```bash
build/programs/calculator/main
printf '7\n-10\n*\n' | build/programs/calculator/main
```

Details of the build, the test runner and the ELF checks:
[docs/build-and-test.md](docs/build-and-test.md).

## Structure

- `programs/` – small focused assembly programs (below)
- `lib/x86/` – shared routines: line input, integer parsing and formatting,
  error reporting ([include/lib.inc](include/lib.inc) documents the interface)
- `include/` – Linux i386 system call constants and the library interface
- `tests/` – regression runner, test cases, ELF checks
- `docs/` – concept notes and build/test documentation
- `workbench/` – scratch experiments (`exit.asm` doubles as the toolchain
  smoke test)

## Programs

| Program | What it does | What it teaches |
| --- | --- | --- |
| `control-flow/pass-fail` | PASS if a score is >= 40 | `cmp`, signed jumps, `sys_write` |
| `control-flow/compare-integers` | Which of two integers is larger, and by how much | signed comparison, unsigned difference |
| `control-flow/loop-1-10` | Prints 1 to 10 | counted loops, callee-saved registers |
| `arithmetic/expression` | Computes B + C - (E * D) | `add`/`sub`/`imul`, overflow flag |
| `functions/division/main` | a / b for single-digit quotients | `cdq`/`idiv`, divide-error cases |
| `functions/division/multi_digit` | a / b, any signed quotient | integer to ASCII, `INT_MIN` |
| `input/echo` | Echoes one line of input | buffered, bounded line input |
| `input/parse-int` | Parses a line as a signed 32-bit integer | ASCII to integer, validation, overflow |
| `calculator/main` | Interactive `+ - * /` calculator | checked arithmetic, operands kept in memory |
| `calculator/interactive` | Same calculator, operands kept in registers | register lifecycle across calls |
| `calculator/fixed-operands` | The original calculator with assembled-in operands | dispatch on an operator |

Programs with fixed operands (`pass-fail`, `compare-integers`, `loop-1-10`,
`expression`, `division`, `fixed-operands`) take their values from
`%define` defaults that can be overridden when assembling, e.g.
`-DA_VALUE=7`; the test suite uses this to check boundary values.

### Exit statuses

| Status | Meaning |
| --- | --- |
| 0 | success |
| 1 | invalid input (bad number, number out of range, invalid operator, line too long, no input) or a result the program cannot display |
| 2 | arithmetic error (overflow, division by zero) |
| 3 | read or write failure |

Errors are reported as one `error: ...` line on stderr.

## Known limitations

- Integers are signed 32-bit. The calculators perform one operation per
  run; division truncates toward zero and discards the remainder.
- Numbers must be an optional sign followed by digits, with no spaces.
  Input lines are limited to 32 bytes for numbers and 64 bytes for `echo`;
  longer lines are rejected, not truncated.
- Input is read in blocks of up to 4096 bytes. When stdin is a pipe or
  file, input after the lines a program uses is consumed and discarded.
  On a terminal, each read returns one line, so nothing extra is consumed.
- Prompts are written to stdout even when input is not a terminal.
- The self-contained examples (`pass-fail`, `division/*`, the text lines of
  `compare-integers`) write with raw `int 0x80` and do not check for write
  errors; programs that use `lib/x86` do.
- The automated tests approximate terminal input by writing one line at a
  time into a pipe. Behaviour on a real terminal was checked manually with
  `script(1)`, not in the automated suite.

## License

No license has been chosen yet. Until one is added, all rights are
reserved by the author.
