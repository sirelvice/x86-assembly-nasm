; lib/x86_64/bufio.asm - buffered reader and writer.
;
; Unlike the 32-bit library, whose line reader keeps its state in one static
; buffer, the state lives in a caller-allocated structure (see the
; ASM64_READER_* and ASM64_WRITER_* offsets in asm64.inc), so any number of
; readers and writers can be used at once. The caller also supplies the
; buffer and owns both; nothing here allocates memory or closes descriptors.

default rel
%define ASM64_IMPLEMENTATION
%include "asm64.inc"

extern asm64_read
extern asm64_write_all

global asm64_reader_init
global asm64_reader_getc
global asm64_read_line
global asm64_writer_init
global asm64_writer_write
global asm64_writer_flush

%define R_FD     ASM64_READER_FD
%define R_BUF    ASM64_READER_BUF
%define R_CAP    ASM64_READER_CAP
%define R_POS    ASM64_READER_POS
%define R_LEN    ASM64_READER_LEN
%define R_EOF    ASM64_READER_EOF
%define R_ERROR  ASM64_READER_ERROR
%define W_FD     ASM64_WRITER_FD
%define W_BUF    ASM64_WRITER_BUF
%define W_CAP    ASM64_WRITER_CAP
%define W_LEN    ASM64_WRITER_LEN

section .text

; void asm64_reader_init(reader *r, int fd, void *buf, size_t cap)
; cap must be at least 1.
asm64_reader_init:
    movsxd rsi, esi
    mov  [rdi+R_FD], rsi
    mov  [rdi+R_BUF], rdx
    mov  [rdi+R_CAP], rcx
    xor  eax, eax
    mov  [rdi+R_POS], rax
    mov  [rdi+R_LEN], rax
    mov  [rdi+R_EOF], rax
    mov  [rdi+R_ERROR], rax
    ret

; int64_t asm64_reader_getc(reader *r)
; Returns the next byte (0..255), ASM64_RL_EOF, or ASM64_RL_IO_ERROR with the
; negated errno stored in the error field. End of file is sticky.
asm64_reader_getc:
    push rbx                    ; one push: RSP aligned for the call below
    mov  rbx, rdi
.again:
    mov  rax, [rbx+R_POS]
    cmp  rax, [rbx+R_LEN]
    jb   .have_byte
    cmp  qword [rbx+R_EOF], 0
    jne  .eof
    mov  edi, [rbx+R_FD]
    mov  rsi, [rbx+R_BUF]
    mov  rdx, [rbx+R_CAP]
    call asm64_read             ; retries EINTR
    test rax, rax
    js   .error
    jz   .set_eof
    mov  [rbx+R_LEN], rax
    mov  qword [rbx+R_POS], 0
    jmp  .again
.have_byte:
    mov  rcx, [rbx+R_BUF]
    movzx edx, byte [rcx+rax]
    inc  rax
    mov  [rbx+R_POS], rax
    mov  eax, edx
    pop  rbx
    ret
.set_eof:
    mov  qword [rbx+R_EOF], 1
.eof:
    mov  rax, ASM64_RL_EOF
    pop  rbx
    ret
.error:
    mov  [rbx+R_ERROR], rax
    mov  rax, ASM64_RL_IO_ERROR
    pop  rbx
    ret

