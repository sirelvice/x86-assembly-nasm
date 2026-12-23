; lib/x86/arith.asm - checked signed 32-bit arithmetic.
;
; Calling convention: cdecl, see include/asm32.inc and docs/library.md.
;
; Each routine returns a status in EAX instead of the result:
;   ASM32_OK          the result was stored through the pointer argument
;   ASM32_E_OVERFLOW  the true result does not fit in a signed 32-bit integer
;   ASM32_E_DIVZERO   division by zero (asm32_div_i32 only)
; Results are written only on success; on failure nothing is written.
;
; add, sub and imul set the overflow flag (OF) when the signed result does
; not fit, so `jo` detects overflow exactly. idiv cannot report overflow
; that way: it raises a divide error (SIGFPE) for a zero divisor and for
; INT_MIN / -1, so both cases are checked before idiv runs.

%define ASM32_IMPLEMENTATION
%include "asm32.inc"

global asm32_add_i32
global asm32_sub_i32
global asm32_mul_i32
global asm32_div_i32

section .text

; int asm32_add_i32(int32_t a, int32_t b, int32_t *sum)
asm32_add_i32:
    mov  eax, [esp+4]
    add  eax, [esp+8]
    jo   overflow
    jmp  store_result

; int asm32_sub_i32(int32_t a, int32_t b, int32_t *diff)
asm32_sub_i32:
    mov  eax, [esp+4]
    sub  eax, [esp+8]
    jo   overflow
    jmp  store_result

; int asm32_mul_i32(int32_t a, int32_t b, int32_t *product)
asm32_mul_i32:
    mov  eax, [esp+4]
    imul eax, [esp+8]           ; two-operand imul sets OF on truncation
    jo   overflow
    ; fall through

; Shared tail: store EAX through the third argument and return ASM32_OK.
; Reached by jmp, so [esp] is still the caller's return address.
store_result:
    mov  ecx, [esp+12]
    mov  [ecx], eax
    mov  eax, ASM32_OK
    ret

overflow:
    mov  eax, ASM32_E_OVERFLOW
    ret

; int asm32_div_i32(int32_t a, int32_t b, int32_t *quot, int32_t *rem)
; The quotient is truncated toward zero; the remainder has the sign of a
; (a == quot * b + rem). Either pointer may be 0 (NULL) to discard that
; value.
asm32_div_i32:
    mov  ecx, [esp+8]           ; b
    test ecx, ecx
    jz   .divzero
    mov  eax, [esp+4]           ; a
    cmp  ecx, -1
    jne  .divide
    cmp  eax, 0x80000000        ; INT_MIN / -1 = 2147483648 does not fit
    je   overflow
.divide:
    cdq                         ; EDX:EAX = a sign-extended (overwrites EDX)
    idiv ecx                    ; EAX = quotient, EDX = remainder
    mov  ecx, [esp+12]
    test ecx, ecx
    jz   .skip_quot
    mov  [ecx], eax
.skip_quot:
    mov  ecx, [esp+16]
    test ecx, ecx
    jz   .skip_rem
    mov  [ecx], edx
.skip_rem:
    mov  eax, ASM32_OK
    ret
.divzero:
    mov  eax, ASM32_E_DIVZERO
    ret

section .note.GNU-stack noalloc noexec nowrite progbits
