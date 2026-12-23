; lib/x86/string.asm - NUL-terminated string routines.
;
; Calling convention: cdecl, see include/asm32.inc and docs/library.md.
; Characters are compared as unsigned bytes. No routine reads past the
; terminating NUL of a string (or past n bytes, for asm32_strncmp).

%define ASM32_IMPLEMENTATION
%include "asm32.inc"

global asm32_strlen
global asm32_strcmp
global asm32_strncmp
global asm32_strchr

section .text

; size_t asm32_strlen(const char *s)
; Returns the number of bytes before the terminating NUL.
asm32_strlen:
    push edi
    mov  edi, [esp+8]
    xor  eax, eax               ; AL = 0, the byte to find
    mov  ecx, -1
    repne scasb                 ; stops after the NUL
    not  ecx                    ; bytes scanned, including the NUL
    lea  eax, [ecx-1]
    pop  edi
    ret

; int asm32_strcmp(const char *a, const char *b)
; Returns 0 if the strings are equal, otherwise a[i] - b[i] (as unsigned
; bytes) at the first position where they differ.
asm32_strcmp:
    push esi
    push edi
    mov  esi, [esp+12]
    mov  edi, [esp+16]
.next:
    movzx eax, byte [esi]
    movzx edx, byte [edi]
    sub  eax, edx
    jnz  .return
    test edx, edx               ; equal bytes; stop at the shared NUL
    jz   .return
    inc  esi
    inc  edi
    jmp  .next
.return:
    pop  edi
    pop  esi
    ret

; int asm32_strncmp(const char *a, const char *b, size_t n)
; As asm32_strcmp, but compares at most n bytes. n = 0 returns 0.
asm32_strncmp:
    push esi
    push edi
    mov  esi, [esp+12]
    mov  edi, [esp+16]
    mov  ecx, [esp+20]
    xor  eax, eax
.next:
    test ecx, ecx
    jz   .return
    movzx eax, byte [esi]
    movzx edx, byte [edi]
    sub  eax, edx
    jnz  .return
    test edx, edx
    jz   .return
    inc  esi
    inc  edi
    dec  ecx
    jmp  .next
.return:
    pop  edi
    pop  esi
    ret

; char *asm32_strchr(const char *s, int c)
; Returns a pointer to the first byte of s equal to (unsigned char)c, or 0
; (NULL) if there is none. Searching for 0 returns a pointer to the
; terminating NUL.
asm32_strchr:
    mov  eax, [esp+4]
    mov  edx, [esp+8]           ; DL = byte to find
.next:
    mov  cl, [eax]
    cmp  cl, dl
    je   .return
    test cl, cl
    jz   .not_found
    inc  eax
    jmp  .next
.not_found:
    xor  eax, eax
.return:
    ret

section .note.GNU-stack noalloc noexec nowrite progbits
