# libasm64 reference (x86-64)

`libasm64` is the x86-64 counterpart of [libasm32](library.md). Its sources
are in `lib/x86_64/`, the build produces `build/lib/libasm64.a`, and the
interface is declared in [include/asm64.inc](../include/asm64.inc). System
call numbers are in [include/linux64.inc](../include/linux64.inc).

| Module | Routines |
| --- | --- |
| `mem.asm` | `asm64_memcpy`, `asm64_memmove`, `asm64_memset`, `asm64_memcmp` |
| `string.asm` | `asm64_strlen`, `asm64_strcmp`, `asm64_strncmp`, `asm64_strchr`, `asm64_memchr` |
| `arith.asm` | `asm64_add_i64`, `asm64_sub_i64`, `asm64_mul_i64`, `asm64_div_i64` |
| `int64.asm` | `asm64_parse_i64`, `asm64_parse_u64`, `asm64_format_i64`, `asm64_format_u64`, `asm64_format_hex` |
| `sys.asm` | `asm64_sys_read`, `asm64_sys_write`, `asm64_sys_pread`, `asm64_sys_fstat`, `asm64_sys_open`, `asm64_sys_close`, `asm64_sys_lseek`, `asm64_sys_mmap`, `asm64_sys_munmap`, `asm64_exit` |
| `io.asm` | `asm64_read`, `asm64_read_full`, `asm64_pread_full`, `asm64_write_all` |
| `bufio.asm` | `asm64_reader_init`, `asm64_reader_getc`, `asm64_read_line`, `asm64_writer_init`, `asm64_writer_write`, `asm64_writer_flush` |
| `runtime.asm` | `asm64_die`, `asm64_die_errno`, `asm64_errno_text`, `asm64_write_or_die`, `asm64_check_arith_or_die` |

The x86-64 programs in `programs64/` show the library in use.

## Using the library

```nasm
default rel                     ; RIP-relative addressing for [label]
%include "asm64.inc"

    lea  rdi, [text]            ; first argument
    call asm64_strlen           ; RAX = length
```

```bash
nasm -f elf64 -I include/ -o prog.o prog.asm
ld -m elf_x86_64 -o prog prog.o build/lib/libasm64.a
```

The result is a static executable with no C library and no dynamic loader.

## The AMD64 System V calling convention

Every public routine follows it.

| Item | Rule |
| --- | --- |
| Integer and pointer arguments | `RDI`, `RSI`, `RDX`, `RCX`, `R8`, `R9`, in that order. No routine here takes more than six. |
| Return value | `RAX`; a second value in `RDX` (only `asm64_errno_text` uses it) |
| May be changed by the callee | `RAX`, `RCX`, `RDX`, `RSI`, `RDI`, `R8` to `R11`, flags |
| Preserved by the callee | `RBX`, `RBP`, `R12` to `R15`, `RSP` |
| Stack alignment | `RSP` is a multiple of 16 at the `call` instruction, so it is 8 past a multiple of 16 on entry |
| Direction flag | clear on entry and on return |
| 32-bit arguments (`int`) | only the low 32 bits are meaningful; the upper half may hold anything |
| Red zone | a leaf function may use the 128 bytes below `RSP` without moving it (`asm64_format_*` do) |

Keeping the stack aligned: a function that calls others must, before its
first call, move `RSP` by an odd multiple of 8 bytes in total (pushes plus
`sub rsp`). For example one push, three pushes, or two pushes plus
`sub rsp, 8`. At the process entry point `_start`, `RSP` is already a
multiple of 16. The comments in `io.asm`, `bufio.asm` and
`programs64/functions/factorial` show the arithmetic. The unit tests check
alignment at every call between library modules.

Linux system calls use a different convention:

| Item | System call rule |
| --- | --- |
| Instruction | `syscall` |
| Number | `RAX` |
| Arguments | `RDI`, `RSI`, `RDX`, `R10`, `R8`, `R9` (the fourth is `R10`, not `RCX`) |
| Result | `RAX`; -4095 to -1 is a negated errno |
| Clobbered | `RCX` (return address) and `R11` (saved flags); all other registers are preserved |

`asm64_sys_mmap` is the only wrapper with a fourth argument, and it moves
`RCX` to `R10` before `syscall`.

