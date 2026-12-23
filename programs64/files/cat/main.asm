; Program (x86-64): copy a file to standard output
;
; Usage: cat PATH
; Reads the file in 64 KiB blocks and writes each block with
; asm64_write_all, which finishes partial writes (for example into a pipe).
;
; Resource handling: the descriptor from asm64_sys_open is owned by this
; program and closed before exiting on success. On an error the program
; exits at once and the kernel closes it.
;
; Exit status: 0 success; 1 usage; 3 open, read, write or close failure.
; Errors are reported as "error: cannot open file: <reason>" and similar.

default rel
%include "asm64.inc"

%define BLOCK 65536

section .rodata
    usage       db "usage: cat PATH", 10
    usage_len   equ $ - usage
    e_open      db "error: cannot open file"
    e_open_len  equ $ - e_open
    e_read      db "error: read failed"
    e_read_len  equ $ - e_read
    e_write     db "error: write failed"
    e_write_len equ $ - e_write
    e_close     db "error: close failed"
    e_close_len equ $ - e_close

section .bss
    block       resb BLOCK

section .text
    global _start

_start:
    cmp  qword [rsp], 2
    jne  .usage
    mov  rdi, [rsp + 16]        ; argv[1]
    mov  esi, ASM64_O_RDONLY | ASM64_O_CLOEXEC
    xor  edx, edx
    call asm64_sys_open
    test rax, rax
    js   .open_failed
    mov  rbx, rax               ; fd
.next:
    mov  edi, ebx
    lea  rsi, [block]
    mov  edx, BLOCK
    call asm64_read             ; retries EINTR; may return fewer bytes
    test rax, rax
    js   .read_failed
    jz   .eof
    mov  edi, 1
    lea  rsi, [block]
    mov  rdx, rax
    call asm64_write_all
    test rax, rax
    jnz  .write_failed
    jmp  .next
.eof:
    mov  edi, ebx
    call asm64_sys_close
    test rax, rax
    jnz  .close_failed
    xor  edi, edi
    call asm64_exit

.usage:
    lea  rdi, [usage]
    mov  esi, usage_len
    mov  edx, ASM64_EXIT_INPUT
    call asm64_die
.open_failed:
    lea  rdi, [e_open]
    mov  esi, e_open_len
    jmp  .die
.read_failed:
    lea  rdi, [e_read]
    mov  esi, e_read_len
    jmp  .die
.write_failed:
    lea  rdi, [e_write]
    mov  esi, e_write_len
    jmp  .die
.close_failed:
    lea  rdi, [e_close]
    mov  esi, e_close_len
.die:
    mov  rdx, rax               ; negated errno
    mov  ecx, ASM64_EXIT_IO
    call asm64_die_errno

section .note.GNU-stack noalloc noexec nowrite progbits
