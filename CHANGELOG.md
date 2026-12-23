# Changelog

All notable changes are listed here. Versions follow
[Semantic Versioning](https://semver.org/).

## 1.0.0 - 2026-12-23

First stable release, under the MIT License. The sections below list the
work merged for it, newest first.

### Independent review corrections (Phase 6)

- P6-001: `make tooltest` now builds the ELF fixture inputs it needs
  (i386 and x86-64 programs and library objects) and the tool test doubles,
  so `make tooltest`, `make test64` and `make test` work from a clean tree.
  CI runs the tool tests before `make all`.
- P6-002: `hexdump -s 0` seeks to byte 0 of a seekable input even when an
  inherited stdin was positioned elsewhere; without `-s`, input is read
  from its current position.
- P6-003: the hexdump reference implementation seeks or discards in 64 KiB
  chunks instead of reading whole inputs, and the sparse 5 GiB fixture is
  passed to the tool directly (`--in-file`) instead of being copied.
- P6-004: `hexdump` no longer reads again after end of file during `-s`
  skipping.
- P6-005: failing elfinspect mutants are kept under
  `build/test-artifacts/elfinspect-mutation/` with reproduction notes, and
  CI uploads `build/test-artifacts/` when a job fails.
- P6-006: documented SIGPIPE behaviour (shell status 141) and status 3 for
  reported write failures; pipe tests for both tools.
- P6-S01: library archives are rebuilt when a source is added, removed or
  renamed, so no stale member remains; regression script
  `tests/build/archive-members.sh`.
- P6-S02: `make elfcheck` distinguishes unsampled programs from failures
  and reports how many binaries were sampled.
- P6-S03: `docs/elfinspect.md` lists the fields compared with GNU readelf.
- P6C-001: `tests/run.sh` treats a missing or unusable input or expected
  output fixture, a failing `--in-gen` command and a failing input producer
  as harness failures in every mode; before, a missing `--in-file` could
  pass in pipe and paced modes.
- P6C-002: a relative `TEST_ARTIFACTS` is resolved against the calling
  directory, and retained mutants are removed only when the mutation case
  runs, so filtered runs keep earlier evidence.
- P6C-003: `make elfcheck` samples programs with `tests/runtime_sample.py`,
  which uses actual termination information; a normal exit with any status,
  including 126, 127 and 141, is "not sampled", and signals and failed
  execution fail. Regression cases in `tests/tools/harness.sh`.
- P6C-F01: pipe and paced input is written by `tests/feed.py`, which tells a
  closed consumer (BrokenPipeError on its own write) from an input failure
  (status 3); the runner no longer searches producer stderr for
  "Broken pipe".
- P6C-F02: an expected-output fixture that fails validation is never
  copied, so a FIFO fails at once instead of blocking the runner.
- P6C-F03: paced input stops as soon as the program closes its stdin, also
  where SIGPIPE is ignored.
- P6C-F04: `docs/elfinspect.md` reports 236 cases.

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
