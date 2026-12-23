; Program: Convert an input line to a signed 32-bit integer
;
; Reads one line, converts it with asm32_parse_int32 and prints the value back
; using asm32_format_int32 (via asm32_print_int32_line).
;
; Accepted input: an optional '+' or '-' followed by one or more digits,
; nothing else, with a value in -2147483648 .. 2147483647.
;
; Concepts:
; - ASCII to integer: value = value * 10 + (character - '0'), for each digit
; - validation: every character must be a digit, so 'a' - '0' = 49 is never
;   silently added as a "digit"
; - overflow: the running value is checked after every digit, so input such
;   as 4294967295 is rejected instead of wrapping around to -1
; - parsing only the bytes of the line, never past its end
;
; See lib/x86/int32.asm for the conversion routines.
;
; Exit status: 0 success; 1 invalid number, value out of range, no input or
; line too long; 3 read or write failure.
;
; Build: make  (see docs/build-and-test.md; this program links libasm32.a)

%include "linux32.inc"
%include "asm32.inc"

section .rodata
    prompt      db "Enter a number: "
    prompt_len  equ $ - prompt
    label       db "Parsed = "
    label_len   equ $ - label

section .text
    global _start

_start:
    push prompt_len
    push prompt
    call asm32_write_or_die
    add  esp, 8

    ; read and convert one line; exits with an error message on bad input
    call asm32_read_int32_or_die

    ; print "Parsed = <value>\n"
    push eax
    push label_len
    push label
    call asm32_print_int32_line
    add  esp, 12

    mov  eax, SYS_EXIT
    mov  ebx, ASM32_EXIT_OK
    int  0x80

; Mark the stack non-executable. Without this note ld emits no PT_GNU_STACK
; header and the kernel maps the stack and data as executable.
section .note.GNU-stack noalloc noexec nowrite progbits
