; lib/x86_64/arith.asm - checked signed 64-bit arithmetic (AMD64 System V ABI).
;
; Same contracts as lib/x86/arith.asm, widened to 64 bits: each routine
; returns ASM64_OK, ASM64_E_OVERFLOW or ASM64_E_DIVZERO in EAX and writes its
; results only on success. add, sub and imul set OF on signed overflow; idiv
; would raise SIGFPE for a zero divisor or INT64_MIN / -1, so both are
; rejected before it runs.

default rel
%define ASM64_IMPLEMENTATION
%include "asm64.inc"

global asm64_add_i64
global asm64_sub_i64
global asm64_mul_i64
global asm64_div_i64

section .text

; int asm64_add_i64(int64_t a, int64_t b, int64_t *sum)
asm64_add_i64:
    mov  rax, rdi
    add  rax, rsi
    jo   overflow
    jmp  store_result

; int asm64_sub_i64(int64_t a, int64_t b, int64_t *diff)
asm64_sub_i64:
    mov  rax, rdi
    sub  rax, rsi
    jo   overflow
    jmp  store_result

; int asm64_mul_i64(int64_t a, int64_t b, int64_t *product)
asm64_mul_i64:
    mov  rax, rdi
    imul rax, rsi
    jo   overflow
    ; fall through

; Store RAX through the third argument (RDX) and return ASM64_OK.
store_result:
    mov  [rdx], rax
    xor  eax, eax
    ret

overflow:
    mov  eax, ASM64_E_OVERFLOW
    ret

; int asm64_div_i64(int64_t a, int64_t b, int64_t *quot, int64_t *rem)
; Truncates toward zero; the remainder has the sign of a. Either pointer may
; be 0 (NULL).
asm64_div_i64:
    test rsi, rsi
    jz   .divzero
    mov  r8, rdx                ; cqo below overwrites RDX
    cmp  rsi, -1
    jne  .divide
    mov  r9, 0x8000000000000000
    cmp  rdi, r9
    je   overflow
.divide:
    mov  rax, rdi
    cqo                         ; RDX:RAX = a sign-extended
    idiv rsi
    test r8, r8
    jz   .skip_quot
    mov  [r8], rax
.skip_quot:
    test rcx, rcx
    jz   .skip_rem
    mov  [rcx], rdx
.skip_rem:
    xor  eax, eax
    ret
.divzero:
    mov  eax, ASM64_E_DIVZERO
    ret

section .note.GNU-stack noalloc noexec nowrite progbits
