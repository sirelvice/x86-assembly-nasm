; lib/x86/mem.asm - memory block routines.
;
; Calling convention: cdecl, see include/asm32.inc and docs/library.md.
; Sizes are unsigned 32-bit byte counts. A count of zero touches no memory.

%define ASM32_IMPLEMENTATION
%include "asm32.inc"

global asm32_memcpy
global asm32_memmove
global asm32_memset
global asm32_memcmp

section .text

; void *asm32_memcpy(void *dst, const void *src, size_t n)
; Copies n bytes from src to dst and returns dst. The regions must not
; overlap; use asm32_memmove when they might.
asm32_memcpy:
    push esi
    push edi
    mov  edi, [esp+12]          ; dst
    mov  esi, [esp+16]          ; src
    mov  ecx, [esp+20]          ; n
    mov  eax, edi
    rep  movsb
    pop  edi
    pop  esi
    ret

; void *asm32_memmove(void *dst, const void *src, size_t n)
; Copies n bytes from src to dst and returns dst. The regions may overlap:
; when dst lies inside (src, src + n) the copy runs backwards, from the last
; byte to the first, so no source byte is overwritten before it is read.
asm32_memmove:
    push esi
    push edi
    mov  edi, [esp+12]          ; dst
    mov  esi, [esp+16]          ; src
    mov  ecx, [esp+20]          ; n
    mov  eax, edi
    mov  edx, edi
    sub  edx, esi               ; dst - src, as unsigned
    cmp  edx, ecx
    jae  .forward               ; dst <= src or dst >= src + n
    lea  esi, [esi+ecx-1]
    lea  edi, [edi+ecx-1]
    std                         ; copy backwards
    rep  movsb
    cld                         ; the convention requires DF clear on return
    jmp  .return
.forward:
    rep  movsb
.return:
    pop  edi
    pop  esi
    ret

; void *asm32_memset(void *dst, int c, size_t n)
; Sets n bytes at dst to (unsigned char)c and returns dst.
asm32_memset:
    push edi
    mov  edi, [esp+8]           ; dst
    mov  eax, [esp+12]          ; c (only AL is stored)
    mov  ecx, [esp+16]          ; n
    rep  stosb
    mov  eax, [esp+8]
    pop  edi
    ret

; int asm32_memcmp(const void *a, const void *b, size_t n)
; Compares n bytes as unsigned chars. Returns 0 if they are equal, otherwise
; a[i] - b[i] for the first index i where they differ (negative when a sorts
; first).
asm32_memcmp:
    push esi
    push edi
    mov  esi, [esp+12]          ; a
    mov  edi, [esp+16]          ; b
    mov  ecx, [esp+20]          ; n
    xor  eax, eax
    test ecx, ecx
    jz   .return                ; repe cmpsb would leave stale flags for n = 0
    repe cmpsb
    je   .return                ; every byte matched
    movzx eax, byte [esi-1]
    movzx ecx, byte [edi-1]
    sub  eax, ecx
.return:
    pop  edi
    pop  esi
    ret

section .note.GNU-stack noalloc noexec nowrite progbits
