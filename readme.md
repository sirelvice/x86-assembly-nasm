# x86 Assembly and Linux Systems Programming

[![CI](https://github.com/sirelvice/x86-assembly-nasm/actions/workflows/ci.yml/badge.svg)](https://github.com/sirelvice/x86-assembly-nasm/actions/workflows/ci.yml)

NASM programs, libraries and tools for Linux on i386 and x86-64. Everything
calls the kernel directly (`int 0x80` or `syscall`) and links statically
without a C library. The repository started as a set of learning exercises
and is organized and tested as a small toolkit.

**New here?** Follow the [Getting started guide](docs/getting-started.md).

## Contents

- **18 example programs** (13 i386, 5 x86-64): registers, arithmetic, control
  flow, calling conventions, input parsing, file I/O and memory mapping.
- **libasm32 and libasm64:** static libraries with memory and string
  routines, checked arithmetic, integer parsing and formatting, system call
  wrappers, reliable and buffered I/O, and error reporting.
- **hexdump:** a hex viewer with start offset, length and row width
  options, for files and pipes, in fixed memory.
- **elfinspect:** an ELF32/i386 and ELF64/x86-64 header inspector that
  checks offsets, sizes and indexes against the file before reading them and
  reports W+X segments and the stack setting.
- **Verification:** program, library, ABI, fault-injection, reference and
  mutation tests and ELF permission checks, run in CI on every pull request.

## Prerequisites

- Linux on x86-64 with IA-32 execution support (including WSL2)
- NASM, GNU binutils and GNU Make; bash, coreutils and Python 3 for tests
  (installation steps are in the Getting started guide)

## Quick start

```bash
make              # build both architectures into build/
make test         # run every test suite (or test32, test64)
make elfcheck     # verify ELF properties of every binary

printf '7\n-10\n*\n' | build/programs/calculator/main
build/tools/hexdump -n 64 /bin/true
build/tools/elfinspect -l /bin/true
```

## Documentation

- [Getting started](docs/getting-started.md): a step-by-step first tour
- [Architecture](docs/architecture.md): layout, libraries, system calls, build
- [Programs](docs/programs.md): each program, exit statuses and limitations
- [libasm32](docs/library.md) and [libasm64](docs/library64.md): calling
  conventions, error codes and every routine
- [hexdump](docs/hexdump.md) and [elfinspect](docs/elfinspect.md): usage,
  output, validation and limitations
- [Building](docs/build-and-test.md), [testing](docs/testing.md): runners, layers, CI
- [Assembly basics](docs/assembly-basics.md), [changelog](CHANGELOG.md)

## License

No license has been chosen yet. Until one is added, all rights are reserved
by the author.