## Differences from the 32-bit library

| | libasm32 (i386) | libasm64 (x86-64) |
| --- | --- | --- |
| Calling convention | cdecl: arguments on the stack | System V AMD64: arguments in registers |
| Callee-saved | `EBX`, `ESI`, `EDI`, `EBP` | `RBX`, `RBP`, `R12` to `R15` (`RSI` and `RDI` are scratch) |
| Stack alignment | none required | 16 bytes at every call |
| System calls | `int 0x80`, numbers from `unistd_32.h` (write = 4) | `syscall`, numbers from `unistd_64.h` (write = 1) |
| Integers | 32-bit | 64-bit; signed and unsigned parsing |
| Sizes | signed `int` for I/O lengths | `size_t` throughout |
| Line input | one static 4 KiB buffer, stdin only | caller-owned reader on any descriptor; any number at once |
| Output | `write_all` | `write_all` plus a buffered writer |
| Files and memory | none | open, close, lseek, mmap, munmap |
| Addressing | absolute | RIP-relative (`default rel`) |

The memory, string, arithmetic and integer-text algorithms are the 32-bit
ones with wider registers, and the edge cases are the same: zero counts
touch no memory, bytes compare as unsigned, results are written only on
success, and the most negative integer is formatted and parsed correctly.

## Error conventions

| Kind | How errors are reported | Routines |
| --- | --- | --- |
| Status code | `EAX` = 0 on success, a positive code on failure; results through pointers, written only on success | `asm64_*_i64`, `asm64_parse_*` |
| Negated errno | `RAX` >= 0 is a result, -4095 to -1 is `-errno` | `asm64_sys_*`, `asm64_read*`, `asm64_write_all`, `asm64_writer_*` |
| Reader codes | `RAX` >= 0 is data; `ASM64_RL_EOF` (-1), `ASM64_RL_TOO_LONG` (-2), `ASM64_RL_IO_ERROR` (-3, errno in the reader) | `asm64_reader_getc`, `asm64_read_line` |
| Does not return | writes one line on stderr and exits | `asm64_die*`, `asm64_write_or_die`, `asm64_check_arith_or_die` |

Test an `asm64_sys_mmap` result with `cmp rax, -4095` / `jae error`,
because a valid address can look negative as a signed number. For the
other routines `test rax, rax` / `js error` works.

Status and exit codes have the same values as in libasm32: `ASM64_OK` 0,
`ASM64_E_OVERFLOW` 1, `ASM64_E_DIVZERO` 2; `ASM64_PARSE_OK` 0,
`ASM64_PARSE_INVALID` 1, `ASM64_PARSE_RANGE` 2; `ASM64_EXIT_OK` 0,
`ASM64_EXIT_INPUT` 1, `ASM64_EXIT_ARITH` 2, `ASM64_EXIT_IO` 3.

## Memory and string routines

```c
void  *asm64_memcpy(void *dst, const void *src, size_t n);   /* regions must not overlap */
void  *asm64_memmove(void *dst, const void *src, size_t n);  /* regions may overlap */
void  *asm64_memset(void *dst, int c, size_t n);             /* stores the low byte of c */
int    asm64_memcmp(const void *a, const void *b, size_t n);
size_t asm64_strlen(const char *s);
int    asm64_strcmp(const char *a, const char *b);
int    asm64_strncmp(const char *a, const char *b, size_t n);
char  *asm64_strchr(const char *s, int c);
void  *asm64_memchr(const void *s, int c, size_t n);
```

