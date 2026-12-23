# x86 Assembly Language: Learning and Experiments

A collection of small x86 assembly programs written with NASM for Linux, for
both i386 and x86-64. Each program focuses on one low-level concept and calls
the kernel directly (`int 0x80` or `syscall`), without a C library.

## Purpose

The repository is a hands-on space for building clear mental models of how
programs execute at the CPU level:

- CPU registers, flags and instruction execution
- arithmetic and logic at the hardware level
- control flow, loops and comparisons
- function calls and calling conventions
- input and output, files and memory mapping through system calls

Shared routines live in two small static libraries, `libasm32` and
`libasm64`, each with its own unit tests. Two standalone x86-64 tools are
built on `libasm64`: `tools/hexdump`, a hex viewer, and `tools/elfinspect`,
which validates and displays ELF32 and ELF64 headers. One Makefile builds
everything; regression suites and ELF checks verify both architectures.

## Prerequisites

- Linux on x86-64 with IA-32 execution support (including WSL2)
- NASM, GNU binutils and GNU Make; bash, coreutils and Python 3 for tests
  (on Ubuntu or Debian: `sudo apt-get install nasm binutils make`)

## Quick start

```bash
make              # build both architectures into build/
make test         # run every test suite (or test32, test64)
make elfcheck     # verify ELF properties

printf '7\n-10\n*\n' | build/programs/calculator/main
build/tools/hexdump -n 64 /bin/true
build/tools/elfinspect -l /bin/true
```

## Documentation

- [Programs and repository layout](docs/programs.md): what each program
  does, exit statuses and known limitations
- [libasm32](docs/library.md) and [libasm64](docs/library64.md): calling
  conventions, error codes and every library routine
- [hexdump](docs/hexdump.md) and [elfinspect](docs/elfinspect.md): usage,
  output formats, validation and limitations
- [Building and testing](docs/build-and-test.md): requirements, build
  details, the test runner, ELF checks and CI
- [Assembly language basics](docs/assembly-basics.md): introductory notes

## License

No license has been chosen yet. Until one is added, all rights are reserved
by the author.
