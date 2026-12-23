# libasm32 reference

`libasm32` is the static library of shared routines in `lib/x86/`. The build
produces `build/lib/libasm32.a`, and every program links against it. The
interface is declared in [include/asm32.inc](../include/asm32.inc).

| Module | Routines |
| --- | --- |
| `mem.asm` | `asm32_memcpy`, `asm32_memmove`, `asm32_memset`, `asm32_memcmp` |
| `string.asm` | `asm32_strlen`, `asm32_strcmp`, `asm32_strncmp`, `asm32_strchr` |
| `arith.asm` | `asm32_add_i32`, `asm32_sub_i32`, `asm32_mul_i32`, `asm32_div_i32` |
| `int32.asm` | `asm32_parse_int32`, `asm32_format_int32`, `asm32_format_uint32` |
| `io.asm` | `asm32_read_line`, `asm32_write_all` |
| `runtime.asm` | `asm32_die`, `asm32_write_or_die`, `asm32_read_line_or_die`, `asm32_read_int32_or_die`, `asm32_print_int32_line`, `asm32_print_uint32_line`, `asm32_check_arith_or_die` |

## Using the library

```nasm
%include "asm32.inc"            ; constants and extern declarations

    push 5                      ; arguments, last one first
    push text
    call asm32_strlen
    add  esp, 4                 ; the caller removes the arguments
```

Assemble with `-I include/` and put the archive after your object file when
linking:

```bash
nasm -f elf32 -I include/ -o prog.o prog.asm
ld -m elf_i386 -o prog prog.o build/lib/libasm32.a
```

`ld` copies in only the modules a program references. A module that is
pulled in brings its `.bss` buffers with it (`io.asm` has a 4 KiB input
buffer).

`programs/functions/call-ret/main.asm` is a worked example of calling the
library and of writing a function that follows the same convention.

## Calling convention

Every routine follows the i386 System V (cdecl) convention:

- Arguments are pushed on the stack right to left, so the first argument is
  at `[esp+4]` on entry. The caller removes them after the call.
- The result is returned in `EAX`.
- `EAX`, `ECX` and `EDX` may be changed. `EBX`, `ESI`, `EDI`, `EBP` and
  `ESP` are preserved.
- The direction flag (DF) must be clear on entry and is clear on return.
  `asm32_memmove` sets it internally and clears it before returning.
- The other flags are not preserved.
- No routine needs a particular stack alignment.

Sizes and counts are 32-bit. Memory and string sizes are unsigned. The
`len` and `cap` arguments of the I/O and parsing routines are signed, and a
value of 0 or less means "nothing".

Pointers must be valid for the bytes a routine is documented to access. No
routine checks for NULL unless its entry says so.

## Error conventions

The library reports errors in three ways. Each routine uses exactly one.

| Kind | How errors are reported | Routines |
| --- | --- | --- |
| Status code | `EAX` = 0 on success, a positive code on failure; results go through pointer arguments and are written only on success | `asm32_*_i32`, `asm32_parse_int32` |
| Negative result | `EAX` >= 0 is a result, a negative value is an error code | `asm32_read_line`, `asm32_write_all` |
| Does not return | prints one `error: ...` line on stderr and exits | `asm32_die` and the `*_or_die` routines |

The memory and string routines have no error cases.

Constants from `asm32.inc`:

| Constant | Value | Meaning |
| --- | --- | --- |
| `ASM32_OK` | 0 | arithmetic succeeded |
| `ASM32_E_OVERFLOW` | 1 | the true result does not fit in a signed 32-bit integer |
| `ASM32_E_DIVZERO` | 2 | division by zero |
| `ASM32_PARSE_OK` | 0 | number parsed |
| `ASM32_PARSE_INVALID` | 1 | text is not a number |
| `ASM32_PARSE_RANGE` | 2 | number outside -2147483648..2147483647 |
| `ASM32_RL_EOF` | -1 | end of input before any byte of a line |
| `ASM32_RL_TOO_LONG` | -2 | line longer than `cap`; it has been consumed |
| `ASM32_RL_IO_ERROR` | -3 | `read` failed |
| `ASM32_EXIT_OK` | 0 | process exit status: success |
| `ASM32_EXIT_INPUT` | 1 | exit status: invalid input |
| `ASM32_EXIT_ARITH` | 2 | exit status: overflow or division by zero |
| `ASM32_EXIT_IO` | 3 | exit status: read or write failure |
| `ASM32_INT32_TEXT_MAX` | 11 | longest text from `asm32_format_int32` |

