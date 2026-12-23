; programs/control-flow/pass-fail/main.asm
; Goal: Determine PASS or FAIL for a score (PASS if score >= 40)
; Teaches: cmp, conditional jumps, sys_write, sys_exit
;
; `jl` is a signed comparison, so a negative score correctly FAILs.
; To try another score, edit SCORE below or override it when assembling
; (nasm ... -DSCORE=39).
;
; Build (standalone, from this directory):
;   nasm -f elf32 main.asm -o main.o
;   ld -m elf_i386 -o main main.o
; or from the repository root: make
; Run:
;   ./main

%ifndef SCORE
%define SCORE 55
%endif

section .data
    score     dd SCORE

    pass_msg  db "PASS", 10
    pass_len  equ $ - pass_msg

    fail_msg  db "FAIL", 10
    fail_len  equ $ - fail_msg

section .text
    global _start

_start:
    mov eax, [score]
    cmp eax, 40
    jl  print_fail

print_pass:
    mov eax, 4
    mov ebx, 1
    mov ecx, pass_msg
    mov edx, pass_len
    int 0x80
    jmp exit_program

print_fail:
    mov eax, 4
    mov ebx, 1
    mov ecx, fail_msg
    mov edx, fail_len
    int 0x80

exit_program:
    mov eax, 1
    xor ebx, ebx
    int 0x80

; Mark the stack non-executable. Without this note ld emits no PT_GNU_STACK
; header and the kernel maps the stack and data as executable.
section .note.GNU-stack noalloc noexec nowrite progbits
