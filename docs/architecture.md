# Architecture

This document describes how the repository is organized and how its parts
depend on each other. Details of each part are in the documents linked
below.

## Overview

```mermaid
flowchart TB
    subgraph i386["i386 (int 0x80)"]
        P32["programs/, workbench/"]
        L32["libasm32.a<br/>lib/x86/"]
        I32["include/asm32.inc<br/>include/linux32.inc"]
    end
    subgraph x64["x86-64 (syscall)"]
        P64["programs64/"]
        T64["tools/hexdump<br/>tools/elfinspect"]
        L64["libasm64.a<br/>lib/x86_64/"]
        I64["include/asm64.inc<br/>include/linux64.inc"]
    end
    K["Linux kernel"]
    P32 --> L32
    P32 -->|"int 0x80"| K
    L32 --> K
    P64 --> L64
    T64 --> L64
    L64 --> K
    I32 -.-> P32 & L32
    I64 -.-> P64 & T64 & L64
```

Solid arrows are calls; dotted arrows from the include files are
`%include` dependencies. Nothing links against a C library, and every
binary is a static ELF executable.

## Source organization

| Area | i386 | x86-64 |
| --- | --- | --- |
| Programs | `programs/`, `workbench/` | `programs64/` |
| Tools | none | `tools/hexdump/`, `tools/elfinspect/` |
| Library sources | `lib/x86/` | `lib/x86_64/` |
| Library interface | `include/asm32.inc` | `include/asm64.inc` |
| System call numbers | `include/linux32.inc` | `include/linux64.inc` |
| Program tests | `tests/cases/` | `tests/cases64/`, `tests/tools/` |
| Library unit tests | `tests/lib/` | `tests/lib64/` |

The two architectures share no object files. Each has its own source tree,
include files, library and tests, and the build output mirrors the source
tree under `build/`.

## Libraries

`libasm32` and `libasm64` are static archives. `ld` copies in only the
members a program references.

- **libasm32** (i386 System V, cdecl): memory and string routines, checked
  32-bit arithmetic, integer parsing and formatting, bounded line input,
  reliable writes and error reporting. See [library.md](library.md).
- **libasm64** (AMD64 System V): the same groups for 64-bit integers, plus
  one wrapper per system call (`read`, `write`, `pread64`, `open`, `close`,
  `lseek`, `fstat`, `mmap`, `munmap`, `exit`), reliable I/O that retries
  EINTR and joins partial transfers, and a buffered reader and writer. See
  [library64.md](library64.md).

All public symbols carry an `asm32_` or `asm64_` prefix and all constants
an `ASM32_` or `ASM64_` prefix, so neither library collides with libc
names. Routines report errors through return values (a status code, or a
negated errno for system calls), never through a global `errno`.

## System call interface

Programs talk to Linux directly:

- **i386:** `int 0x80`, with the call number in `EAX` and arguments in
  `EBX`, `ECX`, `EDX`, `ESI`, `EDI`. Every i386 program issues some calls
  itself (at least `exit`). The self-contained examples (`workbench/exit`,
  `pass-fail`, `division/*`) use nothing else; the others do their checked
  input and output through `libasm32`.
- **x86-64:** `syscall`, with the call number in `RAX` and arguments in
  `RDI`, `RSI`, `RDX`, `R10`, `R8`, `R9`. All x86-64 code reaches the
  kernel through the `asm64_sys_*` wrappers, which return the kernel's
  result unchanged: a value, or `-errno`.

## Memory management

- The libraries never allocate memory or close descriptors. The caller
  allocates every buffer and reader or writer state and passes its size.
- Programs and tools use fixed buffers in `.bss`. Input is processed in
  bounded blocks or lines, so memory use does not depend on input size.
  `hexdump` is tested under a 4 MiB address-space limit.
- `programs64/files/mmap-count` is the one program that maps a file. It
  shows who owns the mapping and when it is released.
- Every source ends with a `.note.GNU-stack` section, so every binary has a
  non-executable stack and no writable and executable segment.

## Defensive parsing

The tools treat their input as untrusted:

- **hexdump** validates every number on the command line (overflow
  included), reads in fixed chunks, and handles offsets past the end of the
  input, pipes and very large files.
- **elfinspect** is designed to check each offset, size, count and index
  against the file size before reading, computes `offset + count * size` with overflow
  detection, reads only checked ranges with `pread` into fixed buffers, and
  rejects or warns about malformed structures before using them. It never
  maps, loads or executes the file. See
  [elfinspect.md](elfinspect.md#validation).

## Build and verification

```mermaid
flowchart LR
    SRC["*.asm"] -->|"nasm -M"| DEP["*.d dependencies"]
    SRC -->|nasm| OBJ["*.o"]
    OBJ -->|ar| LIB["libasm32.a / libasm64.a"]
    OBJ -->|ld| BIN["static ELF binaries"]
    LIB -->|ld| BIN
    BIN --> T1["program and tool tests<br/>tests/run.sh"]
    BIN --> T2["library unit tests<br/>tests/run-lib.sh"]
    BIN --> T3["ELF checks<br/>tests/elfcheck.sh"]
```

One `Makefile` builds both architectures with warnings as errors, DWARF
debug information and `%include` dependency tracking, so builds are
incremental and safe with `make -j`. GitHub Actions builds everything and
runs each test suite as a separate step on every pull request and every
push to `main`, then rebuilds from clean. See
[build-and-test.md](build-and-test.md) for the build and
[testing.md](testing.md) for the verification layers.
