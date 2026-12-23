; lib/x86_64/runtime.asm - error reporting for programs that cannot continue.
;
; Each "die" routine writes one line on stderr (a failure to write it cannot
; be reported) and exits with the given status. Buffered writers are not
; flushed; flush them first if their output matters.

default rel
%define ASM64_IMPLEMENTATION
%include "linux64.inc"
%include "asm64.inc"

extern asm64_write_all
extern asm64_exit

global asm64_die
global asm64_die_errno
global asm64_errno_text
global asm64_write_or_die
global asm64_check_arith_or_die

section .rodata
    sep         db ": "
    newline     db 10
    err_write   db "error: write failed", 10
    err_write_len equ $ - err_write
    err_div0    db "error: division by zero", 10
    err_div0_len equ $ - err_div0
    err_ovf     db "error: arithmetic overflow", 10
    err_ovf_len equ $ - err_ovf

; errno texts: a table of 24-byte (errno, text, length) entries ending with
; errno 0. The texts go to .rodata and the entries to their own section, so
; the entries stay contiguous.
%macro ERRNO_TEXT 2
[section .rodata]
%%text db %2
%%len equ $ - %%text
[section .rodata.errno]
    dq %1, %%text, %%len
%endmacro

section .rodata.errno progbits alloc noexec nowrite align=8
errno_table:
    ERRNO_TEXT 1,  "operation not permitted"
    ERRNO_TEXT 2,  "no such file or directory"
    ERRNO_TEXT 4,  "interrupted system call"
    ERRNO_TEXT 5,  "input/output error"
    ERRNO_TEXT 9,  "bad file descriptor"
    ERRNO_TEXT 12, "out of memory"
    ERRNO_TEXT 13, "permission denied"
    ERRNO_TEXT 14, "bad address"
    ERRNO_TEXT 17, "file exists"
    ERRNO_TEXT 19, "no such device"
    ERRNO_TEXT 20, "not a directory"
    ERRNO_TEXT 21, "is a directory"
    ERRNO_TEXT 22, "invalid argument"
    ERRNO_TEXT 24, "too many open files"
    ERRNO_TEXT 27, "file too large"
    ERRNO_TEXT 28, "no space left on device"
    ERRNO_TEXT 29, "illegal seek"
    ERRNO_TEXT 32, "broken pipe"
    ERRNO_TEXT 36, "file name too long"
    ERRNO_TEXT 40, "too many levels of symbolic links"
    ERRNO_TEXT 75, "value too large for defined data type"
section .rodata.errno
    dq 0
section .rodata
    unknown     db "unknown error"
    unknown_len equ $ - unknown

section .text

; {const char *text, size_t len} asm64_errno_text(int64_t err)
; Returns a short description of an errno in RAX (pointer) and RDX (length).
; err may be the errno or its negation, as system calls return it. Unknown
; values give "unknown error". The text is static and not NUL-terminated.
asm64_errno_text:
    mov  rax, rdi
    neg  rax
    cmovs rax, rdi              ; RAX = |err|
    lea  rcx, [errno_table]
.next:
    mov  rdx, [rcx]
    test rdx, rdx
    jz   .unknown
    cmp  rdx, rax
    je   .found
    add  rcx, 24
    jmp  .next
.found:
    mov  rax, [rcx+8]
    mov  rdx, [rcx+16]
    ret
.unknown:
    lea  rax, [unknown]
    mov  edx, unknown_len
    ret

; void asm64_die(const char *msg, size_t len, int status) - does not return
asm64_die:
    sub  rsp, 8                 ; align RSP for the call
    mov  ebx, edx               ; never returns, so callee-saved RBX is free
    mov  rdx, rsi
    mov  rsi, rdi
    mov  edi, STDERR
    call asm64_write_all
    mov  edi, ebx
    call asm64_exit

; void asm64_die_errno(const char *what, size_t len, int64_t err, int status)
; Writes "<what>: <errno text>\n" to stderr and exits with status.
asm64_die_errno:
    sub  rsp, 8
    mov  rbx, rdx               ; err
    mov  r12d, ecx              ; status
    mov  rdx, rsi
    mov  rsi, rdi
    mov  edi, STDERR
    call asm64_write_all
    mov  edi, STDERR
    lea  rsi, [sep]
    mov  edx, 2
    call asm64_write_all
    mov  rdi, rbx
    call asm64_errno_text
    mov  rsi, rax
    mov  edi, STDERR
    call asm64_write_all        ; RDX = length from asm64_errno_text
    mov  edi, STDERR
    lea  rsi, [newline]
    mov  edx, 1
    call asm64_write_all
    mov  edi, r12d
    call asm64_exit

; void asm64_write_or_die(const void *buf, size_t len)
; Writes all of buf to stdout, or exits with ASM64_EXIT_IO.
asm64_write_or_die:
    sub  rsp, 8
    mov  rdx, rsi
    mov  rsi, rdi
    mov  edi, STDOUT
    call asm64_write_all
    test rax, rax
    jnz  .fail
    add  rsp, 8
    ret
.fail:
    lea  rdi, [err_write]
    mov  esi, err_write_len
    mov  edx, ASM64_EXIT_IO
    call asm64_die

; void asm64_check_arith_or_die(int status)
; Returns if status is ASM64_OK. Otherwise prints "error: division by zero"
; (ASM64_E_DIVZERO) or "error: arithmetic overflow" and exits with
; ASM64_EXIT_ARITH.
asm64_check_arith_or_die:
    test edi, edi
    jnz  .fail
    ret
.fail:
    sub  rsp, 8
    mov  edx, ASM64_EXIT_ARITH
    cmp  edi, ASM64_E_DIVZERO
    je   .div0
    lea  rdi, [err_ovf]
    mov  esi, err_ovf_len
    call asm64_die
.div0:
    lea  rdi, [err_div0]
    mov  esi, err_div0_len
    call asm64_die

section .note.GNU-stack noalloc noexec nowrite progbits
