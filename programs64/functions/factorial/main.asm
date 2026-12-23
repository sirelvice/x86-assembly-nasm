; Program (x86-64): recursive factorial with checked multiplication
;
; Usage: factorial N
; Prints "N! = <value>". N is a decimal number from 0 to 1000; 21! and above
; do not fit in a signed 64-bit integer and are reported as overflow.
;
; What it shows:
; - AMD64 System V calls: arguments in RDI and RSI, the result in RAX,
;   callee-saved RBX and R12 kept across calls, a local variable on the stack
; - stack alignment: RSP must be a multiple of 16 at every `call`. On entry
;   to a function RSP is 8 past a multiple of 16 (the return address), so a
;   function that calls others must move RSP by 8, 24, 40, ... bytes in total
;   before it calls. factorial pushes two registers and reserves 8 bytes:
;   8 + 16 + 8 = 32. check_alignment verifies this in every frame and stops
;   the program if it ever fails.
;
; Exit status: 0 success; 1 usage, invalid number or N out of range;
; 2 overflow; 3 write failure; 4 misaligned stack (a bug).

default rel
%include "asm64.inc"

%define MAX_N 1000

section .rodata
    usage       db "usage: factorial N", 10
    usage_len   equ $ - usage
    err_num     db "error: invalid number", 10
    err_num_len equ $ - err_num
    err_range   db "error: number out of range", 10
    err_range_len equ $ - err_range
    err_align   db "error: misaligned stack", 10
    err_align_len equ $ - err_align
    bang        db "! = "
    bang_len    equ $ - bang

section .bss
    n           resq 1
    result      resq 1
    line        resb 2 * ASM64_INT64_TEXT_MAX + 8

section .text
    global _start

; void check_alignment(void)
; At entry RSP + 8 must be a multiple of 16; otherwise exit with status 4.
check_alignment:
    lea  rax, [rsp + 8]
    test al, 15
    jnz  .misaligned
    ret
.misaligned:
    lea  rdi, [err_align]
    mov  esi, err_align_len
    mov  edx, 4
    jmp  asm64_die              ; does not return

; int factorial(uint64_t n, int64_t *out)
; Returns ASM64_OK with n! in *out, or ASM64_E_OVERFLOW.
;
; Frame after the prologue (RSP is 16-byte aligned):
;   [rsp + 24] return address
;   [rsp + 16] saved RBX
;   [rsp + 8]  saved R12
;   [rsp]      local: (n - 1)!
factorial:
    push rbx
    push r12
    sub  rsp, 8
    mov  rbx, rdi               ; n, needed after the recursive call
    mov  r12, rsi               ; out
    call check_alignment
    cmp  rbx, 1
    ja   .recurse
    mov  qword [r12], 1         ; 0! = 1! = 1
    xor  eax, eax
    jmp  .return
.recurse:
    lea  rdi, [rbx - 1]
    mov  rsi, rsp               ; &local
    call factorial
    test eax, eax
    jnz  .return                ; pass the overflow up
    mov  rdi, [rsp]             ; (n - 1)!
    mov  rsi, rbx
    mov  rdx, r12
    call asm64_mul_i64          ; *out = (n - 1)! * n, checked
.return:
    add  rsp, 8
    pop  r12
    pop  rbx
    ret

_start:
    cmp  qword [rsp], 2         ; argc
    jne  .usage
    mov  rbx, [rsp + 16]        ; argv[1]
    mov  rdi, rbx
    call asm64_strlen
    mov  rdi, rbx
    mov  rsi, rax
    lea  rdx, [n]
    call asm64_parse_u64
    cmp  eax, ASM64_PARSE_INVALID
    je   .invalid
    test eax, eax
    jnz  .range
    cmp  qword [n], MAX_N
    ja   .range

    mov  rdi, [n]
    lea  rsi, [result]
    call factorial
    mov  edi, eax
    call asm64_check_arith_or_die

    ; line = "<n>! = <result>\n"
    mov  rdi, [n]
    lea  rsi, [line]
    call asm64_format_u64
    mov  rbx, rax               ; length so far
    lea  rdi, [line + rbx]
    lea  rsi, [bang]
    mov  edx, bang_len
    call asm64_memcpy
    add  rbx, bang_len
    mov  rdi, [result]
    lea  rsi, [line + rbx]
    call asm64_format_i64
    add  rbx, rax
    lea  rax, [line]
    mov  byte [rax + rbx], 10
    lea  rdi, [line]
    lea  rsi, [rbx + 1]
    call asm64_write_or_die
    xor  edi, edi
    call asm64_exit

.usage:
    lea  rdi, [usage]
    mov  esi, usage_len
    mov  edx, ASM64_EXIT_INPUT
    call asm64_die
.invalid:
    lea  rdi, [err_num]
    mov  esi, err_num_len
    mov  edx, ASM64_EXIT_INPUT
    call asm64_die
.range:
    lea  rdi, [err_range]
    mov  esi, err_range_len
    mov  edx, ASM64_EXIT_INPUT
    call asm64_die

section .note.GNU-stack noalloc noexec nowrite progbits
