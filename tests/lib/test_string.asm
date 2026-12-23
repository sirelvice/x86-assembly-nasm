; tests/lib/test_string.asm - asm32_strlen, asm32_strcmp, asm32_strncmp, asm32_strchr

%include "harness.inc"

%define PAGE_SIZE 4096

section .rodata
    empty       db 0
    hello       db "hello", 0
    abc         db "abc", 0
    abd         db "abd", 0
    ab          db "ab", 0
    abcx        db "abcX", 0
    abcy        db "abcY", 0
    high        db 0x80, 0
    low         db 0x01, 0
    abcd        db "abcd"           ; no terminator: strncmp with n = 4 only

section .bss
    page        resd 1
    tail        resd 1              ; page + PAGE_SIZE - 4

section .text
    global _start

_start:
    call t_guard_page
    mov  [page], eax
    add  eax, PAGE_SIZE - 4
    mov  [tail], eax
    mov  dword [eax], 0x007A7978    ; "xyz", 0 in the last four bytes

; ---------------------------------------------------------------- strlen
    push empty
    CCALL asm32_strlen, 1
    CHECK_EQ eax, 0, "strlen of the empty string is 0"

    push hello
    CCALL asm32_strlen, 1
    CHECK_EQ eax, 5, "strlen counts bytes before the NUL"

    push dword [tail]
    CCALL asm32_strlen, 1
    CHECK_EQ eax, 3, "strlen stops at a NUL on the last byte of a page"

; ---------------------------------------------------------------- strcmp
    push abc
    push abc
    CCALL asm32_strcmp, 2
    CHECK_EQ eax, 0, "strcmp of equal strings is 0"

    push empty
    push empty
    CCALL asm32_strcmp, 2
    CHECK_EQ eax, 0, "strcmp of two empty strings is 0"

    push abd
    push abc
    CCALL asm32_strcmp, 2
    CHECK_EQ eax, 'c' - 'd', "strcmp returns the difference of the first unequal bytes"

    push abc
    push abd
    CCALL asm32_strcmp, 2
    CHECK_EQ eax, 'd' - 'c', "strcmp is antisymmetric"

    push abc
    push ab
    CCALL asm32_strcmp, 2
    CHECK_EQ eax, -'c', "strcmp orders a prefix first"

    push low
    push high
    CCALL asm32_strcmp, 2
    CHECK_EQ eax, 0x80 - 0x01, "strcmp compares bytes as unsigned"

    push dword [tail]
    push dword [tail]
    CCALL asm32_strcmp, 2
    CHECK_EQ eax, 0, "strcmp stops at a NUL on the last byte of a page"

; --------------------------------------------------------------- strncmp
    mov  eax, [page]
    add  eax, PAGE_SIZE
    push 0
    push eax
    push eax
    CCALL asm32_strncmp, 3
    CHECK_EQ eax, 0, "strncmp with n = 0 returns 0 and touches no memory"

    push 3
    push abcy
    push abcx
    CCALL asm32_strncmp, 3
    CHECK_EQ eax, 0, "strncmp ignores bytes after n"

    push 4
    push abcy
    push abcx
    CCALL asm32_strncmp, 3
    CHECK_EQ eax, 'X' - 'Y', "strncmp reports a difference at index n - 1"

    push 100
    push abc
    push abc
    CCALL asm32_strncmp, 3
    CHECK_EQ eax, 0, "strncmp stops at the NUL when n is larger"

    push 100
    push abc
    push ab
    CCALL asm32_strncmp, 3
    CHECK_EQ eax, -'c', "strncmp orders a prefix first"

    ; "abcd" without a terminator in the last four bytes of the page
    mov  eax, [tail]
    mov  dword [eax], 0x64636261
    push 4
    push abcd
    push eax
    CCALL asm32_strncmp, 3
    CHECK_EQ eax, 0, "strncmp reads no further than n bytes"
    mov  eax, [tail]
    mov  dword [eax], 0x007A7978    ; restore "xyz", 0

; ---------------------------------------------------------------- strchr
    push 'l'
    push hello
    CCALL asm32_strchr, 2
    CHECK_EQ eax, hello + 2, "strchr returns the first match"

    push 'h'
    push hello
    CCALL asm32_strchr, 2
    CHECK_EQ eax, hello, "strchr finds a match at index 0"

    push 'z'
    push hello
    CCALL asm32_strchr, 2
    CHECK_EQ eax, 0, "strchr returns 0 when there is no match"

    push 0
    push hello
    CCALL asm32_strchr, 2
    CHECK_EQ eax, hello + 5, "strchr with c = 0 returns the terminator"

    push 0x100 + 'o'            ; only the low byte is used
    push hello
    CCALL asm32_strchr, 2
    CHECK_EQ eax, hello + 4, "strchr uses the low byte of c"

    push 'q'
    push dword [tail]
    CCALL asm32_strchr, 2
    CHECK_EQ eax, 0, "strchr stops at a NUL on the last byte of a page"

    jmp  t_finish

section .note.GNU-stack noalloc noexec nowrite progbits
