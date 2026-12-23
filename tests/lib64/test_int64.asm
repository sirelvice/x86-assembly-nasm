; tests/lib64/test_int64.asm - asm64_parse_i64, asm64_parse_u64,
; asm64_format_i64, asm64_format_u64

%include "harness.inc"

%define UNTOUCHED 0x5A5A5A5A5A5A5A5A

; PARSE fn, "text", status, value, "description"
%macro PARSE 5
[section .rodata]
%%s db %2
%%n equ $ - %%s
__?SECT?__
    mov  rax, UNTOUCHED
    mov  [value], rax
    lea  rdi, [rel %%s]
    mov  esi, %%n
    lea  rdx, [value]
    CCALL %1
    CHECK_EQ rax, %3, %5
    CHECK_EQ qword [value], %4, %5
%endmacro

; FORMAT fn, value, "expected", "description"
%macro FORMAT 4
[section .rodata]
%%e db %3
%%n equ $ - %%e
__?SECT?__
    lea  rdi, [text]
    mov  al, 0xAA
    mov  ecx, 32
    rep  stosb
    mov  rdi, %2
    lea  rsi, [text + 4]
    CCALL %1
    CHECK_EQ rax, %%n, %4
    lea  rdi, [text + 4]
    lea  rsi, [rel %%e]
    mov  edx, %%n
    call t_bytes_eq
    CHECK_EQ32 eax, 1, %4
    CHECK_EQ32 byte [text + 3], 0xAA, %4
    CHECK_EQ32 byte [text + 4 + %%n], 0xAA, %4
%endmacro

; HEX value, min_digits, "expected", "description"
%macro HEX 4
[section .rodata]
%%e db %3
%%n equ $ - %%e
__?SECT?__
    lea  rdi, [text]
    mov  al, 0xAA
    mov  ecx, 32
    rep  stosb
    mov  rdi, %1
    mov  rsi, %2
    lea  rdx, [text + 4]
    CCALL asm64_format_hex
    CHECK_EQ rax, %%n, %4
    lea  rdi, [text + 4]
    lea  rsi, [rel %%e]
    mov  edx, %%n
    call t_bytes_eq
    CHECK_EQ32 eax, 1, %4
    CHECK_EQ32 byte [text + 3], 0xAA, %4
    CHECK_EQ32 byte [text + 4 + %%n], 0xAA, %4
%endmacro

section .bss
    value   resq 1
    text    resb 32

section .text
    global _start

