; Program: Loop from 1 to 10
;
; Prints the numbers 1 to LAST (default 10), one per line, using a counted
; loop: initialise, test, body, increment, jump back.
;
; Concepts:
; - a loop built from cmp + conditional jump + jmp
; - keeping the counter in a callee-saved register (ESI) so the call in the
;   loop body cannot change it
; - converting each number to text (asm32_print_uint32_line, lib/x86/runtime.asm),
;   which is what makes "10" print as two digits
;
; To change the range, edit LAST below or override it when assembling
; (nasm ... -DLAST=3). LAST = 0 prints nothing.
;
; Build: make  (see docs/build-and-test.md; this program links libasm32.a)

%include "asm32.inc"

%ifndef LAST
%define LAST 10
%endif

section .text
    global _start

_start:
    mov esi, 1                  ; counter = 1

loop_test:
    cmp esi, LAST
    jg  loop_done               ; signed: stop once counter > LAST

    push esi                    ; value
    push 0                      ; prefix length (no prefix)
    push 0                      ; prefix pointer (unused)
    call asm32_print_uint32_line      ; prints the number and '\n'
    add esp, 12

    inc esi
    jmp loop_test

loop_done:
    mov eax, 1
    xor ebx, ebx
    int 0x80

; Mark the stack non-executable. Without this note ld emits no PT_GNU_STACK
; header and the kernel maps the stack and data as executable.
section .note.GNU-stack noalloc noexec nowrite progbits
