; tests/lib64/harness.asm - support routines for the libasm64 unit tests.
; See harness.inc. They use raw system calls only, so a broken library
; routine cannot hide its own failure.

default rel
%include "linux64.inc"

%define PAGE_SIZE 4096
%define EFLAGS_DF 0x400

%define CANARY_RBX 0xB0B0B0B0B0B0B0B0
%define CANARY_RBP 0xEBEBEBEBEBEBEBEB
%define CANARY_R12 0x1212121212121212
%define CANARY_R13 0x1313131313131313
%define CANARY_R14 0x1414141414141414
%define CANARY_R15 0x1515151515151515

global t_report
global t_check_abi
global t_bytes_eq
global t_bytes_all
global t_guard_page
global t_finish
global t_saved
global t_ret

section .rodata
    s_ok        db "ok - "
    s_ok_len    equ $ - s_ok
    s_not_ok    db "not ok - "
    s_not_ok_len equ $ - s_not_ok
    s_abi       db "calling convention: "
    s_abi_len   equ $ - s_abi
    s_newline   db 10
    s_passed    db "# passed: "
    s_failed    db "# failed: "
    s_label_len equ 10
    s_mmap      db "harness: cannot map guard pages", 10
    s_mmap_len  equ $ - s_mmap

section .bss
    t_saved     resq 10
    t_ret       resq 2
    passed      resq 1
    failed      resq 1
    num_buf     resb 24

section .text

; write_out(buf, len): raw write to stdout, errors ignored
write_out:
    mov  rdx, rsi
    mov  rsi, rdi
    mov  edi, STDOUT
    mov  eax, SYS64_WRITE
    syscall
    ret

; begin_line(ok): counts the result and writes "ok - " or "not ok - "
begin_line:
    test edi, edi
    jz   .fail
    inc  qword [passed]
    lea  rdi, [s_ok]
    mov  esi, s_ok_len
    jmp  write_out
.fail:
    inc  qword [failed]
    lea  rdi, [s_not_ok]
    mov  esi, s_not_ok_len
    jmp  write_out

; void t_report(int ok, const char *msg, size_t len)
t_report:
    push rbx
    push r12
    mov  rbx, rsi
    mov  r12, rdx
    call begin_line
    mov  rdi, rbx
    mov  rsi, r12
    call write_out
    lea  rdi, [s_newline]
    mov  esi, 1
    call write_out
    pop  r12
    pop  rbx
    ret

; void t_check_abi(const char *name, size_t len)
t_check_abi:
    push rbx
    push r12
    mov  rbx, rdi
    mov  r12, rsi
    xor  edi, edi               ; 0 = a check failed
    mov  rax, CANARY_RBX
    cmp  [t_saved + 0], rax
    jne  .report
    mov  rax, CANARY_RBP
    cmp  [t_saved + 8], rax
    jne  .report
    mov  rax, CANARY_R12
    cmp  [t_saved + 16], rax
    jne  .report
    mov  rax, CANARY_R13
    cmp  [t_saved + 24], rax
    jne  .report
    mov  rax, CANARY_R14
    cmp  [t_saved + 32], rax
    jne  .report
    mov  rax, CANARY_R15
    cmp  [t_saved + 40], rax
    jne  .report
    mov  rax, [t_saved + 48]
    cmp  rax, [t_saved + 64]    ; RSP balanced
    jne  .report
    test qword [t_saved + 56], EFLAGS_DF
    jnz  .report
    inc  edi
.report:
    call begin_line
    lea  rdi, [s_abi]
    mov  esi, s_abi_len
    call write_out
    mov  rdi, rbx
    mov  rsi, r12
    call write_out
    lea  rdi, [s_newline]
    mov  esi, 1
    call write_out
    pop  r12
    pop  rbx
    ret

; int t_bytes_eq(const void *a, const void *b, size_t n): 1 if equal
t_bytes_eq:
    mov  eax, 1
.next:
    test rdx, rdx
    jz   .done
    mov  cl, [rdi]
    cmp  cl, [rsi]
    jne  .differ
    inc  rdi
    inc  rsi
    dec  rdx
    jmp  .next
.differ:
    xor  eax, eax
.done:
    ret

; int t_bytes_all(const void *p, int value, size_t n): 1 if every byte is value
t_bytes_all:
    mov  eax, 1
.next:
    test rdx, rdx
    jz   .done
    cmp  [rdi], sil
    jne  .no
    inc  rdi
    dec  rdx
    jmp  .next
.no:
    xor  eax, eax
.done:
    ret

; void *t_guard_page(void)
; Returns a writable page followed by an inaccessible page, so any access
; past its last byte raises SIGSEGV. Exits with status 99 on failure.
t_guard_page:
    xor  edi, edi
    mov  esi, 2 * PAGE_SIZE
    mov  edx, 3                 ; PROT_READ | PROT_WRITE
    mov  r10d, 0x22             ; MAP_PRIVATE | MAP_ANONYMOUS
    mov  r8, -1
    xor  r9d, r9d
    mov  eax, SYS64_MMAP
    syscall
    cmp  rax, -4095
    jae  .fail
    mov  r8, rax
    lea  rdi, [rax + PAGE_SIZE]
    mov  esi, PAGE_SIZE
    xor  edx, edx               ; PROT_NONE
    mov  eax, SYS64_MPROTECT
    syscall
    test rax, rax
    jnz  .fail
    mov  rax, r8
    ret
.fail:
    lea  rdi, [s_mmap]
    mov  esi, s_mmap_len
    call write_out
    mov  edi, 99
    mov  eax, SYS64_EXIT
    syscall

; print_count(label, n): writes "<label><n>\n"
print_count:
    push rbx
    mov  rbx, rsi
    mov  esi, s_label_len
    call write_out
    mov  rax, rbx
    lea  rsi, [num_buf + 23]
    mov  byte [rsi], 10
    mov  ecx, 10
.digit:
    xor  edx, edx
    div  rcx
    add  dl, '0'
    dec  rsi
    mov  [rsi], dl
    test rax, rax
    jnz  .digit
    mov  rdi, rsi
    lea  rsi, [num_buf + 24]
    sub  rsi, rdi
    call write_out
    pop  rbx
    ret

; Jumped to at the end of a test program.
t_finish:
    lea  rdi, [s_passed]
    mov  rsi, [passed]
    call print_count
    lea  rdi, [s_failed]
    mov  rsi, [failed]
    call print_count
    xor  edi, edi
    cmp  qword [failed], 0
    jne  .bad
    cmp  qword [passed], 0
    jne  .exit
.bad:
    mov  edi, 1
.exit:
    mov  eax, SYS64_EXIT
    syscall

section .note.GNU-stack noalloc noexec nowrite progbits
