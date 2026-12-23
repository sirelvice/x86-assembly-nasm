; tests/lib/harness.asm - support routines for the libasm32 unit tests.
; See harness.inc. These routines follow the cdecl convention and use raw
; system calls, so a broken library routine cannot hide its own failure.

%include "linux32.inc"
%include "asm32.inc"

%define SYS_MPROTECT    125
%define SYS_MMAP2       192
%define PAGE_SIZE       4096
%define PROT_NONE       0
%define PROT_READ_WRITE 3
%define MAP_PRIVATE_ANONYMOUS 0x22
%define EFLAGS_DF       0x400

%define CANARY_EBX 0xB0B0B0B0
%define CANARY_ESI 0x51515151
%define CANARY_EDI 0xD1D1D1D1
%define CANARY_EBP 0xEBEBEBEB

global t_report
global t_check_abi
global t_bytes_eq
global t_bytes_all
global t_guard_page
global t_finish
global t_saved

section .rodata
    s_ok        db "ok - "
    s_ok_len    equ $ - s_ok
    s_not_ok    db "not ok - "
    s_not_ok_len equ $ - s_not_ok
    s_abi       db "calling convention: "
    s_abi_len   equ $ - s_abi
    s_newline   db 10
    s_passed    db "# passed: "
    s_passed_len equ $ - s_passed
    s_failed    db "# failed: "
    s_failed_len equ $ - s_failed
    s_mmap      db "harness: cannot map guard pages", 10
    s_mmap_len  equ $ - s_mmap

section .bss
    t_saved     resd 8
    passed      resd 1
    failed      resd 1
    num_buf     resb 12

section .text

; write(STDOUT, buf, len); errors are ignored (the runner sees missing lines)
write_out:
    push ebx
    mov  eax, SYS_WRITE
    mov  ebx, STDOUT
    mov  ecx, [esp+8]
    mov  edx, [esp+12]
    int  0x80
    pop  ebx
    ret

; void t_report(int ok, const char *msg, int len)
t_report:
    push ebp
    mov  ebp, esp
    cmp  dword [ebp+8], 0
    je   .fail
    inc  dword [passed]
    push s_ok_len
    push s_ok
    jmp  .write
.fail:
    inc  dword [failed]
    push s_not_ok_len
    push s_not_ok
.write:
    call write_out
    add  esp, 8
    push dword [ebp+16]
    push dword [ebp+12]
    call write_out
    add  esp, 8
    push 1
    push s_newline
    call write_out
    add  esp, 8
    pop  ebp
    ret

; void t_check_abi(const char *name, int len)
; Compares the registers CCALL captured in t_saved with the canaries and
; reports one check, "ok - calling convention: <name>".
t_check_abi:
    push ebp
    mov  ebp, esp
    xor  eax, eax               ; 0 = some register was not preserved
    cmp  dword [t_saved + 0], CANARY_EBX
    jne  .report
    cmp  dword [t_saved + 4], CANARY_ESI
    jne  .report
    cmp  dword [t_saved + 8], CANARY_EDI
    jne  .report
    cmp  dword [t_saved + 12], CANARY_EBP
    jne  .report
    mov  ecx, [t_saved + 16]
    cmp  ecx, [t_saved + 24]    ; ESP balanced
    jne  .report
    test dword [t_saved + 20], EFLAGS_DF
    jnz  .report
    inc  eax
.report:
    cmp  eax, 0
    je   .fail
    inc  dword [passed]
    push s_ok_len
    push s_ok
    jmp  .write
.fail:
    inc  dword [failed]
    push s_not_ok_len
    push s_not_ok
.write:
    call write_out
    add  esp, 8
    push s_abi_len
    push s_abi
    call write_out
    add  esp, 8
    push dword [ebp+12]
    push dword [ebp+8]
    call write_out
    add  esp, 8
    push 1
    push s_newline
    call write_out
    add  esp, 8
    pop  ebp
    ret

; int t_bytes_eq(const void *a, const void *b, int n): 1 if equal, else 0
t_bytes_eq:
    push esi
    push edi
    mov  esi, [esp+12]
    mov  edi, [esp+16]
    mov  ecx, [esp+20]
    mov  eax, 1
.next:
    test ecx, ecx
    jz   .done
    mov  dl, [esi]
    cmp  dl, [edi]
    jne  .differ
    inc  esi
    inc  edi
    dec  ecx
    jmp  .next
.differ:
    xor  eax, eax
.done:
    pop  edi
    pop  esi
    ret

; int t_bytes_all(const void *p, int value, int n): 1 if every byte is value
t_bytes_all:
    mov  ecx, [esp+4]
    mov  edx, [esp+8]
    mov  eax, [esp+12]
.next:
    test eax, eax
    jz   .yes
    cmp  [ecx], dl
    jne  .no
    inc  ecx
    dec  eax
    jmp  .next
.yes:
    mov  eax, 1
    ret
.no:
    xor  eax, eax
    ret

; void *t_guard_page(void)
; Returns a readable and writable page that is immediately followed by an
; inaccessible page, so any access past its last byte raises SIGSEGV.
; Exits with status 99 if the pages cannot be mapped.
t_guard_page:
    push ebx
    push esi
    push edi
    push ebp
    mov  eax, SYS_MMAP2
    xor  ebx, ebx               ; addr: let the kernel choose
    mov  ecx, 2 * PAGE_SIZE
    mov  edx, PROT_READ_WRITE
    mov  esi, MAP_PRIVATE_ANONYMOUS
    mov  edi, -1                ; fd
    xor  ebp, ebp               ; offset in pages
    int  0x80
    cmp  eax, -4096
    jae  .fail                  ; -4095..-1 are errors
    mov  esi, eax
    lea  ebx, [eax + PAGE_SIZE]
    mov  eax, SYS_MPROTECT
    mov  ecx, PAGE_SIZE
    mov  edx, PROT_NONE
    int  0x80
    test eax, eax
    jnz  .fail
    mov  eax, esi
    pop  ebp
    pop  edi
    pop  esi
    pop  ebx
    ret
.fail:
    push s_mmap_len
    push s_mmap
    call write_out
    mov  eax, SYS_EXIT
    mov  ebx, 99
    int  0x80

; void print_count(const char *label, unsigned n): prints "<label><n>\n".
; Both labels have the same length.
print_count:
    push ebp
    mov  ebp, esp
    push s_passed_len
    push dword [ebp+8]
    call write_out
    add  esp, 8
    push num_buf
    push dword [ebp+12]
    call asm32_format_uint32    ; EAX = digit count
    add  esp, 8
    mov  byte [num_buf + eax], 10
    inc  eax
    push eax
    push num_buf
    call write_out
    add  esp, 8
    pop  ebp
    ret

; Jumped to at the end of a test program. Prints the counts and exits with
; 0 if every check passed, otherwise 1.
t_finish:
    push dword [passed]
    push s_passed
    call print_count
    add  esp, 8
    push dword [failed]
    push s_failed
    call print_count
    add  esp, 8
    mov  eax, SYS_EXIT
    xor  ebx, ebx
    cmp  dword [failed], 0
    jne  .bad
    cmp  dword [passed], 0
    jne  .exit
.bad:
    mov  ebx, 1
.exit:
    int  0x80

section .note.GNU-stack noalloc noexec nowrite progbits
