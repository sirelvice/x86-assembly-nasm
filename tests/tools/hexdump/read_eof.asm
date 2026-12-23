; tests/tools/hexdump/read_eof.asm - test double for asm64_read.
;
; Linked into a test build of hexdump with ld --wrap=asm64_read. Reads from
; descriptor 0 follow a fixed script, as from a terminal where the user
; types "AB", then end of file (Ctrl-D), then "CD":
;   1st read: "AB"   2nd read: 0 (end of file)   3rd read: "CD"   then 0
; Other descriptors reach the real asm64_read. A hexdump that reads again
; after end of file shows "CD" in its output.

default rel

extern __real_asm64_read
global __wrap_asm64_read

section .data
    calls   dq 0
    first   db "AB"
    third   db "CD"

section .text

; ssize_t __wrap_asm64_read(int fd, void *buf, size_t n)
__wrap_asm64_read:
    test edi, edi
    jnz  __real_asm64_read
    mov  rax, [calls]
    inc  qword [calls]
    lea  r8, [first]
    cmp  rax, 0
    je   .two_bytes
    lea  r8, [third]
    cmp  rax, 2
    je   .two_bytes
    xor  eax, eax               ; end of file
    ret
.two_bytes:                     ; copy min(2, n) bytes from R8 to the buffer
    mov  rcx, rdx
    cmp  rcx, 2
    jbe  .copy
    mov  ecx, 2
.copy:
    mov  rax, rcx
    mov  rdi, rsi               ; destination: the caller's buffer
    mov  rsi, r8
    rep  movsb
    ret

section .note.GNU-stack noalloc noexec nowrite progbits
