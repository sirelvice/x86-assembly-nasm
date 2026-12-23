; Program: Compare Two Integers
;
; Description:
; Compares two signed integer values.
; - If equal -> prints "EQUAL"
; - If not equal -> prints which value is larger, then the difference
;   (larger - smaller)
;
; Concepts:
; - cmp instruction
; - signed conditional jumps (je, jg; jl is implied by falling through)
; - arithmetic (sub)
; - memory storage
;
; The difference of two 32-bit signed values can need 32 unsigned bits
; (2147483647 - (-2147483648) = 4294967295). `sub` computes it exactly
; modulo 2^32, so it is printed as an unsigned number.
;
; To try other values, edit A_VALUE / B_VALUE below or override them when
; assembling (nasm ... -DA_VALUE=20 -DB_VALUE=12).
;
; Build: make  (see docs/build-and-test.md; this program links libasm32.a)
;
; Run:
;   build/programs/control-flow/compare-integers/main

%include "asm32.inc"

%ifndef A_VALUE
%define A_VALUE 12
%endif
%ifndef B_VALUE
%define B_VALUE 20
%endif

section .data
    a dd A_VALUE
    b dd B_VALUE

    equal_msg db "EQUAL", 10
    equal_len equ $ - equal_msg

    a_larger_msg db "A is larger", 10
    a_larger_len equ $ - a_larger_msg

    b_larger_msg db "B is larger", 10
    b_larger_len equ $ - b_larger_msg

    diff_label db "Difference = "
    diff_label_len equ $ - diff_label

section .bss
    diff resd 1

section .text
    global _start

_start:
    mov eax, [a]
    mov ebx, [b]

    cmp eax, ebx
    je  equal_case
    jg  a_larger
    ; otherwise a < b: fall through

b_larger:
    mov eax, [b]
    sub eax, [a]
    mov [diff], eax

    mov eax, 4
    mov ebx, 1
    mov ecx, b_larger_msg
    mov edx, b_larger_len
    int 0x80
    jmp print_difference

a_larger:
    mov eax, [a]
    sub eax, [b]
    mov [diff], eax

    mov eax, 4
    mov ebx, 1
    mov ecx, a_larger_msg
    mov edx, a_larger_len
    int 0x80

print_difference:
    push dword [diff]
    push diff_label_len
    push diff_label
    call asm32_print_uint32_line      ; lib/x86/runtime.asm
    add esp, 12
    jmp exit_program

equal_case:
    mov eax, 4
    mov ebx, 1
    mov ecx, equal_msg
    mov edx, equal_len
    int 0x80

exit_program:
    mov eax, 1
    xor ebx, ebx
    int 0x80

; Mark the stack non-executable. Without this note ld emits no PT_GNU_STACK
; header and the kernel maps the stack and data as executable.
section .note.GNU-stack noalloc noexec nowrite progbits
