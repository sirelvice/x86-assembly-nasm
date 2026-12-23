# x86 Assembly Language: Learning and Experiments

A collection of small x86-32 assembly programs written with NASM for Linux.
Each program focuses on one low-level concept and calls the kernel directly
with `int 0x80`, without a C library.

## Purpose

The repository is a hands-on space for building clear mental models of how
programs execute at the CPU level:

- CPU registers and flags
- instruction execution flow
- arithmetic and logic at the hardware level
- control flow, loops and comparisons
- function calls and calling conventions
- input and output through system calls

Shared routines live in `libasm32`, a small static library. Every program is
built by one Makefile, checked by a regression suite, and verified for basic
ELF memory-permission properties. The library has its own unit tests.

## Prerequisites

- Linux on x86 (32-bit, or 64-bit with IA-32 execution support, including WSL2)
- NASM, GNU binutils and GNU Make
- bash and coreutils for the tests

On Ubuntu or Debian:

```bash
sudo apt-get install nasm binutils make
```

## Quick start

```bash
make              # build every program into build/
make test         # run the program and library tests
make elfcheck     # verify ELF properties
make clean        # remove build/

printf '7\n-10\n*\n' | build/programs/calculator/main
```

## Documentation

- [Programs and repository layout](docs/programs.md): what each program
  does, exit statuses and known limitations
- [libasm32 reference](docs/library.md): calling convention, error codes
  and every library routine
- [Building and testing](docs/build-and-test.md): requirements, build
  details, the test runner, ELF checks and CI
- [Assembly language basics](docs/assembly-basics.md): introductory notes

## License

No license has been chosen yet. Until one is added, all rights are reserved
by the author.
