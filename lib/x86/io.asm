; lib/x86/io.asm - bounded line input and complete output (Linux i386).
;
; Calling convention: cdecl, see include/asm32.inc.

%define ASM32_IMPLEMENTATION
%include "linux32.inc"
%include "asm32.inc"

%define RL_BUFSIZE 4096

global asm32_read_line
global asm32_write_all

section .bss
    rl_buf  resb RL_BUFSIZE     ; bytes received from stdin, not yet consumed
    rl_pos  resd 1              ; index of the next unconsumed byte
    rl_len  resd 1              ; number of valid bytes in rl_buf
    rl_eof  resd 1              ; 1 once read() has returned 0

section .text

; int asm32_read_line(char *dst, int cap)
;
; Reads the next line from stdin into dst, without its terminator. A line
; ends at "\n" or "\r\n", or at end of input. A '\r' not followed by '\n' is
; ordinary data. At most cap bytes are stored; dst is not NUL-terminated.
;
; Input is buffered: one read() may deliver several lines (pipes, files) or
; part of a line (slow writers), and either is handled. read() is retried on
; EINTR. Only bytes actually returned by read() are ever examined.
;
; Returns:
;   >= 0         length of the line stored in dst
;   ASM32_RL_EOF       end of input reached before any byte of a line
;   ASM32_RL_TOO_LONG  the line had more than cap bytes; the whole line, up to and
;                including its terminator, has been consumed
;   ASM32_RL_IO_ERROR  read() failed
;
; Frame: [ebp+8] dst, [ebp+12] cap,
;        [ebp-16] too_long, [ebp-20] cr_pending, [ebp-24] got_byte.
; ESI counts stored bytes, EDI holds dst.
asm32_read_line:
    push ebp
    mov  ebp, esp
    push ebx
    push esi
    push edi
    sub  esp, 12
    xor  eax, eax
    mov  [ebp-16], eax
    mov  [ebp-20], eax
    mov  [ebp-24], eax
    mov  edi, [ebp+8]
    xor  esi, esi

.next:
    mov  eax, [rl_pos]
    cmp  eax, [rl_len]
    jb   .take
    cmp  dword [rl_eof], 0
    jne  .end_of_input

.refill:
    mov  eax, SYS_READ
    mov  ebx, STDIN
    mov  ecx, rl_buf
    mov  edx, RL_BUFSIZE
    int  0x80
    cmp  eax, -EINTR
    je   .refill
    test eax, eax
    js   .io_error
    jz   .hit_eof
    mov  [rl_len], eax
    mov  dword [rl_pos], 0
    jmp  .next

.hit_eof:
    mov  dword [rl_eof], 1
    mov  dword [rl_pos], 0
    mov  dword [rl_len], 0

.end_of_input:
    cmp  dword [ebp-24], 0
    je   .return_eof
    ; Final line without "\n": a trailing '\r' is data, not a terminator.
    cmp  dword [ebp-20], 0
    je   .finish
    mov  dl, 13
    call .store
    jmp  .finish

.take:
    movzx edx, byte [rl_buf + eax]
    inc  eax
    mov  [rl_pos], eax
    mov  dword [ebp-24], 1
    cmp  dl, 10
    je   .finish                ; "\n" or "\r\n": a pending '\r' is dropped
    cmp  dword [ebp-20], 0
    je   .check_cr
    mov  dword [ebp-20], 0      ; the pending '\r' was not part of "\r\n"
    push edx
    mov  dl, 13
    call .store
    pop  edx
.check_cr:
    cmp  dl, 13
    jne  .store_byte
    mov  dword [ebp-20], 1      ; decide when the next byte arrives
    jmp  .next
.store_byte:
    call .store
    jmp  .next

.finish:
    cmp  dword [ebp-16], 0
    jne  .return_too_long
    mov  eax, esi
    jmp  .return
.return_eof:
    mov  eax, ASM32_RL_EOF
    jmp  .return
.return_too_long:
    mov  eax, ASM32_RL_TOO_LONG
    jmp  .return
.io_error:
    mov  eax, ASM32_RL_IO_ERROR
.return:
    add  esp, 12
    pop  edi
    pop  esi
    pop  ebx
    pop  ebp
    ret

; Store DL at dst[ESI] if fewer than cap bytes are stored, otherwise set
; too_long. Called from inside asm32_read_line, so EBP is asm32_read_line's frame.
.store:
    cmp  esi, [ebp+12]
    jae  .store_full
    mov  [edi+esi], dl
    inc  esi
    ret
.store_full:
    mov  dword [ebp-16], 1
    ret

; int asm32_write_all(int fd, const void *buf, int len)
;
; Writes all len bytes, continuing after partial writes and retrying on EINTR.
; Returns 0 on success or a negative errno. len <= 0 writes nothing.
asm32_write_all:
    push ebp
    mov  ebp, esp
    push ebx
    push esi
    push edi
    mov  ebx, [ebp+8]           ; fd
    mov  esi, [ebp+12]          ; next byte to write
    mov  edi, [ebp+16]          ; bytes remaining
.loop:
    test edi, edi
    jle  .done
    mov  eax, SYS_WRITE
    mov  ecx, esi
    mov  edx, edi
    int  0x80
    cmp  eax, -EINTR
    je   .loop
    test eax, eax
    js   .return                ; negative errno
    jz   .no_progress
    add  esi, eax
    sub  edi, eax
    jmp  .loop
.no_progress:
    mov  eax, -EIO              ; never loop forever on a zero-byte write
    jmp  .return
.done:
    xor  eax, eax
.return:
    pop  edi
    pop  esi
    pop  ebx
    pop  ebp
    ret

section .note.GNU-stack noalloc noexec nowrite progbits
