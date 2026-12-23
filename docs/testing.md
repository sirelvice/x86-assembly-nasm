# Testing and verification

This document summarizes how the repository is verified. The runners and
the case format are described in [build-and-test.md](build-and-test.md);
the tool-specific tests in [hexdump.md](hexdump.md#testing) and
[elfinspect.md](elfinspect.md#testing).

## Commands

```bash
make test          # every suite below except elfcheck, both architectures
make test32        # progtest and libtest (i386)
make test64        # progtest64, libtest64 and tooltest (x86-64)
make progtest      # i386 program tests (tests/cases/)
make progtest64    # x86-64 program tests (tests/cases64/)
make tooltest      # hexdump and elfinspect tests (tests/tools/)
make libtest       # libasm32 unit tests (tests/lib/)
make libtest64     # libasm64 unit tests (tests/lib64/)
make elfcheck      # ELF properties of every binary
tests/run.sh build calculator    # only program cases whose id contains "calculator"
```

GitHub Actions (`.github/workflows/ci.yml`) runs each of these as a separate
step on every pull request and every push to `main`, after `make all`, and
finishes with a rebuild from clean.

## Verification layers

| Layer | What it checks | Where |
| --- | --- | --- |
| Program tests | exact stdout, stderr and exit status of each program for given arguments and input; any signal or timeout fails | `tests/run.sh`, `tests/cases*/` |
| Input modes | the same case with stdin from a file, a pipe, and a pipe fed one line at a time | `tests/run.sh` |
| Assemble-time variants | programs with built-in values reassembled with `-D` boundary values | `variant` in `tests/cases/` |
| Library unit tests | results, error statuses, untouched outputs on failure, guard bytes and guard pages around buffers | `tests/lib/`, `tests/lib64/` |
| ABI checks | every library call is wrapped: callee-saved registers hold canaries, the stack pointer is unchanged, the direction flag is clear, and on x86-64 `RSP` is 16-byte aligned at each call | `harness.inc` (`CCALL`) |
| Fault injection | `ld --wrap` test doubles: partial reads and writes, EINTR, chosen errors (`test_io`); failing `lseek` and EOF followed by more data (hexdump); short and failing `pread` (elfinspect); writes to `/dev/full` and to closed pipes | `tests/lib64/test_io.asm`, `tests/tools/` |
| Reference implementations | Python implementations of each tool's documented output, written independently of the assembly and compared byte for byte | `tests/tools/*/reference.py` |
| External cross-check | elfinspect's header fields, program headers and section headers against GNU `readelf -W` | `tests/tools/elfinspect/readelf_check.py` |
| Mutation testing | seeded malformed ELF files from 8 base files; any crash, signal, timeout or difference from the reference fails | `tests/tools/elfinspect/mutate.py` |
| ELF checks | class, machine and type; static (no interpreter or dynamic section); a non-executable `PT_GNU_STACK`; no writable and executable segment; runtime mappings sampled where possible | `tests/elfcheck.sh` |

## Counts

The figures below come from the CI run for pull request #8 at commit `3216a8f`. They
use different units and are not added together.

**Program and tool tests** (`tests/run.sh`). A case is one `t` line; a run
is one case in one input mode. The runner reports runs.

| Suite | Cases | Runs |
| --- | --- | --- |
| i386 programs (`make progtest`) | 155 | 365 |
| x86-64 programs (`make progtest64`) | 48 | 77 |
| hexdump (`make tooltest`) | 100 | 108 |
| elfinspect (`make tooltest`) | 236 | 236 |
| test infrastructure (`make tooltest`) | 4 | 4 |

**Library unit tests** (`tests/run-lib.sh`). Each test program prints one
line per check. The figures are individual checks (assertions), ABI checks
included, across 10 test programs; they are not independent test cases.

| Library | Test programs | Checks |
| --- | --- | --- |
| libasm32 (`make libtest`) | 4 | 277 |
| libasm64 (`make libtest64`) | 6 | 562 |

**Inputs inside single cases.** Each of these is one elfinspect case:

- the readelf cross-check compares 18 well-formed files;
- the mutation suite checks 1600 mutants (200 from each of 8 base files,
  seed 20261223);
- the retention case runs a nested mutation suite against a deliberately
  wrong binary and checks the kept fixture.

The elfinspect cases also use 146 fixture files: 144 written by
`make_fixtures.py` plus two stripped copies.

**ELF checks** (`make elfcheck`): 20 executables, the 18 example programs
(13 i386, 5 x86-64) and the 2 tools. 5 were sampled at run time; the
other 15 exited before sampling and are reported as not sampled, so their
runtime mappings were not checked.

**Test infrastructure** (`tests/tools/harness.sh`): one case runs the
runner on 18 nested runs (missing, unreadable, directory, failing generator,
empty and missing expected-output fixtures, each in three modes); one on 7
expected-output fixtures (FIFOs, a directory, missing, unreadable, valid and
empty) under a 3 s limit; one on 11 nested runs, repeated with SIGPIPE
default and ignored (a fixture deleted after validation, also one named
"Broken pipe", normal input with a final line without a newline, and a
program that stops reading after one byte, in pipe and paced modes), which
also checks that no producer survives; and one runs `make elfcheck`'s checks on
7 purpose-built binaries (normal exits 0, 126, 127 and 141, SIGPIPE, not
executable, and one that blocks and is sampled). Where privileges let the
"unreadable" fixture be opened, that case is expected to run normally.

**Archive membership** (`tests/build/archive-members.sh`): 4 checks that
`libasm64.a` matches its sources initially and after a source is added,
renamed and removed.

## Limits of the verification

- Tests run on Linux x86-64 only. The i386 binaries run through the
  kernel's 32-bit compatibility layer, as on the CI runner; no other kernel
  or emulator is tested.
- Terminal input is approximated by a pipe fed one line at a time.
- The reference implementations follow the same written specification as
  the tools, so a mistake in the specification itself would not be found by
  comparing them. The golden files and the readelf cross-check are the
  independent anchors.
- The mutation suite is bounded and seeded; it is a regression check, not
  exhaustive fuzzing.
- The ELF checks cover memory permissions and static linking only. They are
  not a security assessment.
- Passing tests show agreement with the documented behaviour on the cases
  tested; they do not prove the absence of defects. An independent review
  found the defects corrected in Phase 6 (see `CHANGELOG.md`); that review
  does not establish that none remain.
