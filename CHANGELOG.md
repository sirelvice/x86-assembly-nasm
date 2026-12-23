# Changelog

All notable changes are listed here. Versions follow
[Semantic Versioning](https://semver.org/); no version has been released
yet.

## Unreleased

### Documentation and presentation

- Getting started guide (`docs/getting-started.md`), architecture overview
  (`docs/architecture.md`) and testing overview with verified counts
  (`docs/testing.md`); README revised with a CI badge.

### elfinspect (PR #6)

- `tools/elfinspect`: validating ELF header, program header and section
  header inspector for little-endian ELF32/i386 and ELF64/x86-64, with W+X
  and stack reporting, extended numbering and bounded name reads.
- `libasm64`: `asm64_sys_pread`, `asm64_sys_fstat` and `asm64_pread_full`.
- Tests: golden files, a Python reference implementation over 144
  fixtures, a GNU readelf cross-check, 1600 seeded mutants and `pread`
  fault injection; `--err-file` in the test runner.

### hexdump (PR #5)

- `tools/hexdump`: hex viewer for files and standard input with `-w`, `-s`
  and `-n`, fixed memory use, and seeking past the end of large files.
- Tests: hand-written fixtures, a Python reference implementation, a sparse
  5 GiB file, `/dev/full`, a 4 MiB address-space limit and an `lseek`
  test double.

### x86-64 and systems programming (PR #4)

- `libasm64` (AMD64 System V): memory, string, checked arithmetic, 64-bit
  integer text, system call wrappers, reliable I/O, buffered reader and
  writer, and error reporting.
- x86-64 programs: `args`, `factorial`, `cat`, `mmap-count` and `sum`.
- x86-64 regression and unit tests, with ABI checks and `ld --wrap` fault
  injection; ELF checks for both architectures.

### libasm32 (PR #3)

- `libasm32` with `asm32_`-prefixed memory, string and checked arithmetic
  routines alongside the existing integer text, line input and error
  routines.
- Unit tests with calling-convention checks, guard bytes and guard pages.

### Documentation (PR #2)

- README shortened; details moved into `docs/`.

### Engineering foundation (PR #1)

- Root `Makefile` with incremental, parallel-safe builds into `build/`,
  warnings as errors and DWARF debug information.
- Regression test runner with file, pipe and paced input modes, and
  assemble-time variants.
- ELF memory-permission checks and a non-executable stack in every binary.
- GitHub Actions CI; correctness fixes from an initial audit.
