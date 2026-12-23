; tests/lib/test_mem.asm - asm32_memcpy, asm32_memmove, asm32_memset, asm32_memcmp

%include "harness.inc"

%define GUARD 8                 ; guard bytes on each side of a destination
%define SPAN  16                ; bytes written between the guards
%define PAGE_SIZE 4096

; RESET: fill buf (guard + span + guard) with 0xAA
%macro RESET 0
    mov  edi, buf
    mov  ecx, 2 * GUARD + SPAN
    mov  al, 0xAA
    rep  stosb
%endmacro

; GUARDS_INTACT "description": both guard areas of buf still hold 0xAA
%macro GUARDS_INTACT 1
    push GUARD
    push 0xAA
    push buf
    call t_bytes_all
    add  esp, 12
    mov  ebx, eax
    push GUARD
    push 0xAA
    push buf + GUARD + SPAN
    call t_bytes_all
    add  esp, 12
    and  eax, ebx
    CHECK_EQ eax, 1, %1
%endmacro

; BYTES_EQ a, b, n, "description"
%macro BYTES_EQ 4
    push %3
    push %2
    push %1
    call t_bytes_eq
    add  esp, 12
    CHECK_EQ eax, 1, %4
%endmacro

; INIT_WORK: work = "0123456789"
%macro INIT_WORK 0
    mov  esi, digits
    mov  edi, work
    mov  ecx, 10
    rep  movsb
%endmacro

section .rodata
    src         db "0123456789ABCDEF"
    digits      db "0123456789"
    fwd_expect  db "0101234567"     ; memmove(work + 2, work, 8)
    back_expect db "2345678989"     ; memmove(work, work + 2, 8)
    adj_expect  db "0123401234"     ; memmove(work + 5, work, 5)
    cmp_a       db "abcX", 0x80
    cmp_b       db "abcY", 0x01
    ones        times SPAN db 0xFF

section .bss
    buf         resb 2 * GUARD + SPAN
    work        resb 10
    page        resd 1              ; page followed by an inaccessible page

section .text
    global _start

_start:
    call t_guard_page
    mov  [page], eax

; ---------------------------------------------------------------- memcpy
    RESET
    push SPAN
    push src
    push buf + GUARD
    CCALL asm32_memcpy, 3
    CHECK_EQ eax, buf + GUARD, "memcpy returns dst"
    BYTES_EQ buf + GUARD, src, SPAN, "memcpy copies every byte"
    GUARDS_INTACT "memcpy writes nothing outside dst[0..n)"

    RESET
    push 1
    push src + 5
    push buf + GUARD
    CCALL asm32_memcpy, 3
    CHECK_EQ byte [buf + GUARD], '5', "memcpy copies a single byte"
    GUARDS_INTACT "memcpy with n = 1 stays in bounds"

    RESET
    mov  eax, [page]
    add  eax, PAGE_SIZE         ; first inaccessible byte
    push 0
    push eax
    push eax
    CCALL asm32_memcpy, 3
    mov  ecx, [page]
    add  ecx, PAGE_SIZE
    CHECK_EQ eax, ecx, "memcpy with n = 0 touches no memory and returns dst"

    mov  eax, [page]
    add  eax, PAGE_SIZE - SPAN
    push SPAN
    push src
    push eax
    CCALL asm32_memcpy, 3
    mov  eax, [page]
    add  eax, PAGE_SIZE - SPAN
    BYTES_EQ eax, src, SPAN, "memcpy fills a destination ending at a page boundary"

    RESET
    mov  eax, [page]
    add  eax, PAGE_SIZE - SPAN
    push SPAN
    push eax
    push buf + GUARD
    CCALL asm32_memcpy, 3
    BYTES_EQ buf + GUARD, src, SPAN, "memcpy reads a source ending at a page boundary"

