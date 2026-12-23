; tests/lib64/test_string.asm - asm64_strlen, asm64_strcmp, asm64_strncmp,
; asm64_strchr, asm64_memchr

%include "harness.inc"

%define PAGE_SIZE 4096

section .rodata
    empty   db 0
    hello   db "hello", 0
    abc     db "abc", 0
    abd     db "abd", 0
    ab      db "ab", 0
    abcx    db "abcX", 0
    abcy    db "abcY", 0
    high    db 0x80, 0
    low     db 0x01, 0
    abcd    db "abcd"
    bytes   db "a", 0, "b", 0xFF, "b"

section .bss
    page    resq 1
    tail    resq 1                  ; page + PAGE_SIZE - 4

section .text
    global _start

_start:
    call t_guard_page
    mov  [page], rax
    add  rax, PAGE_SIZE - 4
    mov  [tail], rax
    mov  dword [rax], 0x007A7978    ; "xyz", 0 in the last four bytes

; ---- strlen
    CALL1 asm64_strlen, empty
    CHECK_EQ rax, 0, "strlen of the empty string is 0"
    CALL1 asm64_strlen, hello
    CHECK_EQ rax, 5, "strlen counts bytes before the NUL"
    CALL1 asm64_strlen, [tail]
    CHECK_EQ rax, 3, "strlen stops at a NUL on the last byte of a page"

; ---- strcmp
    CALL2 asm64_strcmp, abc, abc
    CHECK_EQ rax, 0, "strcmp of equal strings is 0"
    CALL2 asm64_strcmp, empty, empty
    CHECK_EQ rax, 0, "strcmp of two empty strings is 0"
    CALL2 asm64_strcmp, abc, abd
    CHECK_EQ rax, 'c' - 'd', "strcmp returns the difference sign-extended to 64 bits"
    CALL2 asm64_strcmp, abd, abc
    CHECK_EQ rax, 'd' - 'c', "strcmp is antisymmetric"
    CALL2 asm64_strcmp, ab, abc
    CHECK_EQ rax, -'c', "strcmp orders a prefix first"
    CALL2 asm64_strcmp, high, low
    CHECK_EQ rax, 0x80 - 0x01, "strcmp compares bytes as unsigned"
    CALL2 asm64_strcmp, [tail], [tail]
    CHECK_EQ rax, 0, "strcmp stops at a NUL on the last byte of a page"

; ---- strncmp
    mov  r8, [page]
    add  r8, PAGE_SIZE
    CALL3 asm64_strncmp, r8, r8, 0
    CHECK_EQ rax, 0, "strncmp with n = 0 returns 0 and touches no memory"
    CALL3 asm64_strncmp, abcx, abcy, 3
    CHECK_EQ rax, 0, "strncmp ignores bytes after n"
    CALL3 asm64_strncmp, abcx, abcy, 4
    CHECK_EQ rax, 'X' - 'Y', "strncmp reports a difference at index n - 1"
    CALL3 asm64_strncmp, abc, abc, -1
    CHECK_EQ rax, 0, "strncmp stops at the NUL when n is SIZE_MAX"
    CALL3 asm64_strncmp, ab, abc, 100
    CHECK_EQ rax, -'c', "strncmp orders a prefix first"
    mov  rax, [tail]
    mov  dword [rax], 0x64636261    ; "abcd" with no terminator
    CALL3 asm64_strncmp, [tail], abcd, 4
    CHECK_EQ rax, 0, "strncmp reads no further than n bytes"
    mov  rax, [tail]
    mov  dword [rax], 0x007A7978

; ---- strchr
    CALL2 asm64_strchr, hello, 'l'
    CHECK_EQ rax, hello + 2, "strchr returns the first match"
    CALL2 asm64_strchr, hello, 'h'
    CHECK_EQ rax, hello, "strchr finds a match at index 0"
    CALL2 asm64_strchr, hello, 'z'
    CHECK_EQ rax, 0, "strchr returns 0 when there is no match"
    CALL2 asm64_strchr, hello, 0
    CHECK_EQ rax, hello + 5, "strchr with c = 0 returns the terminator"
    CALL2 asm64_strchr, hello, 0x100 + 'o'
    CHECK_EQ rax, hello + 4, "strchr uses the low byte of c"
    CALL2 asm64_strchr, [tail], 'q'
    CHECK_EQ rax, 0, "strchr stops at a NUL on the last byte of a page"

; ---- memchr
    CALL3 asm64_memchr, bytes, 'b', 5
    CHECK_EQ rax, bytes + 2, "memchr returns the first match"
    CALL3 asm64_memchr, bytes, 0, 5
    CHECK_EQ rax, bytes + 1, "memchr does not stop at NUL bytes"
    CALL3 asm64_memchr, bytes, 0xFF, 5
    CHECK_EQ rax, bytes + 3, "memchr compares as unsigned"
    CALL3 asm64_memchr, bytes, 'b', 2
    CHECK_EQ rax, 0, "memchr searches only n bytes"
    mov  r8, [page]
    add  r8, PAGE_SIZE
    CALL3 asm64_memchr, r8, 0, 0
    CHECK_EQ rax, 0, "memchr with n = 0 returns 0 and touches no memory"
    CALL3 asm64_memchr, [tail], 'Q', 4
    CHECK_EQ rax, 0, "memchr reads up to the last byte of a page"

    jmp  t_finish

section .note.GNU-stack noalloc noexec nowrite progbits
