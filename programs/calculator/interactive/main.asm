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
; cdecl convention (include/lib.inc), which guarantees that EBX, ESI, EDI and
; EBP survive a call, while EAX, ECX and EDX may not. Values that must
; survive a call therefore go in callee-saved registers.
;
; Exit status: 0 success; 1 invalid input; 2 overflow or division by zero;
; 3 read or write failure. Errors are reported on stderr.
;
; Build: make  (see docs/build-and-test.md; this program links lib/x86)

%include "linux32.inc"
%include "lib.inc"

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
    err_div0    db "error: division by zero", 10
    err_div0_len equ $ - err_div0
    err_ovf     db "error: arithmetic overflow", 10
    err_ovf_len equ $ - err_ovf

section .bss
    op   resb OP_LINE_MAX

section .text
    global _start

_start:

; ---- input a -> ESI ----
    push p1_len
    push prompt1
    call write_or_die
    add  esp, 8
    call read_int32_or_die
    mov  esi, eax               ; callee-saved: survives the calls below

; ---- input b -> EDI ----
    push p2_len
    push prompt2
    call write_or_die
    add  esp, 8
    call read_int32_or_die
    mov  edi, eax               ; callee-saved

; ---- input operator ----
    push op_len
    push prompt_op
    call write_or_die
    add  esp, 8
    push OP_LINE_MAX
    push op
    call read_line_or_die
    add  esp, 8
    cmp  eax, 1                 ; exactly one character
    jne  bad_operator
    mov  dl, [op]

; ---- operation: EAX = a (op) b ----
    mov  eax, esi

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
    add  eax, edi
    jo   overflow
    jmp  print

sub_op:
    sub  eax, edi
    jo   overflow
    jmp  print

mul_op:
    imul eax, edi
    jo   overflow
    jmp  print

div_op:
    test edi, edi
    jz   division_by_zero
    cmp  edi, -1
    jne  .divide
    cmp  eax, 0x80000000        ; INT_MIN / -1 overflows
    je   overflow
.divide:
    cdq                         ; overwrites EDX; the divisor is in EDI
    idiv edi

; ---- print result ----
print:
    push eax
    push msg_len
    push msg
    call print_int32_line
    add  esp, 12

    mov  eax, SYS_EXIT
    mov  ebx, EXIT_OK
    int  0x80

; ---- errors (die does not return) ----
bad_operator:
    push EXIT_INPUT
    push err_op_len
    push err_op
    call die

division_by_zero:
    push EXIT_ARITH
    push err_div0_len
    push err_div0
    call die

overflow:
    push EXIT_ARITH
    push err_ovf_len
    push err_ovf
    call die

; Mark the stack non-executable. Without this note ld emits no PT_GNU_STACK
; header and the kernel maps the stack and data as executable.
section .note.GNU-stack noalloc noexec nowrite progbits
