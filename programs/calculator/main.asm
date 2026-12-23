; Program: Interactive calculator (signed 32-bit, checked arithmetic)
;
; Reads two integers and an operator (+ - * /), one per line, and prints
; "Result = <value>".
;
; Arithmetic is signed 32-bit and every operation is checked:
; - add, sub, imul set the overflow flag (OF) when the true result does not
;   fit in 32 bits; `jo` turns that into an error instead of a wrapped value
; - idiv raises a divide error (SIGFPE) for a zero divisor and for
;   INT_MIN / -1 (the quotient 2147483648 does not fit), so both cases are
;   rejected before idiv runs
; - the quotient is truncated toward zero; the remainder is discarded
;
; Register note: `cdq` sign-extends EAX into EDX, overwriting EDX. The
; divisor therefore must not be in EDX; it is in EBX here.
;
; Operands are stored in memory (a_val, b_val) as they are read and loaded
; into registers only after all input is done, so no system call or library
; call can clobber them. interactive/main.asm shows the register-based
; alternative.
;
; Exit status: 0 success; 1 invalid number, number out of range, invalid
; operator, line too long or missing input; 2 overflow or division by zero;
; 3 read or write failure. Errors are reported on stderr.
;
; Build: make  (see docs/build-and-test.md; this program links lib/x86)

%include "linux32.inc"
%include "lib.inc"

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
    err_div0        db "error: division by zero", 10
    err_div0_len    equ $ - err_div0
    err_ovf         db "error: arithmetic overflow", 10
    err_ovf_len     equ $ - err_ovf

section .bss
    a_val    resd 1
    b_val    resd 1
    op_line  resb OP_LINE_MAX

section .text
    global _start

_start:

; ===== FIRST NUMBER =====
    push p1_len
    push prompt1
    call write_or_die
    add  esp, 8
    call read_int32_or_die      ; exits with a message on invalid input
    mov  [a_val], eax

; ===== SECOND NUMBER =====
    push p2_len
    push prompt2
    call write_or_die
    add  esp, 8
    call read_int32_or_die
    mov  [b_val], eax

; ===== OPERATOR =====
    push op_len
    push prompt_op
    call write_or_die
    add  esp, 8
    push OP_LINE_MAX
    push op_line
    call read_line_or_die       ; EAX = line length
    add  esp, 8
    cmp  eax, 1                 ; the line must be exactly one character
    jne  bad_operator

; ===== ALL INPUT DONE: load values =====
    mov  cl,  [op_line]         ; operator character
    mov  eax, [a_val]           ; a
    mov  ebx, [b_val]           ; b

; ===== DISPATCH =====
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
    imul eax, ebx               ; two-operand imul sets OF on truncation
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
    cdq                         ; EDX:EAX = sign-extended a (overwrites EDX)
    idiv ebx                    ; EAX = quotient, EDX = remainder

; ===== PRINT RESULT =====
; On entry: EAX = result
print_result:
    push eax
    push msg_len
    push msg
    call print_int32_line
    add  esp, 12

    mov  eax, SYS_EXIT
    mov  ebx, EXIT_OK
    int  0x80

; ===== ERRORS (die does not return) =====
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