The contracts are those of the [32-bit routines](library.md#memory-routines-memasm),
with these additions:

- Comparison results are `a[i] - b[i]` of the first differing bytes, read
  as unsigned, and sign-extended to all of `RAX`.
- `asm64_memchr` returns a pointer to the first of `s[0..n)` equal to the
  low byte of `c`, or 0. It does not stop at NUL bytes, and with `n` = 0 it
  reads nothing.
- A count of 0 touches no memory; the pointers may then be invalid.

## Checked arithmetic

```c
int asm64_add_i64(int64_t a, int64_t b, int64_t *sum);
int asm64_sub_i64(int64_t a, int64_t b, int64_t *difference);
int asm64_mul_i64(int64_t a, int64_t b, int64_t *product);
int asm64_div_i64(int64_t a, int64_t b, int64_t *quotient, int64_t *remainder);
```

Each returns `ASM64_OK` and stores the exact result, or
`ASM64_E_OVERFLOW` when it does not fit in a signed 64-bit integer.
`asm64_div_i64` returns `ASM64_E_DIVZERO` for `b` = 0 and
`ASM64_E_OVERFLOW` for -9223372036854775808 / -1, truncates toward zero,
gives the remainder the sign of `a`, and accepts NULL for either output
pointer. On failure nothing is written.

## Integer text

```c
int    asm64_parse_i64(const char *s, size_t len, int64_t *out);
int    asm64_parse_u64(const char *s, size_t len, uint64_t *out);
size_t asm64_format_i64(int64_t value, char *buf);
size_t asm64_format_u64(uint64_t value, char *buf);
size_t asm64_format_hex(uint64_t value, size_t min_digits, char *buf);
```

- Parsing reads exactly `s[0..len)` (no NUL needed) and accepts an optional
  sign followed by one or more ASCII digits, with nothing else. Leading
  zeros are allowed. `asm64_parse_u64` accepts `+` but rejects `-`.
- The ranges are -9223372036854775808 to 9223372036854775807 and 0 to
  18446744073709551615. The text is scanned left to right and the first
  problem is reported: `ASM64_PARSE_INVALID` or `ASM64_PARSE_RANGE`.
  `*out` is written only on success.
- Formatting writes at most `ASM64_INT64_TEXT_MAX` (20) bytes, not
  NUL-terminated, and returns the length. The caller provides the room.
- `asm64_format_hex` writes `value` in lowercase hexadecimal without a
  prefix, zero-padded to at least `min_digits` digits. `min_digits` above
  16 counts as 16 and 0 counts as 1, so the result is 1 to 16 bytes. It is
  not NUL-terminated. `tools/hexdump` uses it for offsets and byte values.

## System call wrappers

```c
ssize_t asm64_sys_read(int fd, void *buf, size_t n);
ssize_t asm64_sys_write(int fd, const void *buf, size_t n);
ssize_t asm64_sys_pread(int fd, void *buf, size_t n, off_t offset);
int     asm64_sys_fstat(int fd, struct stat *st);
int     asm64_sys_open(const char *path, int flags, int mode);
int     asm64_sys_close(int fd);
off_t   asm64_sys_lseek(int fd, off_t offset, int whence);
void   *asm64_sys_mmap(void *addr, size_t len, int prot, int flags, int fd, off_t offset);
int     asm64_sys_munmap(void *addr, size_t len);
void    asm64_exit(int status);   /* does not return */
```

Each makes exactly one system call and returns the kernel's result: the
value on success, `-errno` on failure. Nothing is retried. Constants for
`flags`, `whence`, `prot` and the mapping flags are in `asm64.inc`
(`ASM64_O_*`, `ASM64_SEEK_*`, `ASM64_PROT_*`, `ASM64_MAP_*`).

`asm64_sys_pread` reads at `offset` without moving the file position.
`asm64_sys_fstat` fills a buffer of `ASM64_STAT_SIZE` (144) bytes; the
include file gives the offsets of the two fields the library's users need,
`ASM64_STAT_MODE` (32-bit `st_mode`) and `ASM64_STAT_ST_SIZE` (64-bit
`st_size`), and the masks `ASM64_S_IFMT` and `ASM64_S_IFREG`.

Resource ownership:

- A descriptor returned by `asm64_sys_open` belongs to the caller, who must
  close it with `asm64_sys_close` (the kernel closes it at exit). Use
  `ASM64_O_CLOEXEC` unless the descriptor should survive an `execve`.
- `asm64_sys_close` is not retried on EINTR: Linux has already released the
  descriptor, and a retry could close one opened by other code in between.
  Close each descriptor exactly once.
- A mapping from `asm64_sys_mmap` belongs to the caller, who must release
  it with `asm64_sys_munmap` using the same length. A file mapping stays
  valid after its descriptor is closed. A length of 0 is rejected with
  -EINVAL, so map empty files only after checking their size.
- `asm64_exit` does not flush writers. Flush them first.

## Reliable I/O

```c
ssize_t asm64_read(int fd, void *buf, size_t n);
ssize_t asm64_read_full(int fd, void *buf, size_t n);
ssize_t asm64_pread_full(int fd, void *buf, size_t n, off_t offset);
ssize_t asm64_write_all(int fd, const void *buf, size_t n);
```

| Routine | Behaviour | Returns |
| --- | --- | --- |
| `asm64_read` | one `read`, retried while it fails with EINTR; may return fewer than `n` bytes | bytes read, 0 at end of file, or `-errno` |
| `asm64_read_full` | reads until `n` bytes or end of file, joining partial reads | the total (less than `n` only at end of file), or `-errno` if any read fails |
| `asm64_pread_full` | like `asm64_read_full`, but reads from `offset` with `pread` and leaves the file position unchanged | as `asm64_read_full` |
| `asm64_write_all` | writes all `n` bytes, continuing after partial writes and retrying EINTR | 0, or `-errno`; a write that makes no progress returns -EIO |

With `n` = 0 none of them makes a system call. After an `asm64_read_full`
or `asm64_pread_full` error, bytes read before it are in `buf` but not
counted.

## Buffered reader and writer

The caller allocates the state (`ASM64_READER_SIZE` or `ASM64_WRITER_SIZE`
bytes, 8-byte aligned) and the buffer, and owns both. The library never
allocates memory or closes descriptors. Each reader or writer is
independent, so several can be used at once. They are not safe to share
between threads.

```c
void    asm64_reader_init(reader *r, int fd, void *buf, size_t cap);
int64_t asm64_reader_getc(reader *r);
int64_t asm64_read_line(reader *r, char *dst, size_t cap);
```

- `cap` of the reader buffer must be at least 1.
- `asm64_reader_getc` returns the next byte (0 to 255), `ASM64_RL_EOF`, or
  `ASM64_RL_IO_ERROR` with `-errno` stored at `ASM64_READER_ERROR`. End of
  file is sticky: later calls return `ASM64_RL_EOF` without reading.
- `asm64_read_line` reads the next line into `dst` without its terminator.
  A line ends at `\n`, `\r\n` or end of file; a `\r` that is not followed by
  `\n` is data. It returns the length, `ASM64_RL_EOF` (no bytes before end
  of file), `ASM64_RL_TOO_LONG` (more than `cap` bytes; the whole line was
  consumed and the next call starts at the next line) or
  `ASM64_RL_IO_ERROR`. `dst` is not NUL-terminated.
- The reader may read ahead, up to its buffer size, past the line it
  returns.

```c
void    asm64_writer_init(writer *w, int fd, void *buf, size_t cap);
ssize_t asm64_writer_write(writer *w, const void *data, size_t n);
ssize_t asm64_writer_flush(writer *w);
```

- `cap` must be at least 1. Data is written with `asm64_write_all` whenever
  the buffer fills, and by `asm64_writer_flush`.
- Both return 0 or `-errno`. After a failed flush the buffered bytes are
  discarded and the buffer is empty.
- The caller must call `asm64_writer_flush` before exiting, closing the
  descriptor or reusing the buffer.

## Runtime helpers

| Routine | Behaviour |
| --- | --- |
| `void asm64_die(const char *msg, size_t len, int status)` | writes `msg` to stderr and exits with `status` |
| `void asm64_die_errno(const char *what, size_t len, int64_t err, int status)` | writes `<what>: <errno text>\n` to stderr and exits |
| `{const char *, size_t} asm64_errno_text(int64_t err)` | text for an errno in `RAX`, its length in `RDX`; `err` may be negated; unknown values give `unknown error` |
| `void asm64_write_or_die(const void *buf, size_t len)` | writes to stdout, or exits with 3 and `error: write failed` |
| `void asm64_check_arith_or_die(int status)` | returns for `ASM64_OK`; otherwise exits with 2 and `error: division by zero` or `error: arithmetic overflow` |

None of them flushes buffered writers.

## Tests

`make libtest64` runs the unit tests in `tests/lib64/`. They are described
in [build-and-test.md](build-and-test.md#library-unit-tests).
