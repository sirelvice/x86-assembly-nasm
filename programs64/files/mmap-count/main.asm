; Program (x86-64): count bytes and lines of a file through mmap
;
; Usage: mmap-count PATH
; Prints "bytes = N" and "lines = M", where M is the number of newline bytes
; (as wc -l counts).
;
; Steps and resource ownership:
;   1. open the file                    -> descriptor, must be closed
;   2. lseek(fd, 0, SEEK_END)           -> file size
;   3. mmap(size, PROT_READ, MAP_PRIVATE) -> mapping, must be unmapped
;   4. close the descriptor: the mapping keeps its own reference to the file
;   5. scan the mapping with asm64_memchr
;   6. munmap
; An empty file is not mapped, because mmap rejects a length of 0.
;
; Exit status: 0 success; 1 usage; 3 open, seek, map, close, unmap or write
; failure.

default rel
%include "asm64.inc"

section .rodata
    usage       db "usage: mmap-count PATH", 10
    usage_len   equ $ - usage
    e_open      db "error: cannot open file"
    e_open_len  equ $ - e_open
    e_seek      db "error: cannot get file size"
    e_seek_len  equ $ - e_seek
    e_map       db "error: cannot map file"
    e_map_len   equ $ - e_map
    e_close     db "error: close failed"
    e_close_len equ $ - e_close
    e_unmap     db "error: unmap failed"
    e_unmap_len equ $ - e_unmap
    bytes_msg   db "bytes = "
    bytes_len   equ $ - bytes_msg
    lines_msg   db "lines = "
    lines_len   equ $ - lines_msg

section .bss
    out_text    resb 64

section .text
    global _start

; R12 = size, R13 = mapping address, R14 = line count, RBX = fd
_start:
    cmp  qword [rsp], 2
    jne  .usage
    mov  rdi, [rsp + 16]
    mov  esi, ASM64_O_RDONLY | ASM64_O_CLOEXEC
    xor  edx, edx
    call asm64_sys_open
    test rax, rax
    js   .open_failed
    mov  rbx, rax

    mov  edi, ebx
    xor  esi, esi
    mov  edx, ASM64_SEEK_END
    call asm64_sys_lseek
    test rax, rax
    js   .seek_failed
    mov  r12, rax
    xor  r14d, r14d
    xor  r13d, r13d
    test r12, r12
    jz   .close                 ; nothing to map

    xor  edi, edi               ; let the kernel choose the address
    mov  rsi, r12
    mov  edx, ASM64_PROT_READ
    mov  ecx, ASM64_MAP_PRIVATE
    mov  r8d, ebx
    xor  r9d, r9d               ; offset 0
    call asm64_sys_mmap
    cmp  rax, -4095
    jae  .map_failed
    mov  r13, rax

.close:
    mov  edi, ebx
    call asm64_sys_close
    test rax, rax
    jnz  .close_failed
    test r13, r13
    jz   .print

    ; count newlines: RBX = next byte to search, R15 = end of the mapping
    mov  rbx, r13
    lea  r15, [r13 + r12]
.search:
    mov  rdi, rbx
    mov  esi, 10
    mov  rdx, r15
    sub  rdx, rbx
    call asm64_memchr
    test rax, rax
    jz   .unmap
    inc  r14
    lea  rbx, [rax + 1]
    jmp  .search
.unmap:
    mov  rdi, r13
    mov  rsi, r12
    call asm64_sys_munmap
    test rax, rax
    jnz  .unmap_failed

.print:
    lea  rdi, [bytes_msg]
    mov  esi, bytes_len
    mov  rdx, r12
    call print_count
    lea  rdi, [lines_msg]
    mov  esi, lines_len
    mov  rdx, r14
    call print_count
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
.seek_failed:
    lea  rdi, [e_seek]
    mov  esi, e_seek_len
    jmp  .die
.map_failed:
    lea  rdi, [e_map]
    mov  esi, e_map_len
    jmp  .die
.close_failed:
    lea  rdi, [e_close]
    mov  esi, e_close_len
    jmp  .die
.unmap_failed:
    lea  rdi, [e_unmap]
    mov  esi, e_unmap_len
.die:
    mov  rdx, rax
    mov  ecx, ASM64_EXIT_IO
    call asm64_die_errno

; print_count(label, len, value): writes "<label><value>\n" to stdout
print_count:
    push rbx
    push r12
    push r13                    ; three pushes: RSP aligned for the calls
    mov  r12, rsi
    mov  r13, rdx
    mov  rsi, rdi
    lea  rdi, [out_text]
    mov  rdx, r12
    call asm64_memcpy
    mov  rdi, r13
    lea  rsi, [out_text + r12]
    call asm64_format_u64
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