_start:
    PARSE asm64_parse_i64, "0", ASM64_PARSE_OK, 0, "parse_i64 0"
    PARSE asm64_parse_i64, "-0", ASM64_PARSE_OK, 0, "parse_i64 -0"
    PARSE asm64_parse_i64, "+42", ASM64_PARSE_OK, 42, "parse_i64 +42"
    PARSE asm64_parse_i64, "-17", ASM64_PARSE_OK, -17, "parse_i64 -17"
    PARSE asm64_parse_i64, "4294967296", ASM64_PARSE_OK, 4294967296, "parse_i64 2^32"
    PARSE asm64_parse_i64, "9223372036854775807", ASM64_PARSE_OK, 0x7FFFFFFFFFFFFFFF, "parse_i64 INT64_MAX"
    PARSE asm64_parse_i64, "-9223372036854775808", ASM64_PARSE_OK, 0x8000000000000000, "parse_i64 INT64_MIN"
    PARSE asm64_parse_i64, "00000000000000000000000001", ASM64_PARSE_OK, 1, "parse_i64 leading zeros"
    PARSE asm64_parse_i64, "9223372036854775808", ASM64_PARSE_RANGE, UNTOUCHED, "parse_i64 INT64_MAX + 1 is out of range"
    PARSE asm64_parse_i64, "-9223372036854775809", ASM64_PARSE_RANGE, UNTOUCHED, "parse_i64 INT64_MIN - 1 is out of range"
    PARSE asm64_parse_i64, "99999999999999999999", ASM64_PARSE_RANGE, UNTOUCHED, "parse_i64 20 nines is out of range"
    PARSE asm64_parse_i64, "", ASM64_PARSE_INVALID, UNTOUCHED, "parse_i64 empty text is invalid"
    PARSE asm64_parse_i64, "-", ASM64_PARSE_INVALID, UNTOUCHED, "parse_i64 a lone sign is invalid"
    PARSE asm64_parse_i64, "12a", ASM64_PARSE_INVALID, UNTOUCHED, "parse_i64 trailing junk is invalid"
    PARSE asm64_parse_i64, "1 ", ASM64_PARSE_INVALID, UNTOUCHED, "parse_i64 a trailing space is invalid"
    PARSE asm64_parse_i64, "--1", ASM64_PARSE_INVALID, UNTOUCHED, "parse_i64 two signs are invalid"
    PARSE asm64_parse_i64, "/", ASM64_PARSE_INVALID, UNTOUCHED, "parse_i64 the byte before '0' is invalid"
    PARSE asm64_parse_i64, ":", ASM64_PARSE_INVALID, UNTOUCHED, "parse_i64 the byte after '9' is invalid"

    PARSE asm64_parse_u64, "0", ASM64_PARSE_OK, 0, "parse_u64 0"
    PARSE asm64_parse_u64, "+7", ASM64_PARSE_OK, 7, "parse_u64 +7"
    PARSE asm64_parse_u64, "18446744073709551615", ASM64_PARSE_OK, -1, "parse_u64 UINT64_MAX"
    PARSE asm64_parse_u64, "9223372036854775808", ASM64_PARSE_OK, 0x8000000000000000, "parse_u64 2^63"
    PARSE asm64_parse_u64, "18446744073709551616", ASM64_PARSE_RANGE, UNTOUCHED, "parse_u64 UINT64_MAX + 1 is out of range"
    PARSE asm64_parse_u64, "184467440737095516150", ASM64_PARSE_RANGE, UNTOUCHED, "parse_u64 21 digits is out of range"
    PARSE asm64_parse_u64, "-1", ASM64_PARSE_INVALID, UNTOUCHED, "parse_u64 a minus sign is invalid"
    PARSE asm64_parse_u64, "+", ASM64_PARSE_INVALID, UNTOUCHED, "parse_u64 a lone sign is invalid"
    PARSE asm64_parse_u64, "", ASM64_PARSE_INVALID, UNTOUCHED, "parse_u64 empty text is invalid"

    FORMAT asm64_format_i64, 0, "0", "format_i64 0"
    FORMAT asm64_format_i64, -45, "-45", "format_i64 -45"
    FORMAT asm64_format_i64, 4294967296, "4294967296", "format_i64 2^32"
    FORMAT asm64_format_i64, 0x7FFFFFFFFFFFFFFF, "9223372036854775807", "format_i64 INT64_MAX"
    FORMAT asm64_format_i64, 0x8000000000000000, "-9223372036854775808", "format_i64 INT64_MIN"
    FORMAT asm64_format_u64, 0, "0", "format_u64 0"
    FORMAT asm64_format_u64, 10, "10", "format_u64 10"
    FORMAT asm64_format_u64, -1, "18446744073709551615", "format_u64 UINT64_MAX"

    HEX 0, 0, "0", "format_hex 0 has one digit"
    HEX 0, 8, "00000000", "format_hex pads to min_digits"
    HEX 0xab, 2, "ab", "format_hex uses lowercase"
    HEX 0x5, 2, "05", "format_hex pads a single digit"
    HEX 0x123, 2, "123", "format_hex does not truncate to min_digits"
    HEX 0x100000000, 8, "100000000", "format_hex grows past 32 bits"
    HEX -1, 8, "ffffffffffffffff", "format_hex UINT64_MAX"
    HEX 0x1, 99, "0000000000000001", "format_hex caps padding at 16 digits"
    HEX 0xfedcba9876543210, 1, "fedcba9876543210", "format_hex all digits"

    jmp  t_finish

section .note.GNU-stack noalloc noexec nowrite progbits