## Memory routines (`mem.asm`)

A count of 0 accesses no memory, so the pointers are not used and may be
invalid. Bytes are compared as unsigned values.

### asm32_memcpy

```c
void *asm32_memcpy(void *dst, const void *src, size_t n);
```

Copies `n` bytes from `src` to `dst`. Returns `dst`.

- Caller: the two regions must not overlap. If they might, use
  `asm32_memmove`. Overlapping regions give an unspecified result but never
  access memory outside the two regions.
- Accesses exactly `src[0..n)` and `dst[0..n)`.

### asm32_memmove

```c
void *asm32_memmove(void *dst, const void *src, size_t n);
```

Copies `n` bytes from `src` to `dst` as if through a temporary buffer.
Returns `dst`. The regions may overlap.

- When `dst` lies inside `(src, src + n)`, the copy runs from the last byte
  to the first. Otherwise it runs first to last.
- Accesses exactly `src[0..n)` and `dst[0..n)`.

### asm32_memset

```c
void *asm32_memset(void *dst, int c, size_t n);
```

Stores the low byte of `c` into `dst[0..n)`. Returns `dst`.

### asm32_memcmp

```c
int asm32_memcmp(const void *a, const void *b, size_t n);
```

Compares `n` bytes. Returns 0 if they are all equal. Otherwise it returns
`a[i] - b[i]` for the first index `i` where they differ, with both bytes read
as unsigned. The result is negative when `a` sorts first.

- Stops at the first difference. Never reads past index `n - 1`.

## String routines (`string.asm`)

Strings are NUL-terminated. Bytes are compared as unsigned values. No
routine reads past the terminating NUL (or past `n` bytes for
`asm32_strncmp`).

### asm32_strlen

```c
size_t asm32_strlen(const char *s);
```

Returns the number of bytes before the terminating NUL.

- Caller: `s` must be terminated.

### asm32_strcmp

```c
int asm32_strcmp(const char *a, const char *b);
```

Returns 0 if the strings are equal. Otherwise it returns `a[i] - b[i]` at the
first position where they differ. A string that is a prefix of the other
sorts first, because its NUL is compared as 0.

- Caller: both strings must be terminated.

### asm32_strncmp

```c
int asm32_strncmp(const char *a, const char *b, size_t n);
```

Like `asm32_strcmp`, but compares at most `n` bytes. Returns 0 when `n` is 0.

- Caller: each string must be terminated or have at least `n` readable
  bytes.

### asm32_strchr

```c
char *asm32_strchr(const char *s, int c);
```

Returns a pointer to the first byte of `s` equal to the low byte of `c`, or
0 (NULL) if there is none. When the low byte of `c` is 0, it returns a
pointer to the terminating NUL.

- Caller: `s` must be terminated.

## Checked arithmetic (`arith.asm`)

These routines compute a signed 32-bit result and report whether it is
exact. They return a status in `EAX` and store the result through a pointer
only on success. On failure the result variables keep their old values.

```c
int asm32_add_i32(int32_t a, int32_t b, int32_t *sum);
int asm32_sub_i32(int32_t a, int32_t b, int32_t *difference);
int asm32_mul_i32(int32_t a, int32_t b, int32_t *product);
int asm32_div_i32(int32_t a, int32_t b, int32_t *quotient, int32_t *remainder);
```

| Routine | Returns `ASM32_E_OVERFLOW` when | Returns `ASM32_E_DIVZERO` when |
| --- | --- | --- |
| `asm32_add_i32` | `a + b` is outside the int32 range | never |
| `asm32_sub_i32` | `a - b` is outside the int32 range | never |
| `asm32_mul_i32` | `a * b` is outside the int32 range | never |
| `asm32_div_i32` | `a` is -2147483648 and `b` is -1 | `b` is 0 |

- `asm32_div_i32` truncates toward zero. The remainder has the sign of `a`,
  and `a == quotient * b + remainder`. Either pointer may be 0 (NULL) to
  discard that value.
