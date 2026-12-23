; tests/lib/test_int32.asm - asm32_parse_int32, asm32_format_int32,
; asm32_format_uint32, asm32_write_all and asm32_read_line.
; The runner gives this program an empty stdin (/dev/null).

%include "harness.inc"

%define UNTOUCHED 0x5A5A5A5A
%define EBADF 9

; PARSE "text", expected_status, expected_value, "description"
%macro PARSE 4
[section .rodata]
%%s db %1
%%n equ $ - %%s
__?SECT?__
    mov  dword [value], UNTOUCHED
    push value
    push %%n
    push %%s
    CCALL asm32_parse_int32, 3
    CHECK_EQ eax, %2, %4
    CHECK_EQ dword [value], %3, %4
%endmacro

; FORMAT fn, value, "expected", "description"
%macro FORMAT 4
[section .rodata]
%%e db %3
%%n equ $ - %%e
__?SECT?__
    push text
    push %2
    CCALL %1, 2
    CHECK_EQ eax, %%n, %4
    push %%n
    push %%e
    push text
    call t_bytes_eq
    add  esp, 12
    CHECK_EQ eax, 1, %4
%endmacro

section .bss
    value   resd 1
    text    resb 16
    line    resb 8

section .text
    global _start

_start:
; ----------------------------------------------------------------- parse
    PARSE "0", ASM32_PARSE_OK, 0, "parse 0"
    PARSE "123", ASM32_PARSE_OK, 123, "parse 123"
    PARSE "+7", ASM32_PARSE_OK, 7, "parse +7"
    PARSE "-0", ASM32_PARSE_OK, 0, "parse -0"
    PARSE "2147483647", ASM32_PARSE_OK, 2147483647, "parse INT_MAX"
    PARSE "-2147483648", ASM32_PARSE_OK, 0x80000000, "parse INT_MIN"
    PARSE "000000000000042", ASM32_PARSE_OK, 42, "parse leading zeros"
    PARSE "2147483648", ASM32_PARSE_RANGE, UNTOUCHED, "parse INT_MAX + 1 is out of range"
    PARSE "-2147483649", ASM32_PARSE_RANGE, UNTOUCHED, "parse INT_MIN - 1 is out of range"
    PARSE "99999999999", ASM32_PARSE_RANGE, UNTOUCHED, "parse 11 digits is out of range"
    PARSE "", ASM32_PARSE_INVALID, UNTOUCHED, "parse empty text is invalid"
    PARSE "-", ASM32_PARSE_INVALID, UNTOUCHED, "parse a lone sign is invalid"
    PARSE "12a", ASM32_PARSE_INVALID, UNTOUCHED, "parse trailing junk is invalid"
    PARSE " 1", ASM32_PARSE_INVALID, UNTOUCHED, "parse leading space is invalid"

; ---------------------------------------------------------------- format
    FORMAT asm32_format_int32, 0, "0", "format_int32 0"
    FORMAT asm32_format_int32, -45, "-45", "format_int32 -45"
    FORMAT asm32_format_int32, 2147483647, "2147483647", "format_int32 INT_MAX"
    FORMAT asm32_format_int32, 0x80000000, "-2147483648", "format_int32 INT_MIN"
    FORMAT asm32_format_uint32, 0, "0", "format_uint32 0"
    FORMAT asm32_format_uint32, 0xFFFFFFFF, "4294967295", "format_uint32 UINT_MAX"

; ------------------------------------------------------------------- I/O
    push 1
    push text
    push -1
    CCALL asm32_write_all, 3
    CHECK_EQ eax, -EBADF, "write_all to a bad descriptor returns -EBADF"

    push 0
    push text
    push -1
    CCALL asm32_write_all, 3
    CHECK_EQ eax, 0, "write_all with len 0 writes nothing and returns 0"

    push 8
    push line
    CCALL asm32_read_line, 2
    CHECK_EQ eax, ASM32_RL_EOF, "read_line at end of input returns ASM32_RL_EOF"

    jmp  t_finish

section .note.GNU-stack noalloc noexec nowrite progbits
