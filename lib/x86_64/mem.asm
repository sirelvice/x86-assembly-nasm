; lib/x86_64/mem.asm - memory block routines (AMD64 System V ABI).
;
; Same contracts as lib/x86/mem.asm: a count of zero touches no memory and
; bytes are compared as unsigned values. Arguments arrive in registers, and
; RSI and RDI are caller-saved here, so no register needs saving.

default rel
%define ASM64_IMPLEMENTATION
%include "asm64.inc"

global asm64_memcpy
global asm64_memmove
global asm64_memset
global asm64_memcmp

section .text

; void *asm64_memcpy(void *dst, const void *src, size_t n)
; The regions must not overlap.
asm64_memcpy:
    mov  rax, rdi
    mov  rcx, rdx
    rep  movsb
    ret

; void *asm64_memmove(void *dst, const void *src, size_t n)
; The regions may overlap. When dst lies inside (src, src + n) the copy runs
; from the last byte to the first.
asm64_memmove:
    mov  rax, rdi
    mov  rcx, rdx
    mov  r8, rdi
    sub  r8, rsi                ; dst - src, as unsigned
    cmp  r8, rcx
    jae  .forward
    lea  rsi, [rsi+rcx-1]
    lea  rdi, [rdi+rcx-1]
    std
    rep  movsb
    cld                         ; DF must be clear on return
    ret
.forward:
    rep  movsb
    ret

; void *asm64_memset(void *dst, int c, size_t n)
; Stores the low byte of c.
asm64_memset:
    mov  r8, rdi
    mov  eax, esi
    mov  rcx, rdx
    rep  stosb
    mov  rax, r8
    ret

; int asm64_memcmp(const void *a, const void *b, size_t n)
; Returns 0 or a[i] - b[i] at the first difference (sign-extended to RAX).
asm64_memcmp:
    xchg rsi, rdi               ; cmpsb computes [rsi] - [rdi]: RSI = a
    mov  rcx, rdx
    xor  eax, eax
    test rcx, rcx
    jz   .return
    repe cmpsb
    je   .return
    movzx eax, byte [rsi-1]
    movzx ecx, byte [rdi-1]
    sub  eax, ecx
    cdqe
.return:
    ret

section .note.GNU-stack noalloc noexec nowrite progbits
