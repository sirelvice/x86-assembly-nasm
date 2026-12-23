; Program: Interactive calculator (signed 32-bit, checked arithmetic)
;
; Reads two integers and an operator (+ - * /), one per line, and prints
; "Result = <value>".
;
; The arithmetic is done by the checked library routines asm32_add_i32,
; asm32_sub_i32, asm32_mul_i32 and asm32_div_i32 (lib/x86/arith.asm). Each
; returns a status in EAX and stores the result through a pointer only on
; success; asm32_check_arith_or_die turns a failure status into an error
; message and exit status 2. Division truncates toward zero and the
; remainder is discarded (a NULL remainder pointer).
;
; Operands are stored in memory (a_val, b_val) as they are read, so no system
; call or library call can clobber them. interactive/main.asm keeps them in
; callee-saved registers instead.
;
; Exit status: 0 success; 1 invalid number, number out of range, invalid
; operator, line too long or missing input; 2 overflow or division by zero;
; 3 read or write failure. Errors are reported on stderr.
;
; Build: make  (see docs/build-and-test.md; this program links libasm32.a)

%include "linux32.inc"
%include "asm32.inc"

%define OP_LINE_MAX 8

section .rodata
    prompt1         db "Enter first number: "
    p1_len          equ $ - prompt1
    prompt2         db "Enter second number: "
    p2_len          equ $ - prompt2
    prompt_op       db "Enter operator (+ - * /): "
    op_len          equ $ - prompt_op
    msg             db "Result = "
    msg_len         equ $ - msg

    err_op          db "error: invalid operator", 10
    err_op_len      equ $ - err_op

section .bss
    a_val    resd 1
    b_val    resd 1
    result   resd 1
    op_line  resb OP_LINE_MAX

section .text
    global _start

_start:

; ===== FIRST NUMBER =====
    push p1_len
    push prompt1
    call asm32_write_or_die
    add  esp, 8
    call asm32_read_int32_or_die      ; exits with a message on invalid input
    mov  [a_val], eax

; ===== SECOND NUMBER =====
    push p2_len
    push prompt2
    call asm32_write_or_die
    add  esp, 8
    call asm32_read_int32_or_die
    mov  [b_val], eax

; ===== OPERATOR =====
    push op_len
    push prompt_op
    call asm32_write_or_die
    add  esp, 8
    push OP_LINE_MAX
    push op_line
    call asm32_read_line_or_die       ; EAX = line length
    add  esp, 8
    cmp  eax, 1                 ; the line must be exactly one character
    jne  bad_operator

; ===== DISPATCH =====
; Each routine takes (a, b, &result); asm32_div_i32 also takes a remainder
; pointer, passed as 0 to discard it. Arguments are pushed right to left
; and removed by the caller after the call.
    mov  al, [op_line]
    cmp  al, '+'
    je   do_add
    cmp  al, '-'
    je   do_sub
    cmp  al, '*'
    je   do_mul
    cmp  al, '/'
    je   do_div
    jmp  bad_operator

do_add:
    push result
    push dword [b_val]
    push dword [a_val]
    call asm32_add_i32
    add  esp, 12
    jmp  check

do_sub:
    push result
    push dword [b_val]
    push dword [a_val]
    call asm32_sub_i32
    add  esp, 12
    jmp  check

do_mul:
    push result
    push dword [b_val]
    push dword [a_val]
    call asm32_mul_i32
    add  esp, 12
    jmp  check

do_div:
    push 0                      ; no remainder wanted
    push result
    push dword [b_val]
    push dword [a_val]
    call asm32_div_i32
    add  esp, 16

; EAX = status from the arithmetic routine; exits on failure.
check:
    push eax
    call asm32_check_arith_or_die
    add  esp, 4

; ===== PRINT RESULT =====
    push dword [result]
    push msg_len
    push msg
    call asm32_print_int32_line
    add  esp, 12

    mov  eax, SYS_EXIT
    mov  ebx, ASM32_EXIT_OK
    int  0x80

; ===== ERRORS (asm32_die does not return) =====
bad_operator:
    push ASM32_EXIT_INPUT
    push err_op_len
    push err_op
    call asm32_die

; Mark the stack non-executable. Without this note ld emits no PT_GNU_STACK
; header and the kernel maps the stack and data as executable.
section .note.GNU-stack noalloc noexec nowrite progbits
