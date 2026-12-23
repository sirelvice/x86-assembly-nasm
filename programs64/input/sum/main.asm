; Program (x86-64): sum signed 64-bit integers, one per line
;
; Reads lines from stdin until end of input and prints "count = N" and
; "sum = S". Each line must be one integer (optional sign, digits, at most
; 32 bytes); "\r\n" line endings are accepted.
;
; Input is read through the buffered reader (asm64_read_line), which handles
; input arriving in any pieces: several lines per read(2) from a file or
; pipe, or one line per read(2) from a terminal. The sum is checked with
; asm64_add_i64.
;
; Exit status: 0 success; 1 invalid number, number out of range or line too
; long; 2 overflow; 3 read or write failure.

default rel
%include "asm64.inc"

%define LINE_MAX 32

section .rodata
    count_msg   db "count = "
    count_len   equ $ - count_msg
    sum_msg     db "sum = "
    sum_len     equ $ - sum_msg
    e_num       db "error: invalid number", 10
    e_num_len   equ $ - e_num
    e_range     db "error: number out of range", 10
    e_range_len equ $ - e_range
    e_long      db "error: input line too long", 10
    e_long_len  equ $ - e_long
    e_read      db "error: read failed"
    e_read_len  equ $ - e_read

section .bss
    reader      resb ASM64_READER_SIZE
    in_buf      resb 4096
    line        resb LINE_MAX
    value       resq 1
    sum         resq 1
    out_text    resb 64

section .text
    global _start

_start:
    lea  rdi, [reader]
    xor  esi, esi               ; stdin
    lea  rdx, [in_buf]
    mov  ecx, 4096
    call asm64_reader_init
    xor  r12d, r12d             ; count

.next:
    lea  rdi, [reader]
    lea  rsi, [line]
    mov  edx, LINE_MAX
    call asm64_read_line
    cmp  rax, ASM64_RL_EOF
    je   .done
    cmp  rax, ASM64_RL_TOO_LONG
    je   .too_long
    cmp  rax, ASM64_RL_IO_ERROR
    je   .read_failed
    lea  rdi, [line]
    mov  rsi, rax
    lea  rdx, [value]
    call asm64_parse_i64
    cmp  eax, ASM64_PARSE_INVALID
    je   .invalid
    test eax, eax
    jnz  .range
    mov  rdi, [sum]
    mov  rsi, [value]
    lea  rdx, [sum]
    call asm64_add_i64
    mov  edi, eax
    call asm64_check_arith_or_die
    inc  r12
    jmp  .next

.done:
    lea  rdi, [count_msg]
    mov  esi, count_len
    mov  rdx, r12
    lea  rcx, [asm64_format_u64]
    call print_value
    lea  rdi, [sum_msg]
    mov  esi, sum_len
    mov  rdx, [sum]
    lea  rcx, [asm64_format_i64]
    call print_value
    xor  edi, edi
    call asm64_exit

.too_long:
    lea  rdi, [e_long]
    mov  esi, e_long_len
    jmp  .die_input
.invalid:
    lea  rdi, [e_num]
    mov  esi, e_num_len
    jmp  .die_input
.range:
    lea  rdi, [e_range]
    mov  esi, e_range_len
.die_input:
    mov  edx, ASM64_EXIT_INPUT
    call asm64_die
.read_failed:
    lea  rdi, [e_read]
    mov  esi, e_read_len
    mov  rdx, [reader + ASM64_READER_ERROR]
    mov  ecx, ASM64_EXIT_IO
    call asm64_die_errno

; print_value(label, len, value, format): writes "<label><text>\n", where
; format is asm64_format_i64 or asm64_format_u64, called through RCX.
print_value:
    push rbx
    push r12
    push r13
    mov  r12, rsi
    mov  r13, rdx
    mov  rbx, rcx
    mov  rsi, rdi
    lea  rdi, [out_text]
    mov  rdx, r12
    call asm64_memcpy
    mov  rdi, r13
    lea  rsi, [out_text + r12]
    call rbx                    ; indirect call through a register
    lea  rbx, [r12 + rax]
    lea  rax, [out_text]
    mov  byte [rax + rbx], 10
    lea  rdi, [out_text]
    lea  rsi, [rbx + 1]
    call asm64_write_or_die
    pop  r13
    pop  r12
    pop  rbx
    ret

section .note.GNU-stack noalloc noexec nowrite progbits
