; A small position-independent object, linked with ld -shared into the
; shared object fixtures (tests/tools/elfinspect.sh).
section .text
global answer
answer:
    mov  eax, 42
    ret

section .data
counter dd 1

section .bss
scratch resb 64

section .note.GNU-stack noalloc noexec nowrite progbits