; int64_t asm64_read_line(reader *r, char *dst, size_t cap)
;
; Reads the next line into dst without its terminator. A line ends at "\n",
; "\r\n" or end of file; a '\r' not followed by '\n' is data. At most cap
; bytes are stored and dst is not NUL-terminated.
;
; Returns the line length, ASM64_RL_EOF (no bytes before end of file),
; ASM64_RL_TOO_LONG (more than cap bytes; the whole line was consumed) or
; ASM64_RL_IO_ERROR (errno in the reader's error field).
;
; Registers: RBX reader, R12 dst, R13 cap, R14 stored bytes, R15 flags
; (bit 0 too long, bit 1 a '\r' is pending), RBP 1 once any byte was read.
%define TOO_LONG   1
%define CR_PENDING 2

; STORE: append DL to the line, or mark it too long
%macro STORE 0
    cmp  r14, r13
    jae  %%full
    mov  [r12+r14], dl
    inc  r14
    jmp  %%done
%%full:
    or   r15d, TOO_LONG
%%done:
%endmacro

asm64_read_line:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub  rsp, 8                 ; six pushes: realign to 16 for the calls
    mov  rbx, rdi
    mov  r12, rsi
    mov  r13, rdx
    xor  r14d, r14d
    xor  r15d, r15d
    xor  ebp, ebp
.next:
    mov  rdi, rbx
    call asm64_reader_getc
    cmp  rax, ASM64_RL_EOF
    je   .at_eof
    test rax, rax
    js   .return                ; ASM64_RL_IO_ERROR
    mov  ebp, 1
    test r15d, CR_PENDING
    jz   .not_pending
    and  r15d, ~CR_PENDING
    cmp  eax, 10
    je   .end_line              ; "\r\n"
    mov  edx, 13                ; the '\r' was data after all
    STORE
.not_pending:
    cmp  eax, 10
    je   .end_line
    cmp  eax, 13
    jne  .ordinary
    or   r15d, CR_PENDING
    jmp  .next
.ordinary:
    mov  edx, eax
    STORE
    jmp  .next
.at_eof:
    test ebp, ebp
    jz   .return                ; RAX = ASM64_RL_EOF
    test r15d, CR_PENDING
    jz   .end_line
    mov  edx, 13                ; a final '\r' before end of file is data
    STORE
.end_line:
    mov  rax, r14
    test r15d, TOO_LONG
    jz   .return
    mov  rax, ASM64_RL_TOO_LONG
.return:
    add  rsp, 8
    pop  r15
    pop  r14
    pop  r13
    pop  r12
    pop  rbp
    pop  rbx
    ret

; void asm64_writer_init(writer *w, int fd, void *buf, size_t cap)
; cap must be at least 1.
asm64_writer_init:
    movsxd rsi, esi
    mov  [rdi+W_FD], rsi
    mov  [rdi+W_BUF], rdx
    mov  [rdi+W_CAP], rcx
    mov  qword [rdi+W_LEN], 0
    ret

; ssize_t asm64_writer_flush(writer *w)
; Writes out the buffered bytes. Returns 0 or a negated errno. The buffer is
; empty afterwards in both cases: after an error its bytes are discarded.
asm64_writer_flush:
    push rbx
    mov  rbx, rdi
    xor  eax, eax
    mov  rdx, [rbx+W_LEN]
    test rdx, rdx
    jz   .return
    mov  edi, [rbx+W_FD]
    mov  rsi, [rbx+W_BUF]
    call asm64_write_all
    mov  qword [rbx+W_LEN], 0
.return:
    pop  rbx
    ret

; ssize_t asm64_writer_write(writer *w, const void *data, size_t n)
; Appends n bytes, flushing whenever the buffer fills. Returns 0 or the
; negated errno of a failed flush (some of the data may then be lost).
; Call asm64_writer_flush before exiting or closing the descriptor.
asm64_writer_write:
    push rbx
    push r12
    push r13
    mov  rbx, rdi
    mov  r12, rsi
    mov  r13, rdx
.next:
    test r13, r13
    jz   .done
    mov  rcx, [rbx+W_CAP]
    sub  rcx, [rbx+W_LEN]       ; free space
    jnz  .copy
    mov  rdi, rbx
    call asm64_writer_flush
    test rax, rax
    jnz  .return
    jmp  .next
.copy:
    cmp  rcx, r13
    jbe  .count_ok
    mov  rcx, r13               ; copy min(free, n)
.count_ok:
    mov  rdi, [rbx+W_BUF]
    add  rdi, [rbx+W_LEN]
    mov  rsi, r12
    add  [rbx+W_LEN], rcx
    add  r12, rcx
    sub  r13, rcx
    rep  movsb
    jmp  .next
.done:
    xor  eax, eax
.return:
    pop  r13
    pop  r12
    pop  rbx
    ret

section .note.GNU-stack noalloc noexec nowrite progbits
