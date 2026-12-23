; Program (x86-64): print the command-line arguments
;
; Usage: args [ARG]...
; Prints "argc = N" and then "argv[i] = <text>" for every argument after the
; program name.
;
; At _start the kernel has placed the arguments on the stack:
;   [rsp]            argc
;   [rsp + 8]        argv[0]   (pointer to the program name)
;   [rsp + 8 + 8*i]  argv[i]
;   [rsp + 8 + 8*argc]  0      (end of argv, followed by the environment)
; Each argv[i] points to a NUL-terminated string. RSP is 16-byte aligned at
; _start, so calls made directly from here are correctly aligned.
;
; Output goes through a buffered writer (one write(2) for the whole output
; in most cases), so it must be flushed before exiting.
;
; Exit status: 0 success; 3 write failure.

default rel
%include "asm64.inc"

section .rodata
    argc_msg    db "argc = "
    argc_len    equ $ - argc_msg
    argv_msg    db "argv["
    argv_len    equ $ - argv_msg
    close_msg   db "] = "
    close_len   equ $ - close_msg
    newline     db 10
    err_write   db "error: write failed", 10
    err_write_len equ $ - err_write

section .bss
    writer      resb ASM64_WRITER_SIZE
    out_buf     resb 4096
    num         resb ASM64_INT64_TEXT_MAX

section .text
    global _start

; put(data, len): append to the writer, or exit on a write error.
; A leaf-to-library function: one push keeps RSP aligned for its call.
put:
    push rbx
    mov  rdx, rsi
    mov  rsi, rdi
    lea  rdi, [writer]
    call asm64_writer_write
    test rax, rax
    jnz  write_failed
    pop  rbx
    ret

; put_number(value): append the unsigned decimal text of value
put_number:
    sub  rsp, 8                 ; entry RSP is 8 past alignment
    lea  rsi, [num]
    call asm64_format_u64       ; RDI = value; RAX = length
    lea  rdi, [num]
    mov  rsi, rax
    call put
    add  rsp, 8
    ret

_start:
    mov  r12, [rsp]             ; argc (callee-saved, survives the calls)
    lea  r13, [rsp + 8]         ; argv
    lea  rdi, [writer]
    mov  esi, 1                 ; stdout
    lea  rdx, [out_buf]
    mov  ecx, 4096
    call asm64_writer_init

    lea  rdi, [argc_msg]
    mov  esi, argc_len
    call put
    mov  rdi, r12
    call put_number
    lea  rdi, [newline]
    mov  esi, 1
    call put

    mov  r14d, 1                ; i
.next:
    cmp  r14, r12
    jae  .done
    lea  rdi, [argv_msg]
    mov  esi, argv_len
    call put
    mov  rdi, r14
    call put_number
    lea  rdi, [close_msg]
    mov  esi, close_len
    call put
    mov  rdi, [r13 + 8*r14]     ; argv[i]
    call asm64_strlen
    mov  rdi, [r13 + 8*r14]
    mov  rsi, rax
    call put
    lea  rdi, [newline]
    mov  esi, 1
    call put
    inc  r14
    jmp  .next
.done:
    lea  rdi, [writer]
    call asm64_writer_flush
    test rax, rax
    jnz  write_failed
    xor  edi, edi
    call asm64_exit

write_failed:
    lea  rdi, [err_write]
    mov  esi, err_write_len
    mov  edx, ASM64_EXIT_IO
    call asm64_die

section .note.GNU-stack noalloc noexec nowrite progbits
