; Program: Mini calculator with fixed operands (add, sub, mul, div)
;
; Computes a (op) b for values assembled into the program and prints
; "Result = <value>". This is the original non-interactive calculator; to try
; other values, edit the defaults below or override them when assembling:
;
;   nasm -f elf32 -I include/ -DA_VALUE=7 -DB_VALUE=-2 "-DOP_VALUE='/'" ...
;
; Arithmetic is signed 32-bit and checked: overflow (jo) and division by zero
; or INT_MIN / -1 are errors, not wrapped values or crashes. The result is
; printed as a signed number, so 4 - 20 prints -16, not 4294967280.
;
; Exit status: 0 success; 1 invalid operator; 2 overflow or division by
; zero. Errors are reported on stderr.
;
; Build: make  (see docs/build-and-test.md; this program links lib/x86)

%include "linux32.inc"
%include "lib.inc"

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
    err_div0    db "error: division by zero", 10
    err_div0_len equ $ - err_div0
    err_ovf     db "error: arithmetic overflow", 10
    err_ovf_len equ $ - err_ovf

section .text
    global _start

_start:
    mov  eax, [a]
    mov  ebx, [b]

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

do_add:
    add  eax, ebx
    jo   overflow
    jmp  print_result

do_sub:
    sub  eax, ebx
    jo   overflow
    jmp  print_result

do_mul:
    imul eax, ebx
    jo   overflow
    jmp  print_result

do_div:
    test ebx, ebx
    jz   division_by_zero
    cmp  ebx, -1
    jne  .divide
    cmp  eax, 0x80000000        ; INT_MIN / -1 overflows
    je   overflow
.divide:
    cdq
    idiv ebx

; ===== PRINT RESULT (signed) =====
print_result:
    push eax
    push msg_len
    push msg
    call print_int32_line
    add  esp, 12

    mov  eax, SYS_EXIT
    mov  ebx, EXIT_OK
    int  0x80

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
