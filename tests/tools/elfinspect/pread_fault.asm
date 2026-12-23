; tests/tools/elfinspect/pread_fault.asm - test double for asm64_pread_full.
;
; Linked into test builds of elfinspect with ld --wrap=asm64_pread_full.
; Reads at offset 0 (the ELF header) reach the real routine; every later
; read fails:
; - built with -DFAULT_SHORT, it returns one byte less than requested, as if
;   the file had been truncated after it was opened;
; - built with -DFAULT_EIO, it returns -EIO.

default rel

%define EIO 5

extern __real_asm64_pread_full
global __wrap_asm64_pread_full

section .text

; ssize_t __wrap_asm64_pread_full(int fd, void *buf, size_t n, off_t offset)
__wrap_asm64_pread_full:
    test rcx, rcx
    jz   __real_asm64_pread_full
%ifdef FAULT_EIO
    mov  rax, -EIO
    ret
%else
    test rdx, rdx
    jz   __real_asm64_pread_full
    dec  rdx
    jmp  __real_asm64_pread_full
%endif

section .note.GNU-stack noalloc noexec nowrite progbits
