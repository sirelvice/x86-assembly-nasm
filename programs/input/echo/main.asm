; Program: Echo one line of input
;
; Prints a prompt, reads one line from standard input and writes it back
; followed by a newline.
;
; Concepts:
; - why a single `read` of N bytes is not "read a line": read returns
;   whatever is available, which may be part of a line (slow terminal or
;   writer), several lines (pipe or file), or nothing at all (end of input)
; - using only the bytes that read actually returned
; - bounded buffers: lines longer than LINE_MAX are rejected, not truncated,
;   and are consumed completely so leftovers never reach the shell
;
; asm32_read_line (lib/x86/io.asm) does the buffering; asm32_read_line_or_die
; (lib/x86/runtime.asm) turns its error results into messages.
;
; Exit status: 0 success; 1 no input or line longer than LINE_MAX bytes;
; 3 read or write failure.
;
; Build: make  (see docs/build-and-test.md; this program links libasm32.a)

%include "linux32.inc"
%include "asm32.inc"

%define LINE_MAX 64

section .rodata
    prompt      db "Enter text: "
    prompt_len  equ $ - prompt

section .bss
    line        resb LINE_MAX + 1   ; the line, plus room for the '\n' we add

section .text
    global _start

_start:
    ; print prompt (its length excludes any terminator: no NUL is written)
    push prompt_len
    push prompt
    call asm32_write_or_die
    add  esp, 8

    ; read one line; EAX = its length (0 .. LINE_MAX)
    push LINE_MAX
    push line
    call asm32_read_line_or_die
    add  esp, 8

    ; write the line back with a single trailing newline
    mov  byte [line + eax], 10
    inc  eax
    push eax
    push line
    call asm32_write_or_die
    add  esp, 8

    ; exit
    mov  eax, SYS_EXIT
    mov  ebx, ASM32_EXIT_OK
    int  0x80

; Mark the stack non-executable. Without this note ld emits no PT_GNU_STACK
; header and the kernel maps the stack and data as executable.
section .note.GNU-stack noalloc noexec nowrite progbits
