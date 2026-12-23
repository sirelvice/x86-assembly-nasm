; lib/x86_64/int64.asm - checked decimal parsing and formatting of 64-bit
; integers (AMD64 System V ABI).
;
; The algorithms are those of lib/x86/int32.asm: parsing accumulates an
; unsigned magnitude and checks it after every digit, so it never wraps;
; formatting produces digits least significant first and copies them out.

default rel
%define ASM64_IMPLEMENTATION
%include "asm64.inc"

global asm64_parse_i64
global asm64_parse_u64
global asm64_format_i64
global asm64_format_u64

section .text

; int asm64_parse_i64(const char *s, size_t len, int64_t *out)
;
; Accepts an optional '+' or '-' followed by one or more ASCII digits and
; nothing else. Returns ASM64_PARSE_OK and stores the value, or
; ASM64_PARSE_INVALID / ASM64_PARSE_RANGE (the first problem found scanning
; left to right) without writing *out. Reads only s[0..len).
asm64_parse_i64:
    mov  r8, rdx                ; out
    xor  r9d, r9d               ; 1 if negative
    test rsi, rsi
    jz   parse_invalid
    mov  al, [rdi]
    cmp  al, '-'
    jne  .plus
    mov  r9d, 1
    jmp  .skip_sign
.plus:
    cmp  al, '+'
    jne  .limit
.skip_sign:
    inc  rdi
    dec  rsi
    jz   parse_invalid          ; a sign with no digits
.limit:
    mov  r10, 0x7FFFFFFFFFFFFFFF
    add  r10, r9                ; 2^63 - 1, or 2^63 when negative
    jmp  parse_digits

; int asm64_parse_u64(const char *s, size_t len, uint64_t *out)
;
; As asm64_parse_i64, but a '-' sign is invalid and the range is
; 0 .. 18446744073709551615.
asm64_parse_u64:
    mov  r8, rdx
    xor  r9d, r9d
    test rsi, rsi
    jz   parse_invalid
    cmp  byte [rdi], '+'
    jne  .limit
    inc  rdi
    dec  rsi
    jz   parse_invalid
.limit:
    mov  r10, -1                ; 2^64 - 1
    ; fall through

; RDI = first digit, RSI = digits left (> 0), R8 = out, R9 = negative flag,
; R10 = largest allowed magnitude.
parse_digits:
    xor  eax, eax               ; magnitude so far
    mov  r11d, 10
.next:
    movzx ecx, byte [rdi]
    sub  ecx, '0'
    cmp  ecx, 9
    ja   parse_invalid          ; below '0' wraps to a large unsigned value
    mul  r11                    ; RDX:RAX = magnitude * 10
    jc   parse_range            ; CF set when the product needs RDX
    add  rax, rcx
    jc   parse_range
    cmp  rax, r10
    ja   parse_range
    inc  rdi
    dec  rsi
    jnz  .next
    test r9d, r9d
    jz   .store
    neg  rax                    ; 2^63 stays 0x8000000000000000 = INT64_MIN
.store:
    mov  [r8], rax
    mov  eax, ASM64_PARSE_OK
    ret

parse_invalid:
    mov  eax, ASM64_PARSE_INVALID
    ret

parse_range:
    mov  eax, ASM64_PARSE_RANGE
    ret

; size_t asm64_format_i64(int64_t v, char *buf)
; Writes the signed decimal text (at most 20 bytes, no NUL) and returns its
; length.
asm64_format_i64:
    xor  r10d, r10d             ; length of the sign
    test rdi, rdi
    jns  format_digits
    mov  byte [rsi], '-'
    inc  rsi
    neg  rdi                    ; INT64_MIN stays 2^63, the right magnitude
    mov  r10d, 1
    jmp  format_digits

; size_t asm64_format_u64(uint64_t v, char *buf)
; Writes the unsigned decimal text (at most 20 bytes, no NUL) and returns its
; length.
asm64_format_u64:
    xor  r10d, r10d
    ; fall through

; RDI = magnitude, RSI = destination, R10 = bytes already written.
; Digits are built backwards in the red zone (the 128 bytes below RSP that
; a leaf function may use without moving RSP), then copied to RSI.
format_digits:
    mov  rax, rdi
    lea  r8, [rsp-8]            ; end of the scratch digits
    mov  r9, r8
    mov  ecx, 10
.next:
    xor  edx, edx
    div  rcx                    ; RAX = quotient, RDX = digit
    add  dl, '0'
    dec  r9
    mov  [r9], dl
    test rax, rax
    jnz  .next
    mov  rcx, r8
    sub  rcx, r9                ; digit count
    lea  rax, [rcx+r10]
    mov  rdi, rsi
    mov  rsi, r9
    rep  movsb
    ret

section .note.GNU-stack noalloc noexec nowrite progbits
