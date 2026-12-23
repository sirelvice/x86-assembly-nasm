; Program: Mini calculator with fixed operands (add, sub, mul, div)
;
; Computes a (op) b for values assembled into the program and prints
; "Result = <value>". This is the original non-interactive calculator; to try
; other values, edit the defaults below or override them when assembling:
;
;   nasm -f elf32 -I include/ -DA_VALUE=7 -DB_VALUE=-2 "-DOP_VALUE='/'" ...
;
; Arithmetic is signed 32-bit and checked by the library routines
; asm32_add_i32, asm32_sub_i32, asm32_mul_i32 and asm32_div_i32: overflow,
; division by zero and INT_MIN / -1 are errors, not wrapped values or
; crashes. The result is printed as a signed number, so 4 - 20 prints -16,
; not 4294967280.
;
; Exit status: 0 success; 1 invalid operator; 2 overflow or division by
; zero. Errors are reported on stderr.
;
; Build: make  (see docs/build-and-test.md; this program links libasm32.a)

%include "linux32.inc"
%include "asm32.inc"

%ifndef A_VALUE
%define A_VALUE 20
%endif
%ifndef B_VALUE
%define B_VALUE 4
%endif
%ifndef OP_VALUE
%define OP_VALUE '+'            ; one of: '+' '-' '*' '/'
%endif

section .data
    a       dd A_VALUE
    b       dd B_VALUE
    op      db OP_VALUE

section .rodata
    msg         db "Result = "
    msg_len     equ $ - msg
    err_op      db "error: invalid operator", 10
    err_op_len  equ $ - err_op

section .bss
    result      resd 1

section .text
    global _start

_start:
    mov  cl, [op]
    cmp  cl, '+'
    je   do_add
    cmp  cl, '-'
    je   do_sub
    cmp  cl, '*'
    je   do_mul
    cmp  cl, '/'
    je   do_div
    jmp  bad_operator

; Each routine takes (a, b, &result) and returns a status in EAX.
do_add:
    push result
    push dword [b]
    push dword [a]
    call asm32_add_i32
    add  esp, 12
    jmp  check

do_sub:
    push result
    push dword [b]
    push dword [a]
    call asm32_sub_i32
    add  esp, 12
    jmp  check

do_mul:
    push result
    push dword [b]
    push dword [a]
    call asm32_mul_i32
    add  esp, 12
    jmp  check

do_div:
    push 0                      ; remainder not wanted
    push result
    push dword [b]
    push dword [a]
    call asm32_div_i32
    add  esp, 16

check:
    push eax
    call asm32_check_arith_or_die   ; exits with status 2 on failure
    add  esp, 4

; ===== PRINT RESULT (signed) =====
    push dword [result]
    push msg_len
    push msg
    call asm32_print_int32_line
    add  esp, 12

    mov  eax, SYS_EXIT
    mov  ebx, ASM32_EXIT_OK
    int  0x80

bad_operator:
    push ASM32_EXIT_INPUT
    push err_op_len
    push err_op
    call asm32_die

; Mark the stack non-executable. Without this note ld emits no PT_GNU_STACK
; header and the kernel maps the stack and data as executable.
section .note.GNU-stack noalloc noexec nowrite progbits
