; lib/x86_64/sys.asm - thin wrappers for Linux x86-64 system calls.
;
; Each wrapper issues exactly one system call and returns the kernel's
; result unchanged: a non-negative value on success, or a negated errno
; (-4095 .. -1) on failure. Nothing is retried; asm64_read, asm64_read_full
; and asm64_write_all in io.asm add EINTR retries and partial-transfer loops.
;
; The System V function argument registers match the system call registers
; except for the fourth: functions receive it in RCX, the kernel expects it in
; R10 (`syscall` itself overwrites RCX and R11). asm64_sys_pread and
; asm64_sys_mmap move it.

default rel
%define ASM64_IMPLEMENTATION
%include "linux64.inc"
%include "asm64.inc"

global asm64_sys_read
global asm64_sys_write
global asm64_sys_pread
global asm64_sys_fstat
global asm64_sys_open
global asm64_sys_close
global asm64_sys_lseek
global asm64_sys_mmap
global asm64_sys_munmap
global asm64_exit

section .text

; ssize_t asm64_sys_read(int fd, void *buf, size_t n)
asm64_sys_read:
    mov  eax, SYS64_READ
    syscall
    ret

; ssize_t asm64_sys_write(int fd, const void *buf, size_t n)
asm64_sys_write:
    mov  eax, SYS64_WRITE
    syscall
    ret

; ssize_t asm64_sys_pread(int fd, void *buf, size_t n, off_t offset)
; Reads at offset without moving the file position.
asm64_sys_pread:
    mov  r10, rcx               ; fourth argument: RCX for functions, R10 for syscall
    mov  eax, SYS64_PREAD64
    syscall
    ret

; int asm64_sys_fstat(int fd, struct stat *st)
; Fills ASM64_STAT_SIZE bytes; see the ASM64_STAT_* offsets in asm64.inc.
asm64_sys_fstat:
    mov  eax, SYS64_FSTAT
    syscall
    ret

; int asm64_sys_open(const char *path, int flags, int mode)
; Returns a new file descriptor, which the caller must close.
asm64_sys_open:
    mov  eax, SYS64_OPEN
    syscall
    ret

; int asm64_sys_close(int fd)
; Not retried on EINTR: Linux releases the descriptor even then, and a retry
; could close a descriptor another part of the program has just opened.
asm64_sys_close:
    mov  eax, SYS64_CLOSE
    syscall
    ret

; off_t asm64_sys_lseek(int fd, off_t offset, int whence)
; Returns the new offset from the start of the file.
asm64_sys_lseek:
    mov  eax, SYS64_LSEEK
    syscall
    ret

; void *asm64_sys_mmap(void *addr, size_t len, int prot, int flags, int fd,
;                      off_t offset)
; Returns the mapping address, or a negated errno (test with
; `cmp rax, -4095` / `jae error`). The caller must asm64_sys_munmap it.
asm64_sys_mmap:
    mov  r10, rcx               ; fourth argument: RCX for functions, R10 for syscall
    mov  eax, SYS64_MMAP
    syscall
    ret

; int asm64_sys_munmap(void *addr, size_t len)
asm64_sys_munmap:
    mov  eax, SYS64_MUNMAP
    syscall
    ret

; void asm64_exit(int status) - does not return
; Ends the process with exit(2). Buffered writers are not flushed.
asm64_exit:
    mov  eax, SYS64_EXIT
    syscall

section .note.GNU-stack noalloc noexec nowrite progbits
