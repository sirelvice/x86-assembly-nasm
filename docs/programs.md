# Programs and repository layout

## Repository layout

- `programs/`: small focused i386 programs (listed below)
- `programs64/`: x86-64 programs (listed below)
- `tools/`: standalone x86-64 utilities: `hexdump` (see
  [hexdump.md](hexdump.md)) and `elfinspect` (see [elfinspect.md](elfinspect.md))
- `lib/x86/`: the `libasm32` library: memory and string routines, checked
  arithmetic, line input, integer parsing and formatting, and error
  reporting. See [library.md](library.md).
- `lib/x86_64/`: the `libasm64` library for x86-64, which adds file,
  memory-mapping and buffered I/O routines. See [library64.md](library64.md).
- `include/`: Linux system call constants for each architecture
  (`linux32.inc`, `linux64.inc`) and the library interfaces (`asm32.inc`,
  `asm64.inc`)
- `tests/`: program regression runner and cases (`tests/cases/`,
  `tests/cases64/`, `tests/tools/`), library unit tests (`tests/lib/`, `tests/lib64/`) and
  ELF checks
- `docs/`: architecture, build, testing, library and tool documentation,
  and concept notes
- `workbench/`: scratch experiments. `exit.asm` also serves as the toolchain
  smoke test.

## i386 programs

Each program is built from `<dir>/<name>.asm` to `build/<dir>/<name>`.

| Program | What it does | What it teaches |
| --- | --- | --- |
| `control-flow/pass-fail` | PASS if a score is >= 40 | `cmp`, signed jumps, `sys_write` |
| `control-flow/compare-integers` | Which of two integers is larger, and by how much | signed comparison, unsigned difference |
| `control-flow/loop-1-10` | Prints 1 to 10 | counted loops, callee-saved registers |
| `arithmetic/expression` | Computes B + C - (E * D) | `add`/`sub`/`imul`, overflow flag |
| `functions/division/main` | a / b for single-digit quotients | `cdq`/`idiv`, divide-error cases |
| `functions/division/multi_digit` | a / b, any signed quotient | integer to ASCII, `INT_MIN` |
| `functions/call-ret` | String length and the checked sum of an array | `call`/`ret`, stack frames, arguments and return values |
| `input/echo` | Echoes one line of input | buffered, bounded line input |
| `input/parse-int` | Parses a line as a signed 32-bit integer | ASCII to integer, validation, overflow |
| `calculator/main` | Interactive `+ - * /` calculator | checked arithmetic through the library, operands kept in memory |
| `calculator/interactive` | Same calculator, operands kept in registers | register lifecycle across calls, `call` through a register |
| `calculator/fixed-operands` | The original calculator with assembled-in operands | dispatch on an operator |

Programs with fixed operands (`pass-fail`, `compare-integers`, `loop-1-10`,
`expression`, `division`, `fixed-operands`, `call-ret`) take their values from
`%define` defaults. These can be overridden when assembling, for example
`-DA_VALUE=7`. The test suite uses this to check boundary values.

`workbench/exit`, `pass-fail` and `division/*` are kept self-contained on
purpose: they show raw system calls and inline arithmetic without the
library. `expression` uses the library only for output and keeps its
`jo` checks inline, because the overflow flag is its subject.

## x86-64 programs

These are in `programs64/` and are built to `build/programs64/`.

| Program | Usage | What it teaches |
| --- | --- | --- |
| `args` | `args [ARG]...`: prints argc and each argument | the initial process stack, argc and argv, buffered output |
| `functions/factorial` | `factorial N`: N! for N from 0 to 1000 (overflow above 20) | recursion, stack frames, 16-byte stack alignment, checked multiplication |
| `files/cat` | `cat PATH`: copies a file to stdout | open, read, write, close; partial writes; errno messages |
| `files/mmap-count` | `mmap-count PATH`: prints byte and line counts | lseek, mmap, munmap and who releases what |
| `input/sum` | sums integers from stdin, one per line | buffered line input, 64-bit parsing, checked addition |

`factorial` checks the stack alignment in every frame and exits with status
4 if it is ever wrong; that would be a bug in the program.

## Exit statuses

| Status | Meaning |
| --- | --- |
| 0 | success |
| 1 | invalid input (bad number, number out of range, invalid operator, line too long, no input) or a result the program cannot display |
| 2 | arithmetic error (overflow, division by zero) |
| 3 | read or write failure |

Errors are reported as one `error: ...` line on stderr.

## Known limitations

- Integers are signed 32-bit in the i386 programs and 64-bit in the x86-64
  programs. The calculators perform one operation per
  run. Division truncates toward zero and discards the remainder.
- Numbers must be an optional sign followed by digits, with no spaces.
  Input lines are limited to 32 bytes for numbers and 64 bytes for `echo`.
  Longer lines are rejected, not truncated.
- Input is read in blocks of up to 4096 bytes. When stdin is a pipe or
  file, input after the lines a program uses is consumed and discarded.
  On a terminal, each read returns one line, so nothing extra is consumed.
- Prompts are written to stdout even when input is not a terminal.
- The self-contained examples (`pass-fail`, `division/*`, and the text
  lines of `compare-integers`) write with raw `int 0x80` and do not check
  for write errors. Programs that use `libasm32` do.
- The automated tests approximate terminal input by writing one line at a
  time into a pipe. Behaviour on a real terminal was checked manually with
  `script(1)`, not in the automated suite.
- The x86-64 file programs read regular files. `mmap-count` gets the size
  with `lseek`, so it is not meant for pipes or devices.
