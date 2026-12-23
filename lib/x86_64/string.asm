; lib/x86_64/string.asm - string and byte search routines (AMD64 System V ABI).
;
; Same contracts as lib/x86/string.asm, plus asm64_memchr. Bytes are compared
; as unsigned values and nothing is read past a terminating NUL (or past n
; bytes for asm64_strncmp and asm64_memchr). int results are sign-extended
; into RAX.

default rel
%define ASM64_IMPLEMENTATION
%include "asm64.inc"

global asm64_strlen
global asm64_strcmp
global asm64_strncmp
global asm64_strchr
global asm64_memchr

section .text

; size_t asm64_strlen(const char *s)
asm64_strlen:
    xor  eax, eax
    mov  rcx, -1
    repne scasb
    not  rcx                    ; bytes scanned, including the NUL
    lea  rax, [rcx-1]
    ret

; int asm64_strcmp(const char *a, const char *b)
asm64_strcmp:
.next:
    movzx eax, byte [rdi]
    movzx edx, byte [rsi]
    sub  eax, edx
    jnz  .return
    test edx, edx
    jz   .return
    inc  rdi
    inc  rsi
    jmp  .next
.return:
    cdqe
    ret

; int asm64_strncmp(const char *a, const char *b, size_t n)
asm64_strncmp:
    xor  eax, eax
.next:
    test rdx, rdx
    jz   .return
    movzx eax, byte [rdi]
    movzx r8d, byte [rsi]
    sub  eax, r8d
    jnz  .return
    test r8d, r8d
    jz   .return
    inc  rdi
    inc  rsi
    dec  rdx
    jmp  .next
.return:
    cdqe
    ret

; char *asm64_strchr(const char *s, int c)
; Returns the first byte equal to (unsigned char)c, or 0. c = 0 finds the NUL.
asm64_strchr:
    mov  rax, rdi
.next:
    mov  cl, [rax]
    cmp  cl, sil
    je   .return
    test cl, cl
    jz   .not_found
    inc  rax
    jmp  .next
.not_found:
    xor  eax, eax
.return:
    ret

; void *asm64_memchr(const void *s, int c, size_t n)
; Returns the first of s[0..n) equal to (unsigned char)c, or 0.
asm64_memchr:
    mov  rcx, rdx
    test rcx, rcx
    jz   .not_found
    mov  eax, esi
    repne scasb
    jne  .not_found
    lea  rax, [rdi-1]
    ret
.not_found:
    xor  eax, eax
    ret

section .note.GNU-stack noalloc noexec nowrite progbits
