; Program: Interactive calculator, operands kept in registers
;
; Same behaviour as ../main.asm: reads two integers and an operator
; (+ - * /), one per line, and prints "Result = <value>" using checked
; signed 32-bit arithmetic.
;
; Register lifecycle (the lesson of this version):
; The first version stored the second operand in EBX and then made system
; calls, which take their arguments in EBX, ECX and EDX, so the operand was
; overwritten before it was used: 7 + 3 printed 7.
;
; Here the operands live in ESI and EDI. Every library routine follows the
; cdecl convention (include/asm32.inc), which guarantees that EBX, ESI, EDI and
; EBP survive a call, while EAX, ECX and EDX may not. Values that must
; survive a call therefore go in callee-saved registers.
;
; Exit status: 0 success; 1 invalid input; 2 overflow or division by zero;
; 3 read or write failure. Errors are reported on stderr.
;
; The operation is chosen by loading the address of a library routine into
; EBX and calling through the register (`call ebx`). Each routine returns a
; status in EAX and stores the result through its third argument.
;
; Build: make  (see docs/build-and-test.md; this program links libasm32.a)

%include "linux32.inc"
%include "asm32.inc"

%define OP_LINE_MAX 8

section .rodata
    prompt1     db "Enter first number: "
    p1_len      equ $ - prompt1
    prompt2     db "Enter second number: "
    p2_len      equ $ - prompt2
    prompt_op   db "Enter operator (+ - * /): "
    op_len      equ $ - prompt_op
    msg         db "Result = "
    msg_len     equ $ - msg

    err_op      db "error: invalid operator", 10
    err_op_len  equ $ - err_op

section .bss
    op      resb OP_LINE_MAX
    result  resd 1

section .text
    global _start

_start:

; ---- input a -> ESI ----
    push p1_len
    push prompt1
    call asm32_write_or_die
    add  esp, 8
    call asm32_read_int32_or_die
    mov  esi, eax               ; callee-saved: survives the calls below

; ---- input b -> EDI ----
    push p2_len
    push prompt2
    call asm32_write_or_die
    add  esp, 8
    call asm32_read_int32_or_die
    mov  edi, eax               ; callee-saved

; ---- input operator ----
    push op_len
    push prompt_op
    call asm32_write_or_die
    add  esp, 8
    push OP_LINE_MAX
    push op
    call asm32_read_line_or_die
    add  esp, 8
    cmp  eax, 1                 ; exactly one character
    jne  bad_operator
    mov  dl, [op]

; ---- operation: result = a (op) b ----
    cmp  dl, '+'
    je   add_op
    cmp  dl, '-'
    je   sub_op
    cmp  dl, '*'
    je   mul_op
    cmp  dl, '/'
    je   div_op
    jmp  bad_operator           ; never fall through into an operation

add_op:
    mov  ebx, asm32_add_i32
    jmp  call_op
sub_op:
    mov  ebx, asm32_sub_i32
    jmp  call_op
mul_op:
    mov  ebx, asm32_mul_i32

; int fn(int32_t a, int32_t b, int32_t *result), address in EBX
call_op:
    push result
    push edi                    ; b
    push esi                    ; a
    call ebx
    add  esp, 12
    jmp  check

div_op:
    push 0                      ; remainder pointer: NULL discards it
    push result
    push edi
    push esi
    call asm32_div_i32
    add  esp, 16

; EAX = status; asm32_check_arith_or_die exits on any failure
check:
    push eax
    call asm32_check_arith_or_die
    add  esp, 4

; ---- print result ----
    push dword [result]
    push msg_len
    push msg
    call asm32_print_int32_line
    add  esp, 12

    mov  eax, SYS_EXIT
    mov  ebx, ASM32_EXIT_OK
    int  0x80

; ---- errors (asm32_die does not return) ----
bad_operator:
    push ASM32_EXIT_INPUT
    push err_op_len
    push err_op
    call asm32_die

; Mark the stack non-executable. Without this note ld emits no PT_GNU_STACK
; header and the kernel maps the stack and data as executable.
section .note.GNU-stack noalloc noexec nowrite progbits
