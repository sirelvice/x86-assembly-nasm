; tests/lib64/test_mem.asm - asm64_memcpy, asm64_memmove, asm64_memset, asm64_memcmp

%include "harness.inc"

%define GUARD 8
%define SPAN  16
%define PAGE_SIZE 4096

%macro RESET 0
    lea  rdi, [buf]
    mov  ecx, 2 * GUARD + SPAN
    mov  al, 0xAA
    rep  stosb
%endmacro

%macro GUARDS_INTACT 1
    lea  rdi, [buf]
    mov  esi, 0xAA
    mov  edx, GUARD
    call t_bytes_all
    mov  ebx, eax
    lea  rdi, [buf + GUARD + SPAN]
    mov  esi, 0xAA
    mov  edx, GUARD
    call t_bytes_all
    and  eax, ebx
    CHECK_EQ32 eax, 1, %1
%endmacro

; BYTES_EQ a, b, n, "description"
%macro BYTES_EQ 4
    mov  rdi, %1
    mov  rsi, %2
    mov  rdx, %3
    call t_bytes_eq
    CHECK_EQ32 eax, 1, %4
%endmacro

; PAGE_AT reg, offset: reg = page + offset
%macro PAGE_AT 2
    mov  %1, [page]
    add  %1, %2
%endmacro

%macro INIT_TAIL 0
    PAGE_AT rdi, PAGE_SIZE - 10
    lea  rsi, [digits]
    mov  ecx, 10
    rep  movsb
%endmacro

%macro INIT_WORK 0
    lea  rdi, [work]
    lea  rsi, [digits]
    mov  ecx, 10
    rep  movsb
%endmacro

section .rodata
    src         db "0123456789ABCDEF"
    digits      db "0123456789"
    fwd_expect  db "0101234567"
    back_expect db "2345678989"
    adj_expect  db "0123401234"
    cmp_a       db "abcX", 0x80
    cmp_b       db "abcY", 0x01
    ones        times SPAN db 0xFF

section .bss
    buf         resb 2 * GUARD + SPAN
    work        resb 10
    page        resq 1

section .text
    global _start

_start:
    call t_guard_page
    mov  [page], rax

; ---- memcpy
    RESET
    CALL3 asm64_memcpy, buf + GUARD, src, SPAN
    CHECK_EQ rax, buf + GUARD, "memcpy returns dst"
    BYTES_EQ buf + GUARD, src, SPAN, "memcpy copies every byte"
    GUARDS_INTACT "memcpy writes nothing outside dst[0..n)"

    RESET
    CALL3 asm64_memcpy, buf + GUARD, src + 5, 1
    CHECK_EQ32 byte [buf + GUARD], '5', "memcpy copies a single byte"
    GUARDS_INTACT "memcpy with n = 1 stays in bounds"

    PAGE_AT r8, PAGE_SIZE
    CALL3 asm64_memcpy, r8, r8, 0
    PAGE_AT r8, PAGE_SIZE
    CHECK_EQ rax, r8, "memcpy with n = 0 touches no memory and returns dst"

    PAGE_AT r8, PAGE_SIZE - SPAN
    CALL3 asm64_memcpy, r8, src, SPAN
    PAGE_AT r8, PAGE_SIZE - SPAN
    BYTES_EQ r8, src, SPAN, "memcpy fills a destination ending at a page boundary"

    RESET
    PAGE_AT r8, PAGE_SIZE - SPAN
    CALL3 asm64_memcpy, buf + GUARD, r8, SPAN
    BYTES_EQ buf + GUARD, src, SPAN, "memcpy reads a source ending at a page boundary"

