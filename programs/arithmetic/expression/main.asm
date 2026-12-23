; Program: Arithmetic Expression
;
; Computes:
;   A = B + C - (E * D)
; and prints the computed value of A.
;
; Concepts:
; - mov, add, sub, imul
; - register usage
; - order of operations
; - signed overflow: after add, sub and imul the overflow flag (OF) is set
;   when the true result does not fit in 32 bits; `jo` reports it
;
; To try other values, edit the defaults below or override them when
; assembling (nasm ... -DB_VALUE=10 -DC_VALUE=7 -DD_VALUE=2 -DE_VALUE=4).
;
; Exit status: 0 success; 2 arithmetic overflow (reported on stderr).
;
; Build: make  (see docs/build-and-test.md; this program links libasm32.a)

%include "asm32.inc"

%ifndef B_VALUE
%define B_VALUE 5
%endif
%ifndef C_VALUE
%define C_VALUE 3
%endif
%ifndef D_VALUE
%define D_VALUE 2
%endif
%ifndef E_VALUE
%define E_VALUE 4
%endif

section .data
    B dd B_VALUE
    C dd C_VALUE
    D dd D_VALUE
    E dd E_VALUE

    result dd 0

    msg db "Result = "
    len equ $ - msg

    err_ovf     db "error: arithmetic overflow", 10
    err_ovf_len equ $ - err_ovf

section .text
    global _start

_start:
    ; eax = B
    mov eax, [B]

    ; eax = B + C
    add eax, [C]
    jo  overflow

    ; ebx = E
    mov ebx, [E]

    ; ebx = E * D
    imul ebx, [D]
    jo  overflow

    ; eax = (B + C) - (E * D)
    sub eax, ebx
    jo  overflow

    ; store result
    mov [result], eax

    ; print "Result = <A>" from the stored value
    push dword [result]
    push len
    push msg
    call asm32_print_int32_line
    add esp, 12

    ; exit
    mov eax, 1
    xor ebx, ebx
    int 0x80

overflow:
    push ASM32_EXIT_ARITH
    push err_ovf_len
    push err_ovf
    call asm32_die                    ; does not return

; Mark the stack non-executable. Without this note ld emits no PT_GNU_STACK
; header and the kernel maps the stack and data as executable.
section .note.GNU-stack noalloc noexec nowrite progbits