- `asm32_div_i32` never executes `idiv` with arguments that would raise a
  divide error (SIGFPE).
- Caller: the result pointers of `add`, `sub` and `mul` must be valid.
- Pass the status to `asm32_check_arith_or_die` to turn a failure into an
  error message and exit status 2.

## Integer text (`int32.asm`)

### asm32_parse_int32

```c
int asm32_parse_int32(const char *s, int len, int32_t *out);
```

Parses `s[0..len)` as an optional `+` or `-` followed by one or more ASCII
digits, with nothing else (no spaces). Leading zeros are allowed.

- Returns `ASM32_PARSE_OK` and stores the value in `*out`.
- Returns `ASM32_PARSE_INVALID` for malformed text (including empty text or
  a lone sign), or `ASM32_PARSE_RANGE` for a value outside
  -2147483648..2147483647. The text is scanned left to right and the first
  problem found is reported. `*out` is not written.
- Reads only `s[0..len)`; `s` need not be terminated.

### asm32_format_int32 and asm32_format_uint32

```c
int asm32_format_int32(int32_t value, char *buf);
int asm32_format_uint32(uint32_t value, char *buf);
```

Write the decimal text of `value` to `buf` and return its length. The text
is not NUL-terminated.

- Caller: `buf` must have room for 11 bytes (`asm32_format_int32`) or 10
  bytes (`asm32_format_uint32`).
- -2147483648 is formatted correctly.

## Input and output (`io.asm`)

### asm32_read_line

```c
int asm32_read_line(char *dst, int cap);
```

Reads the next line from stdin into `dst`, without its terminator. A line
ends at `\n`, `\r\n` or end of input. A `\r` that is not followed by `\n` is
ordinary data. At most `cap` bytes are stored and `dst` is not
NUL-terminated.

- Returns the line length (>= 0), `ASM32_RL_EOF`, `ASM32_RL_TOO_LONG` or
  `ASM32_RL_IO_ERROR`. After `ASM32_RL_TOO_LONG` the whole line has been
  consumed, so the next call starts at the next line.
- `read` is retried on EINTR. Input is buffered in a 4096-byte internal
  buffer, so bytes after the current line may already have been read from
  the file descriptor.
- Not reentrant: the buffer is shared by all callers.

### asm32_write_all

```c
int asm32_write_all(int fd, const void *buf, int len);
```

Writes all `len` bytes to `fd`, continuing after partial writes and
retrying on EINTR.

- Returns 0 on success, or a negative errno such as -9 (EBADF) or -32
  (EPIPE). A `write` that returns 0 is reported as -5 (EIO).
- `len` of 0 or less writes nothing and returns 0.

## Runtime helpers (`runtime.asm`)

These routines are for programs that cannot continue after an error. On
failure each prints one line on stderr and exits with the status shown. A
failure to write that line cannot be reported and is ignored.

| Routine | Behaviour | Exits with |
| --- | --- | --- |
| `void asm32_die(const char *msg, int len, int status)` | writes `msg` to stderr and exits; never returns | `status` |
| `void asm32_write_or_die(const void *buf, int len)` | `asm32_write_all` to stdout | 3 on write failure |
| `int asm32_read_line_or_die(char *dst, int cap)` | `asm32_read_line`; returns the length | 1 at end of input or for a long line, 3 on read failure |
| `int32_t asm32_read_int32_or_die(void)` | reads a line of at most 32 bytes and parses it | 1 for an invalid or out-of-range number, plus the cases above |
| `void asm32_print_int32_line(const char *prefix, int len, int32_t v)` | writes `prefix`, the signed value and `\n` to stdout | 3 on write failure |
| `void asm32_print_uint32_line(const char *prefix, int len, uint32_t v)` | as above, unsigned | 3 on write failure |
| `void asm32_check_arith_or_die(int status)` | returns if `status` is `ASM32_OK` | 2 with `error: division by zero` for `ASM32_E_DIVZERO`, `error: arithmetic overflow` for any other non-zero status |

`asm32_read_int32_or_die` and the two print routines use internal buffers
and are not reentrant.

## Tests

`make libtest` builds and runs the unit tests in `tests/lib/`. They are
described in [build-and-test.md](build-and-test.md#library-unit-tests).
