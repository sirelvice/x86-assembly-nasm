; tests/lib64/test_arith.asm - asm64_add_i64, asm64_sub_i64, asm64_mul_i64, asm64_div_i64

%include "harness.inc"

%define MAX 0x7FFFFFFFFFFFFFFF
%define MIN 0x8000000000000000
%define UNTOUCHED 0x5A5A5A5A5A5A5A5A

; OP3 fn, a, b, status, result, "description"
%macro OP3 6
    mov  rax, UNTOUCHED
    mov  [result], rax
    mov  rdi, %2
    mov  rsi, %3
    lea  rdx, [result]
    CCALL %1
    CHECK_EQ rax, %4, %6
    CHECK_EQ qword [result], %5, %6
%endmacro

; DIV a, b, status, quotient, remainder, "description"
%macro DIV 6
    mov  rax, UNTOUCHED
    mov  [quot], rax
    mov  [rem], rax
    mov  rdi, %1
    mov  rsi, %2
    lea  rdx, [quot]
    lea  rcx, [rem]
    CCALL asm64_div_i64
    CHECK_EQ rax, %3, %6
    CHECK_EQ qword [quot], %4, %6
    CHECK_EQ qword [rem], %5, %6
%endmacro

section .bss
    result  resq 1
    quot    resq 1
    rem     resq 1

section .text
    global _start

_start:
    OP3 asm64_add_i64, 2, 3, ASM64_OK, 5, "add 2 + 3"
    OP3 asm64_add_i64, -5, 5, ASM64_OK, 0, "add -5 + 5"
    OP3 asm64_add_i64, MAX, MIN, ASM64_OK, -1, "add MAX + MIN"
    OP3 asm64_add_i64, MAX - 1, 1, ASM64_OK, MAX, "add reaches INT64_MAX"
    OP3 asm64_add_i64, MIN + 1, -1, ASM64_OK, MIN, "add reaches INT64_MIN"
    OP3 asm64_add_i64, 0x7FFFFFFF, 1, ASM64_OK, 0x80000000, "add carries past 32 bits"
    OP3 asm64_add_i64, MAX, 1, ASM64_E_OVERFLOW, UNTOUCHED, "add MAX + 1 overflows"
    OP3 asm64_add_i64, MIN, -1, ASM64_E_OVERFLOW, UNTOUCHED, "add MIN + -1 overflows"
    OP3 asm64_add_i64, MAX, MAX, ASM64_E_OVERFLOW, UNTOUCHED, "add MAX + MAX overflows"

    OP3 asm64_sub_i64, 5, 7, ASM64_OK, -2, "sub 5 - 7"
    OP3 asm64_sub_i64, -1, MIN, ASM64_OK, MAX, "sub -1 - MIN"
    OP3 asm64_sub_i64, MIN, 1, ASM64_E_OVERFLOW, UNTOUCHED, "sub MIN - 1 overflows"
    OP3 asm64_sub_i64, MAX, -1, ASM64_E_OVERFLOW, UNTOUCHED, "sub MAX - -1 overflows"
    OP3 asm64_sub_i64, 0, MIN, ASM64_E_OVERFLOW, UNTOUCHED, "sub 0 - MIN overflows"

    OP3 asm64_mul_i64, 6, 7, ASM64_OK, 42, "mul 6 * 7"
    OP3 asm64_mul_i64, -6, 7, ASM64_OK, -42, "mul -6 * 7"
    OP3 asm64_mul_i64, -6, -7, ASM64_OK, 42, "mul -6 * -7"
    OP3 asm64_mul_i64, 0, MIN, ASM64_OK, 0, "mul 0 * MIN"
    OP3 asm64_mul_i64, MIN, 1, ASM64_OK, MIN, "mul MIN * 1"
    OP3 asm64_mul_i64, 65536, 65536, ASM64_OK, 0x100000000, "mul past 32 bits"
    OP3 asm64_mul_i64, 3037000499, 3037000499, ASM64_OK, 9223372030926249001, "mul 3037000499 squared"
    OP3 asm64_mul_i64, 3037000500, 3037000500, ASM64_E_OVERFLOW, UNTOUCHED, "mul 3037000500 squared overflows"
    OP3 asm64_mul_i64, 0x100000000, 0x100000000, ASM64_E_OVERFLOW, UNTOUCHED, "mul 2^32 * 2^32 overflows (low bits 0)"
    OP3 asm64_mul_i64, MIN, -1, ASM64_E_OVERFLOW, UNTOUCHED, "mul MIN * -1 overflows"

    DIV 7, 2, ASM64_OK, 3, 1, "div 7 / 2"
    DIV -7, 2, ASM64_OK, -3, -1, "div -7 / 2 truncates toward zero"
    DIV 7, -2, ASM64_OK, -3, 1, "div 7 / -2"
    DIV -7, -2, ASM64_OK, 3, -1, "div -7 / -2"
    DIV 0, 5, ASM64_OK, 0, 0, "div 0 / 5"
    DIV MIN, 1, ASM64_OK, MIN, 0, "div MIN / 1"
    DIV MIN, 2, ASM64_OK, -4611686018427387904, 0, "div MIN / 2"
    DIV MAX, -1, ASM64_OK, -MAX, 0, "div MAX / -1"
    DIV 0x100000000, 3, ASM64_OK, 1431655765, 1, "div a 64-bit dividend"
    DIV 5, 0, ASM64_E_DIVZERO, UNTOUCHED, UNTOUCHED, "div by zero is reported"
    DIV MIN, -1, ASM64_E_OVERFLOW, UNTOUCHED, UNTOUCHED, "div MIN / -1 overflows"

    mov  rax, UNTOUCHED
    mov  [rem], rax
    mov  edi, 23
    mov  esi, 4
    xor  edx, edx
    lea  rcx, [rem]
    CCALL asm64_div_i64
    CHECK_EQ rax, ASM64_OK, "div with a NULL quotient pointer"
    CHECK_EQ qword [rem], 3, "div with a NULL quotient pointer stores the remainder"

    mov  rax, UNTOUCHED
    mov  [quot], rax
    mov  edi, 23
    mov  esi, 4
    lea  rdx, [quot]
    xor  ecx, ecx
    CCALL asm64_div_i64
    CHECK_EQ rax, ASM64_OK, "div with a NULL remainder pointer"
    CHECK_EQ qword [quot], 5, "div with a NULL remainder pointer stores the quotient"

    jmp  t_finish

section .note.GNU-stack noalloc noexec nowrite progbits
