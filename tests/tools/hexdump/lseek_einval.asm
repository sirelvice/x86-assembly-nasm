; tests/tools/hexdump/lseek_einval.asm - test double for asm64_sys_lseek.
;
; Linked into a test build of hexdump with ld --wrap=asm64_sys_lseek:
; - every SEEK_SET fails with -EINVAL, as for an offset beyond a file
;   system's size limit or for an input that rejects seeking;
; - on descriptor 0 (standard input) every lseek fails with -EINVAL, so a
;   test can make the size unknown as well;
; - other calls reach the real asm64_sys_lseek.

default rel

%define SEEK_SET 0
%define EINVAL   22

extern __real_asm64_sys_lseek
global __wrap_asm64_sys_lseek

section .text

; off_t __wrap_asm64_sys_lseek(int fd, off_t offset, int whence)
__wrap_asm64_sys_lseek:
    test edi, edi
    jz   .fail
    cmp  edx, SEEK_SET
    je   .fail
    jmp  __real_asm64_sys_lseek
.fail:
    mov  rax, -EINVAL
    ret

section .note.GNU-stack noalloc noexec nowrite progbits
