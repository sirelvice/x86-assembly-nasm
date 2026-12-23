; tests/lib/test_arith.asm - asm32_add_i32, asm32_sub_i32, asm32_mul_i32, asm32_div_i32

%include "harness.inc"

%define INT_MAX 0x7FFFFFFF
%define INT_MIN 0x80000000
%define UNTOUCHED 0x5A5A5A5A    ; preset in outputs that must not be written

; OP3 fn, a, b, expected_status, expected_result, "description"
; Calls fn(a, b, &result) and checks the status and *result. When the status is
; not ASM32_OK, pass UNTOUCHED as the expected result.
%macro OP3 6
    mov  dword [result], UNTOUCHED
    push result
    push %3
    push %2
    CCALL %1, 3
    CHECK_EQ eax, %4, %6
    CHECK_EQ dword [result], %5, %6
%endmacro

; DIV a, b, expected_status, quotient, remainder, "description"
%macro DIV 6
    mov  dword [quot], UNTOUCHED
    mov  dword [rem], UNTOUCHED
    push rem
    push quot
    push %2
    push %1
    CCALL asm32_div_i32, 4
    CHECK_EQ eax, %3, %6
    CHECK_EQ dword [quot], %4, %6
    CHECK_EQ dword [rem], %5, %6
%endmacro

section .bss
    result  resd 1
    quot    resd 1
    rem     resd 1

section .text
    global _start

_start:
; ------------------------------------------------------------------- add
    OP3 asm32_add_i32, 2, 3, ASM32_OK, 5, "add 2 + 3"
    OP3 asm32_add_i32, -5, 5, ASM32_OK, 0, "add -5 + 5"
    OP3 asm32_add_i32, INT_MAX, INT_MIN, ASM32_OK, -1, "add INT_MAX + INT_MIN"
    OP3 asm32_add_i32, INT_MAX - 1, 1, ASM32_OK, INT_MAX, "add reaches INT_MAX"
    OP3 asm32_add_i32, INT_MIN + 1, -1, ASM32_OK, INT_MIN, "add reaches INT_MIN"
    OP3 asm32_add_i32, INT_MAX, 1, ASM32_E_OVERFLOW, UNTOUCHED, "add INT_MAX + 1 overflows"
    OP3 asm32_add_i32, INT_MIN, -1, ASM32_E_OVERFLOW, UNTOUCHED, "add INT_MIN + -1 overflows"
    OP3 asm32_add_i32, INT_MAX, INT_MAX, ASM32_E_OVERFLOW, UNTOUCHED, "add INT_MAX + INT_MAX overflows"

; ------------------------------------------------------------------- sub
    OP3 asm32_sub_i32, 5, 7, ASM32_OK, -2, "sub 5 - 7"
    OP3 asm32_sub_i32, -1, INT_MIN, ASM32_OK, INT_MAX, "sub -1 - INT_MIN"
    OP3 asm32_sub_i32, INT_MIN, 1, ASM32_E_OVERFLOW, UNTOUCHED, "sub INT_MIN - 1 overflows"
    OP3 asm32_sub_i32, INT_MAX, -1, ASM32_E_OVERFLOW, UNTOUCHED, "sub INT_MAX - -1 overflows"
    OP3 asm32_sub_i32, 0, INT_MIN, ASM32_E_OVERFLOW, UNTOUCHED, "sub 0 - INT_MIN overflows"

; ------------------------------------------------------------------- mul
    OP3 asm32_mul_i32, 6, 7, ASM32_OK, 42, "mul 6 * 7"
    OP3 asm32_mul_i32, -6, 7, ASM32_OK, -42, "mul -6 * 7"
    OP3 asm32_mul_i32, -6, -7, ASM32_OK, 42, "mul -6 * -7"
    OP3 asm32_mul_i32, 0, INT_MIN, ASM32_OK, 0, "mul 0 * INT_MIN"
    OP3 asm32_mul_i32, INT_MIN, 1, ASM32_OK, INT_MIN, "mul INT_MIN * 1"
    OP3 asm32_mul_i32, 46340, 46340, ASM32_OK, 2147395600, "mul 46340 * 46340"
    OP3 asm32_mul_i32, 46341, 46341, ASM32_E_OVERFLOW, UNTOUCHED, "mul 46341 * 46341 overflows"
    OP3 asm32_mul_i32, 65536, 65536, ASM32_E_OVERFLOW, UNTOUCHED, "mul 65536 * 65536 overflows (low bits 0)"
    OP3 asm32_mul_i32, INT_MIN, -1, ASM32_E_OVERFLOW, UNTOUCHED, "mul INT_MIN * -1 overflows"

; ------------------------------------------------------------------- div
    DIV 7, 2, ASM32_OK, 3, 1, "div 7 / 2"
    DIV -7, 2, ASM32_OK, -3, -1, "div -7 / 2 truncates toward zero"
    DIV 7, -2, ASM32_OK, -3, 1, "div 7 / -2"
    DIV -7, -2, ASM32_OK, 3, -1, "div -7 / -2"
    DIV 0, 5, ASM32_OK, 0, 0, "div 0 / 5"
    DIV INT_MIN, 1, ASM32_OK, INT_MIN, 0, "div INT_MIN / 1"
    DIV INT_MIN, 2, ASM32_OK, -1073741824, 0, "div INT_MIN / 2"
    DIV INT_MAX, -1, ASM32_OK, -INT_MAX, 0, "div INT_MAX / -1"
    DIV 5, 0, ASM32_E_DIVZERO, UNTOUCHED, UNTOUCHED, "div by zero is reported"
    DIV 0, 0, ASM32_E_DIVZERO, UNTOUCHED, UNTOUCHED, "div 0 / 0 is reported"
    DIV INT_MIN, -1, ASM32_E_OVERFLOW, UNTOUCHED, UNTOUCHED, "div INT_MIN / -1 overflows"

    ; NULL quotient pointer: only the remainder is stored
    mov  dword [rem], UNTOUCHED
    push rem
    push 0
    push 4
    push 23
    CCALL asm32_div_i32, 4
    CHECK_EQ eax, ASM32_OK, "div with a NULL quotient pointer"
    CHECK_EQ dword [rem], 3, "div with a NULL quotient pointer stores the remainder"

    ; NULL remainder pointer: only the quotient is stored
    mov  dword [quot], UNTOUCHED
    push 0
    push quot
    push 4
    push 23
    CCALL asm32_div_i32, 4
    CHECK_EQ eax, ASM32_OK, "div with a NULL remainder pointer"
    CHECK_EQ dword [quot], 5, "div with a NULL remainder pointer stores the quotient"

    jmp  t_finish

section .note.GNU-stack noalloc noexec nowrite progbits
