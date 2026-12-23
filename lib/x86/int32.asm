; lib/x86/int32.asm - checked decimal parsing and formatting of 32-bit integers.
;
; Calling convention: cdecl, see include/asm32.inc.

%define ASM32_IMPLEMENTATION
%include "asm32.inc"

global asm32_parse_int32
global asm32_format_int32
global asm32_format_uint32

section .text

; int asm32_parse_int32(const char *s, int len, int32_t *out)
;
; Accepts exactly: an optional '+' or '-', then one or more ASCII digits,
; and nothing else (no spaces). Reads only s[0] .. s[len-1].
;
; Returns ASM32_PARSE_OK and stores the value in *out, ASM32_PARSE_INVALID for malformed
; text, or ASM32_PARSE_RANGE when the value is outside -2147483648..2147483647.
; Text is scanned left to right and the first problem found is reported.
; *out is written only on success.
;
; The magnitude is accumulated as an unsigned number and checked after every
; digit against the limit for the sign (2147483647, or 2147483648 when
; negative), so it can never wrap around.
asm32_parse_int32:
    push ebp
    mov  ebp, esp
    push ebx
    push esi
    push edi
    mov  esi, [ebp+8]           ; next character
    mov  ecx, [ebp+12]          ; characters remaining
    xor  edi, edi               ; 1 if negative
    test ecx, ecx
    jle  .invalid

    mov  al, [esi]
    cmp  al, '-'
    jne  .check_plus
    mov  edi, 1
    jmp  .skip_sign
.check_plus:
    cmp  al, '+'
    jne  .digits
.skip_sign:
    inc  esi
    dec  ecx
    jz   .invalid               ; a sign with no digits

.digits:
    mov  ebx, 2147483647
    add  ebx, edi               ; magnitude limit for this sign
    xor  eax, eax               ; magnitude so far
.digit_loop:
    movzx edx, byte [esi]
    sub  edx, '0'
    cmp  edx, 9
    ja   .invalid               ; unsigned compare also rejects bytes < '0'
    push edx
    mov  edx, 10
    mul  edx                    ; EDX:EAX = magnitude * 10
    test edx, edx
    pop  edx                    ; (pop leaves flags unchanged)
    jnz  .range
    add  eax, edx
    jc   .range
    cmp  eax, ebx
    ja   .range
    inc  esi
    dec  ecx
    jnz  .digit_loop

    test edi, edi
    jz   .store
    neg  eax                    ; 2147483648 negates to itself: INT_MIN
.store:
    mov  edx, [ebp+16]
    mov  [edx], eax
    mov  eax, ASM32_PARSE_OK
    jmp  .return
.invalid:
    mov  eax, ASM32_PARSE_INVALID
    jmp  .return
.range:
    mov  eax, ASM32_PARSE_RANGE
.return:
    pop  edi
    pop  esi
    pop  ebx
    pop  ebp
    ret

; int asm32_format_uint32(uint32_t value, char *buf)
;
; Writes the unsigned decimal text of value to buf (at most 10 bytes, not
; NUL-terminated) and returns its length.
;
; Frame: digits are produced least significant first into a 12-byte scratch
; area at [ebp-24, ebp-12), then copied to buf in reading order.
asm32_format_uint32:
    push ebp
    mov  ebp, esp
    push ebx
    push esi
    push edi
    sub  esp, 12
    mov  eax, [ebp+8]
    lea  edi, [ebp-12]          ; one past the end of the scratch area
    mov  ebx, 10
.digit:
    xor  edx, edx
    div  ebx                    ; EAX = quotient, EDX = next digit
    add  dl, '0'
    dec  edi
    mov  [edi], dl
    test eax, eax
    jnz  .digit

    lea  ecx, [ebp-12]
    sub  ecx, edi               ; number of digits
    mov  eax, ecx               ; return value
    mov  esi, edi
    mov  edi, [ebp+12]
    rep  movsb
    add  esp, 12
    pop  edi
    pop  esi
    pop  ebx
    pop  ebp
    ret

; int asm32_format_int32(int32_t value, char *buf)
;
; Writes the signed decimal text of value to buf (at most ASM32_INT32_TEXT_MAX
; bytes, not NUL-terminated) and returns its length. For INT_MIN, NEG leaves
; 0x80000000 unchanged, which read as unsigned is the correct magnitude
; 2147483648.
asm32_format_int32:
    push ebp
    mov  ebp, esp
    push edi
    mov  eax, [ebp+8]
    mov  edi, [ebp+12]
    test eax, eax
    jns  .unsigned
    mov  byte [edi], '-'
    inc  edi
    neg  eax
    push edi
    push eax
    call asm32_format_uint32
    add  esp, 8
    inc  eax                    ; count the '-'
    jmp  .return
.unsigned:
    push edi
    push eax
    call asm32_format_uint32
    add  esp, 8
.return:
    pop  edi
    pop  ebp
    ret

section .note.GNU-stack noalloc noexec nowrite progbits
