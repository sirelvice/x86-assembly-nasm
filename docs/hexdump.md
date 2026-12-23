# hexdump

`hexdump` displays a file or standard input as hexadecimal bytes with their
ASCII characters. It is a standalone x86-64 Linux program written in NASM.
It uses [libasm64](library64.md) and system calls only, with no C library.

Source: `tools/hexdump/main.asm`. Binary: `build/tools/hexdump` (built by
`make` or `make all64`).

## Usage

```text
hexdump [OPTION]... FILE
hexdump --help
```

`FILE` is a path, or `-` for standard input. Exactly one file is required.

| Option | Meaning |
| --- | --- |
| `-w WIDTH` | bytes per row, from 1 to 64; default 16 |
| `-s OFFSET` | start at absolute byte `OFFSET` of the input; default: where the input is |
| `-n LENGTH` | display at most `LENGTH` bytes; default: to the end |
| `--` | end of options: the next argument is the file, even if it starts with `-` |
| `--help` | print the help text on stdout and exit with status 0 |

- Options may come before or after the file and in any order. If an option
  is repeated, the last value wins.
- Each value is a separate argument (`-w 8`, not `-w8`).
- Numbers are unsigned decimal: digits with an optional leading `+`.
  Negative numbers, hexadecimal, spaces and empty values are rejected.
  `OFFSET` may be at most 9223372036854775807 (2^63 - 1, the largest file
  offset Linux accepts); `LENGTH` may be up to 18446744073709551615.

## Output format

```text
$ printf 'Hello, world!\n' | build/tools/hexdump -w 8 -
00000000  48 65 6c 6c 6f 2c 20 77  |Hello, w|
00000008  6f 72 6c 64 21 0a        |orld!.|
0000000e
```

Each row contains:

1. the offset of its first byte in the input, in lowercase hexadecimal with
   at least 8 digits (more for offsets of 4 GiB and above, up to 16);
2. two spaces;
3. the bytes as two lowercase hexadecimal digits each, separated by single
   spaces; a short last row is padded with spaces so the next column lines
   up;
4. two spaces and the bytes as ASCII between `|` characters: bytes 0x20 to
   0x7e appear as themselves and all others as `.`.

The final line is the offset just past the last byte shown. For an empty
input, or when nothing is shown, it is the start offset.

Offsets are positions in the input, so with `-s 100` the first row is
labelled `00000064`. Every row is printed; repeated rows are not collapsed.
The output contains no colours or other terminal control sequences and is
the same on every run.

## Behaviour

- **Streaming with fixed memory:** input is read in chunks of up to 64 KiB
  and output is written through a 64 KiB buffer. All buffers are static, so
  memory use does not depend on the input size. The tests run it with the
  address space limited to 4 MiB.
- **Offsets:** with `-s`, even `-s 0`, a seekable input (a regular file,
  including one redirected to stdin) is positioned at that absolute offset
  with `lseek`, wherever an inherited standard input descriptor was. A pipe
  or terminal is read and discarded up to the offset in 64 KiB chunks.
  Without `-s`, the input is read from its current position: a file named on
  the command line starts at byte 0, but standard input inherited at another
  position starts there, and the offsets shown count from that point, not
  from the start of the file.
- **End of input:** once a read reports end of file, `hexdump` does not read
  again. This matters on a terminal, where more input can follow Ctrl-D.
- **Past the end:** if the input ends before `OFFSET`, nothing is shown and
  the final line is `OFFSET`. This holds for files, pipes and offsets beyond
  the largest file size the file system supports. `lseek` reports such an
  offset as EINVAL; `hexdump` accepts that only when `lseek(SEEK_END)`
  confirms a size below `OFFSET`, and otherwise reports `error: cannot seek`
  with status 3.
- **Lengths:** `-n 0` shows only the final line. A length past the end of the
  input stops at the end.
- **Reliable I/O:** reads are retried after EINTR and short reads are
  normal; every write is completed, retrying after EINTR and partial writes.
- **Descriptors:** a file opened by `hexdump` is closed before it exits,
  including on errors after opening. Standard input is never closed.

## Exit status and errors

| Status | Meaning |
| --- | --- |
| 0 | success, or `--help` |
| 1 | invalid command line |
| 3 | open, seek, read, write or close failure reported by a system call |
| 141 (shell) | killed by SIGPIPE (see below) |

Errors are one line on stderr, for example:

```text
error: missing file operand (use - for standard input)
error: unknown option: -x
error: option requires a value: -w
error: invalid width: abc
error: width out of range (1 to 64): 65
error: invalid offset: -1
error: offset out of range: 9223372036854775808
error: length out of range: 18446744073709551616
error: too many file operands: second.bin
error: cannot open file: no such file or directory
error: read failed: is a directory
error: write failed: no space left on device
```

After a read error, the rows already formatted are written before the error
is reported. After a write error, buffered output is discarded.

**SIGPIPE.** Status 3 covers failures that a system call reports. Signals
keep their default actions. Writing to a pipe whose reader has exited, as in
`hexdump big.bin | head -1`, raises SIGPIPE, which terminates `hexdump`
without a message; shells report this as status 141 (128 + 13). If the
process that starts `hexdump` ignores SIGPIPE, the tool inherits that, the
write fails with EPIPE instead, and it reports
`error: write failed: broken pipe` with status 3.

## Examples

```bash
build/tools/hexdump /bin/true                 # whole file, 16 bytes per row
build/tools/hexdump -n 64 /bin/true           # ELF header
build/tools/hexdump -s 64 -n 56 /bin/true     # first program header
build/tools/hexdump -w 32 data.bin            # 32 bytes per row
head -c 100 /dev/urandom | build/tools/hexdump -
build/tools/hexdump -- -odd-name              # a file whose name starts with -
```

## Testing

`make tooltest` runs `tests/tools/hexdump.sh`. It compares the output with
hand-written fixtures and with `tests/tools/hexdump/reference.py`, an
independent Python implementation of the format above. It also checks
stdout, stderr and exit status for invalid arguments and file errors, and
runs inputs from files and pipes. Other cases use a sparse 5 GiB file for
offsets past 4 GiB, `/dev/full` for write errors, and a 4 MiB address-space
limit for the fixed-memory behaviour. The sparse file is passed to the tool
directly, never copied, and a check confirms that the tool's standard input
is the fixture itself; the reference implementation seeks or discards in
64 KiB chunks and is itself run under a 100 MiB address-space limit.

Further cases cover `-s` on an inherited standard input moved to byte 10
(absolute with `-s`, including `-s 0`, and relative without it), output to
a working pipe, to a closed pipe and to a closed pipe with SIGPIPE ignored,
and two `ld --wrap` test doubles: an `lseek` that fails with EINVAL, and an
`asm64_read` whose standard input reports end of file and then has more
data, which must never be read. The tests need `python3`, `truncate` and
`dd`.

## Limitations

- Numbers are decimal only; no `0x` prefix or size suffixes such as `K`.
- One input file per run.
- No squeezing of repeated rows, no alternative layouts (such as grouping,
  uppercase or octal), and no reverse conversion.
- Only Linux on x86-64.