; ---- memmove
    INIT_WORK
    CALL3 asm64_memmove, work + 2, work, 8
    CHECK_EQ rax, work + 2, "memmove returns dst"
    BYTES_EQ work, fwd_expect, 10, "memmove overlap with dst after src"

    INIT_WORK
    CALL3 asm64_memmove, work, work + 2, 8
    BYTES_EQ work, back_expect, 10, "memmove overlap with dst before src"

    INIT_WORK
    CALL3 asm64_memmove, work + 1, work, 9
    CHECK_EQ32 byte [work + 9], '8', "memmove overlap by all but one byte"
    CHECK_EQ32 byte [work + 1], '0', "memmove overlap keeps the first source byte"

    INIT_WORK
    CALL3 asm64_memmove, work + 5, work, 5
    BYTES_EQ work, adj_expect, 10, "memmove adjacent regions (dst = src + n)"

    INIT_WORK
    CALL3 asm64_memmove, work, work, 10
    BYTES_EQ work, digits, 10, "memmove with dst = src leaves the bytes unchanged"

    PAGE_AT r8, PAGE_SIZE
    CALL3 asm64_memmove, r8, r8, 0
    PAGE_AT r8, PAGE_SIZE
    CHECK_EQ rax, r8, "memmove with n = 0 touches no memory and returns dst"

    INIT_TAIL
    PAGE_AT r8, PAGE_SIZE - 8
    PAGE_AT r9, PAGE_SIZE - 10
    CALL3 asm64_memmove, r8, r9, 8
    PAGE_AT r8, PAGE_SIZE - 10
    BYTES_EQ r8, fwd_expect, 10, "memmove backward copy ending at a page boundary"

    INIT_TAIL
    PAGE_AT r8, PAGE_SIZE - 10
    PAGE_AT r9, PAGE_SIZE - 8
    CALL3 asm64_memmove, r8, r9, 8
    PAGE_AT r8, PAGE_SIZE - 10
    BYTES_EQ r8, back_expect, 10, "memmove forward copy reading up to a page boundary"

; ---- memset
    RESET
    CALL3 asm64_memset, buf + GUARD, 0x1FF, SPAN
    CHECK_EQ rax, buf + GUARD, "memset returns dst"
    BYTES_EQ buf + GUARD, ones, SPAN, "memset stores the low byte of c"
    GUARDS_INTACT "memset writes nothing outside dst[0..n)"

    PAGE_AT r8, PAGE_SIZE
    CALL3 asm64_memset, r8, 0, 0
    PAGE_AT r8, PAGE_SIZE
    CHECK_EQ rax, r8, "memset with n = 0 touches no memory and returns dst"

    PAGE_AT r8, PAGE_SIZE - SPAN
    CALL3 asm64_memset, r8, 0xFF, SPAN
    PAGE_AT r8, PAGE_SIZE - SPAN
    BYTES_EQ r8, ones, SPAN, "memset fills a destination ending at a page boundary"

; ---- memcmp
    CALL3 asm64_memcmp, cmp_a, cmp_b, 3
    CHECK_EQ rax, 0, "memcmp ignores bytes after n"
    CALL3 asm64_memcmp, cmp_a, cmp_b, 4
    CHECK_EQ rax, 'X' - 'Y', "memcmp returns the difference sign-extended to 64 bits"
    CALL3 asm64_memcmp, cmp_b, cmp_a, 4
    CHECK_EQ rax, 'Y' - 'X', "memcmp is antisymmetric"
    CALL3 asm64_memcmp, cmp_a + 4, cmp_b + 4, 1
    CHECK_EQ rax, 0x80 - 0x01, "memcmp compares bytes as unsigned"

    PAGE_AT r8, PAGE_SIZE
    CALL3 asm64_memcmp, r8, r8, 0
    CHECK_EQ rax, 0, "memcmp with n = 0 returns 0 and touches no memory"

    PAGE_AT r8, PAGE_SIZE - SPAN
    CALL3 asm64_memcmp, r8, ones, SPAN
    CHECK_EQ rax, 0, "memcmp of equal blocks ending at a page boundary"

    jmp  t_finish

section .note.GNU-stack noalloc noexec nowrite progbits
