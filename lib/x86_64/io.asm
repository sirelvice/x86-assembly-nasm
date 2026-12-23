; lib/x86_64/io.asm - reliable unbuffered I/O on file descriptors.
;
; These routines add what the raw wrappers in sys.asm leave out: retrying
; after EINTR, continuing after partial transfers and treating a write of
; zero bytes as an error. Results are a count or a negated errno.
;
; Stack alignment: on entry RSP is 8 bytes past a 16-byte boundary (the
; return address). Each routine below pushes an odd number of registers, so
; RSP is 16-byte aligned again at its own calls.

default rel
%define ASM64_IMPLEMENTATION
%include "linux64.inc"
%include "asm64.inc"

extern asm64_sys_read
extern asm64_sys_write
extern asm64_sys_pread

global asm64_read
global asm64_read_full
global asm64_write_all
global asm64_pread_full

section .text

; ssize_t asm64_read(int fd, void *buf, size_t n)
; One read(2), retried while it fails with EINTR. Returns the bytes read
; (0 at end of file, possibly fewer than n) or a negated errno.
asm64_read:
    push rbx
    push r12
    push r13
    mov  rbx, rdi
    mov  r12, rsi
    mov  r13, rdx
.retry:
    mov  rdi, rbx
    mov  rsi, r12
    mov  rdx, r13
    call asm64_sys_read
    cmp  rax, -EINTR
    je   .retry
    pop  r13
    pop  r12
    pop  rbx
    ret

; ssize_t asm64_read_full(int fd, void *buf, size_t n)
; Reads until n bytes have arrived or end of file. Returns the total (less
; than n only at end of file) or a negated errno if any read fails; bytes
; stored before a failure stay in buf but are not counted.
asm64_read_full:
    push rbx
    push r12
    push r13
    push r14
    sub  rsp, 8                 ; four pushes leave RSP misaligned by 8
    mov  rbx, rdi
    mov  r12, rsi               ; next free byte
    mov  r13, rdx               ; bytes still wanted
    xor  r14d, r14d             ; total
.next:
    test r13, r13
    jz   .done
    mov  rdi, rbx
    mov  rsi, r12
    mov  rdx, r13
    call asm64_read
    test rax, rax
    js   .return
    jz   .done                  ; end of file
    add  r12, rax
    sub  r13, rax
    add  r14, rax
    jmp  .next
.done:
    mov  rax, r14
.return:
    add  rsp, 8
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

; ssize_t asm64_write_all(int fd, const void *buf, size_t n)
; Writes all n bytes, continuing after partial writes and retrying on EINTR.
; Returns 0, or a negated errno. A write that makes no progress returns
; -EIO instead of looping forever.
asm64_write_all:
    push rbx
    push r12
    push r13
    mov  rbx, rdi
    mov  r12, rsi
    mov  r13, rdx
.next:
    test r13, r13
    jz   .done
    mov  rdi, rbx
    mov  rsi, r12
    mov  rdx, r13
    call asm64_sys_write
    cmp  rax, -EINTR
    je   .next
    test rax, rax
    js   .return
    jz   .no_progress
    add  r12, rax
    sub  r13, rax
    jmp  .next
.no_progress:
    mov  rax, -EIO
    jmp  .return
.done:
    xor  eax, eax
.return:
    pop  r13
    pop  r12
    pop  rbx
    ret

; ssize_t asm64_pread_full(int fd, void *buf, size_t n, off_t offset)
; Reads n bytes starting at offset with pread(2), joining partial reads and
; retrying EINTR, without moving the file position. Returns the total (less
; than n only at end of file) or a negated errno.
asm64_pread_full:
    push rbx
    push r12
    push r13
    push r14
    push r15                    ; five pushes: RSP aligned
    mov  rbx, rdi
    mov  r12, rsi               ; next free byte
    mov  r13, rdx               ; bytes still wanted
    mov  r14, rcx               ; file offset of the next byte
    xor  r15d, r15d             ; total
.next:
    test r13, r13
    jz   .done
    mov  rdi, rbx
    mov  rsi, r12
    mov  rdx, r13
    mov  rcx, r14
    call asm64_sys_pread
    cmp  rax, -EINTR
    je   .next
    test rax, rax
    js   .return
    jz   .done
    add  r12, rax
    sub  r13, rax
    add  r14, rax
    add  r15, rax
    jmp  .next
.done:
    mov  rax, r15
.return:
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbx
    ret

section .note.GNU-stack noalloc noexec nowrite progbits