; --------------------------------------------------------------- memmove
    INIT_WORK
    push 8
    push work
    push work + 2
    CCALL asm32_memmove, 3
    CHECK_EQ eax, work + 2, "memmove returns dst"
    BYTES_EQ work, fwd_expect, 10, "memmove overlap with dst after src"

    INIT_WORK
    push 8
    push work + 2
    push work
    CCALL asm32_memmove, 3
    BYTES_EQ work, back_expect, 10, "memmove overlap with dst before src"

    INIT_WORK
    push 9
    push work
    push work + 1
    CCALL asm32_memmove, 3
    CHECK_EQ byte [work + 9], '8', "memmove overlap by all but one byte"
    CHECK_EQ byte [work + 1], '0', "memmove overlap keeps the first source byte"

    INIT_WORK
    push 5
    push work
    push work + 5
    CCALL asm32_memmove, 3
    BYTES_EQ work, adj_expect, 10, "memmove adjacent regions (dst = src + n)"

    INIT_WORK
    push 10
    push work
    push work
    CCALL asm32_memmove, 3
    BYTES_EQ work, digits, 10, "memmove with dst = src leaves the bytes unchanged"

    mov  eax, [page]
    add  eax, PAGE_SIZE
    push 0
    push eax
    push eax
    CCALL asm32_memmove, 3
    mov  ecx, [page]
    add  ecx, PAGE_SIZE
    CHECK_EQ eax, ecx, "memmove with n = 0 touches no memory and returns dst"

    ; backward copy whose destination ends on the last byte of the page
    mov  edi, [page]
    add  edi, PAGE_SIZE - 10
    mov  esi, digits
    mov  ecx, 10
    rep  movsb
    mov  eax, [page]
    add  eax, PAGE_SIZE - 10
    push 8
    push eax
    add  eax, 2
    push eax
    CCALL asm32_memmove, 3
    mov  eax, [page]
    add  eax, PAGE_SIZE - 10
    BYTES_EQ eax, fwd_expect, 10, "memmove backward copy ending at a page boundary"

    ; forward copy whose source ends on the last byte of the page
    mov  edi, [page]
    add  edi, PAGE_SIZE - 10
    mov  esi, digits
    mov  ecx, 10
    rep  movsb
    mov  eax, [page]
    add  eax, PAGE_SIZE - 10
    push 8
    lea  ecx, [eax + 2]
    push ecx
    push eax
    CCALL asm32_memmove, 3
    mov  eax, [page]
    add  eax, PAGE_SIZE - 10
    BYTES_EQ eax, back_expect, 10, "memmove forward copy reading up to a page boundary"

; ---------------------------------------------------------------- memset
    RESET
    push SPAN
    push 0x1FF                  ; only the low byte, 0xFF, is used
    push buf + GUARD
    CCALL asm32_memset, 3
    CHECK_EQ eax, buf + GUARD, "memset returns dst"
    BYTES_EQ buf + GUARD, ones, SPAN, "memset stores the low byte of c"
    GUARDS_INTACT "memset writes nothing outside dst[0..n)"

    mov  eax, [page]
    add  eax, PAGE_SIZE
    push 0
    push 0
    push eax
    CCALL asm32_memset, 3
    mov  ecx, [page]
    add  ecx, PAGE_SIZE
    CHECK_EQ eax, ecx, "memset with n = 0 touches no memory and returns dst"

    mov  eax, [page]
    add  eax, PAGE_SIZE - SPAN
    push SPAN
    push 0xFF
    push eax
    CCALL asm32_memset, 3
    mov  eax, [page]
    add  eax, PAGE_SIZE - SPAN
    BYTES_EQ eax, ones, SPAN, "memset fills a destination ending at a page boundary"

; ---------------------------------------------------------------- memcmp
    push 3
    push cmp_b
    push cmp_a
    CCALL asm32_memcmp, 3
    CHECK_EQ eax, 0, "memcmp ignores bytes after n"

    push 4
    push cmp_b
    push cmp_a
    CCALL asm32_memcmp, 3
    CHECK_EQ eax, 'X' - 'Y', "memcmp returns the difference of the first unequal bytes"

    push 4
    push cmp_a
    push cmp_b
    CCALL asm32_memcmp, 3
    CHECK_EQ eax, 'Y' - 'X', "memcmp is antisymmetric"

    push 1
    push cmp_b + 4
    push cmp_a + 4
    CCALL asm32_memcmp, 3
    CHECK_EQ eax, 0x80 - 0x01, "memcmp compares bytes as unsigned"

    mov  eax, [page]
    add  eax, PAGE_SIZE
    push 0
    push eax
    push eax
    CCALL asm32_memcmp, 3
    CHECK_EQ eax, 0, "memcmp with n = 0 returns 0 and touches no memory"

    mov  eax, [page]
    add  eax, PAGE_SIZE - SPAN
    push SPAN
    push ones                   ; left there by the last memset check
    push eax
    CCALL asm32_memcmp, 3
    CHECK_EQ eax, 0, "memcmp of equal blocks ending at a page boundary"

    jmp  t_finish

section .note.GNU-stack noalloc noexec nowrite progbits
