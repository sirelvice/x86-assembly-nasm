# Programs and repository layout

## Repository layout

- `programs/`: small focused assembly programs (listed below)
- `lib/x86/`: shared routines for line input, integer parsing and
  formatting, and error reporting. [include/lib.inc](../include/lib.inc)
  documents the interface.
- `include/`: Linux i386 system call constants and the library interface
- `tests/`: regression runner, test cases and ELF checks
- `docs/`: concept notes and build and test documentation
- `workbench/`: scratch experiments. `exit.asm` also serves as the toolchain
  smoke test.

## Programs

Each program is built from `<dir>/<name>.asm` to `build/<dir>/<name>`.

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
`%define` defaults. These can be overridden when assembling, for example
`-DA_VALUE=7`. The test suite uses this to check boundary values.

## Exit statuses

| Status | Meaning |
| --- | --- |
| 0 | success |
| 1 | invalid input (bad number, number out of range, invalid operator, line too long, no input) or a result the program cannot display |
| 2 | arithmetic error (overflow, division by zero) |
| 3 | read or write failure |

Errors are reported as one `error: ...` line on stderr.

## Known limitations

- Integers are signed 32-bit. The calculators perform one operation per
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
  for write errors. Programs that use `lib/x86` do.
- The automated tests approximate terminal input by writing one line at a
  time into a pipe. Behaviour on a real terminal was checked manually with
  `script(1)`, not in the automated suite.
