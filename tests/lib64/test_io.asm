; tests/lib64/test_io.asm - asm64_read, asm64_read_full, asm64_write_all and
; the buffered reader and writer, with injected partial transfers, EINTR and
; errors.
;
; The Makefile links this test with ld --wrap for asm64_sys_read,
; asm64_sys_write, asm64_read and asm64_write_all. Every call to one of
; those, including calls the library makes between its own modules, then
; reaches the __wrap_ routine below, which records whether RSP was 16-byte
; aligned at the call. In fake mode the system call wrappers are replaced by
; a scripted source and a capture buffer; otherwise they pass through to the
; real routines (__real_...).

%include "harness.inc"

%define EINTR 4
%define EIO   5
%define EBADF 9
%define EPIPE 32

extern __real_asm64_sys_read
extern __real_asm64_sys_write
extern __real_asm64_sys_pread
extern __real_asm64_read
extern __real_asm64_write_all

global __wrap_asm64_sys_read
global __wrap_asm64_sys_write
global __wrap_asm64_sys_pread
global __wrap_asm64_read
global __wrap_asm64_write_all

section .bss
    fake        resq 1      ; 1: scripted system calls
    chunk       resq 1      ; most bytes one call transfers
    eintr       resq 1      ; 1: every other call fails with -EINTR
    toggle      resq 1
    fail_on     resq 1      ; 1: system calls return fail_value
    fail_value  resq 1
    src         resq 1      ; scripted read data
    src_len     resq 1
    src_pos     resq 1
    captured    resb 256    ; data written in fake mode
    cap_len     resq 1
    sys_calls   resq 1      ; fake system calls made
    wrapped     resq 1      ; calls through any wrapper
    misaligned  resq 1      ; wrapper calls with a misaligned RSP
    buf         resb 32
    line        resb 8
    rbuf        resb 5
    wbuf        resb 4
    reader      resb ASM64_READER_SIZE
    writer      resb ASM64_WRITER_SIZE

section .rodata
    hello       db "hello, world"
    hello_len   equ $ - hello
    letters     db "abcdefghij"
    letters_len equ $ - letters
    lines       db "one", 13, 10, "two", 10, "this line is too long", 10
                db "a", 13, "b", 10, 10, "last", 13
    lines_len   equ $ - lines
    a_cr_b      db "a", 13, "b"
    last_cr     db "last", 13
    hw          db "hello world"
    hw_len      equ $ - hw

; SCRIPT data, length, chunk, eintr: start fake mode
%macro SCRIPT 4
    lea  rax, [%1]
    mov  [src], rax
    mov  qword [src_len], %2
    mov  qword [src_pos], 0
    mov  qword [chunk], %3
    mov  qword [eintr], %4
    mov  qword [toggle], 0
    mov  qword [fail_on], 0
    mov  qword [cap_len], 0
    mov  qword [sys_calls], 0
    mov  qword [fake], 1
%endmacro

; FAIL value: every fake system call returns value
%macro FAIL 1
    SCRIPT letters, 0, 1, 0
    mov  qword [fail_on], 1
    mov  rax, %1
    mov  [fail_value], rax
%endmacro

; LINE_IS length, expected, "description": checks RAX and the line bytes
%macro LINE_IS 3
    CHECK_EQ rax, %1, %3
    lea  rdi, [line]
    lea  rsi, [%2]
    mov  edx, %1
    call t_bytes_eq
    CHECK_EQ32 eax, 1, %3
%endmacro

%macro READ_LINE 0
    CALL3 asm64_read_line, reader, line, 8
%endmacro

section .text
    global _start

; ---- wrappers: count, check alignment, then fake or forward
; RSP + 8 is 16-byte aligned on entry when the caller was aligned.
%macro CHECK_ALIGN 0
    inc  qword [wrapped]
    lea  rax, [rsp + 8]
    test al, 15
    jz   %%ok
    inc  qword [misaligned]
%%ok:
%endmacro

__wrap_asm64_read:
    CHECK_ALIGN
    jmp  __real_asm64_read

__wrap_asm64_write_all:
    CHECK_ALIGN
    jmp  __real_asm64_write_all

; Common start of a fake system call: EINTR and forced failures.
; Returns from the wrapper when one applies.
%macro FAKE_PROLOGUE 0
    inc  qword [sys_calls]
    cmp  qword [eintr], 0
    je   %%no_eintr
    xor  qword [toggle], 1
    jz   %%no_eintr
    mov  rax, -EINTR
    ret
%%no_eintr:
    cmp  qword [fail_on], 0
    je   %%go
    mov  rax, [fail_value]
    ret
%%go:
%endmacro

__wrap_asm64_sys_write:
    CHECK_ALIGN
    cmp  qword [fake], 0
    je   __real_asm64_sys_write
    FAKE_PROLOGUE
    mov  rcx, rdx
    cmp  rcx, [chunk]
    jbe  .count
    mov  rcx, [chunk]
.count:
    lea  rdi, [captured]
    add  rdi, [cap_len]
    add  [cap_len], rcx
    mov  rax, rcx
    rep  movsb
    ret

__wrap_asm64_sys_read:
    CHECK_ALIGN
    cmp  qword [fake], 0
    je   __real_asm64_sys_read
    FAKE_PROLOGUE
    mov  rcx, [src_len]
    sub  rcx, [src_pos]         ; bytes left in the script
    cmp  rcx, rdx
    jbe  .fit_n
    mov  rcx, rdx
.fit_n:
    cmp  rcx, [chunk]
    jbe  .fit_chunk
    mov  rcx, [chunk]
.fit_chunk:
    mov  rdi, rsi
    mov  rsi, [src]
    add  rsi, [src_pos]
    add  [src_pos], rcx
    mov  rax, rcx
    rep  movsb
    ret

; Fake pread: serves the script from the requested offset (RCX).
__wrap_asm64_sys_pread:
    CHECK_ALIGN
    cmp  qword [fake], 0
    je   __real_asm64_sys_pread
    FAKE_PROLOGUE
    mov  rax, [src_len]
    sub  rax, rcx
    jbe  .eof                   ; offset at or past the end
    cmp  rax, rdx
    jbe  .fit_n
    mov  rax, rdx
.fit_n:
    cmp  rax, [chunk]
    jbe  .fit_chunk
    mov  rax, [chunk]
.fit_chunk:
    mov  rdi, rsi
    mov  rsi, [src]
    add  rsi, rcx
    mov  rcx, rax
    rep  movsb
    ret
.eof:
    xor  eax, eax
    ret

_start:
; ---- write_all
    SCRIPT letters, 0, 3, 1
    CALL3 asm64_write_all, 1, hello, hello_len
    CHECK_EQ rax, 0, "write_all completes despite partial writes and EINTR"
    CHECK_EQ qword [cap_len], hello_len, "write_all writes every byte once"
    lea  rdi, [captured]
    lea  rsi, [hello]
    mov  edx, hello_len
    call t_bytes_eq
    CHECK_EQ32 eax, 1, "write_all writes the bytes in order"
    CHECK_EQ qword [sys_calls], 8, "write_all made 4 partial writes and retried 4 EINTRs"

    SCRIPT letters, 0, 3, 0
    CALL3 asm64_write_all, 1, hello, 0
    CHECK_EQ rax, 0, "write_all with n = 0 returns 0"
    CHECK_EQ qword [sys_calls], 0, "write_all with n = 0 makes no system call"

    FAIL 0
    CALL3 asm64_write_all, 1, hello, 3
    CHECK_EQ rax, -EIO, "write_all turns a zero-byte write into -EIO"

    FAIL -EPIPE
    CALL3 asm64_write_all, 1, hello, 3
    CHECK_EQ rax, -EPIPE, "write_all returns a write error"

; ---- read and read_full
    SCRIPT letters, letters_len, 4, 1
    CALL3 asm64_read, 0, buf, 32
    CHECK_EQ rax, 4, "read retries EINTR and returns a partial read"

    SCRIPT letters, letters_len, 3, 1
    CALL3 asm64_read_full, 0, buf, 32
    CHECK_EQ rax, letters_len, "read_full stops at end of file"
    lea  rdi, [buf]
    lea  rsi, [letters]
    mov  edx, letters_len
    call t_bytes_eq
    CHECK_EQ32 eax, 1, "read_full joins partial reads in order"

    SCRIPT letters, letters_len, 4, 0
    CALL3 asm64_read_full, 0, buf, 6
    CHECK_EQ rax, 6, "read_full stops after n bytes"
    CHECK_EQ qword [src_pos], 6, "read_full asks for no more than n bytes"

    SCRIPT letters, letters_len, 4, 0
    CALL3 asm64_read_full, 0, buf, 0
    CHECK_EQ rax, 0, "read_full with n = 0 returns 0"
    CHECK_EQ qword [sys_calls], 0, "read_full with n = 0 makes no system call"

    SCRIPT letters, 0, 4, 0
    CALL3 asm64_read_full, 0, buf, 8
    CHECK_EQ rax, 0, "read_full of an empty file returns 0"

    FAIL -EIO
    CALL3 asm64_read_full, 0, buf, 8
    CHECK_EQ rax, -EIO, "read_full returns a read error"

; ---- pread_full
    SCRIPT letters, letters_len, 3, 1
    CALL4 asm64_pread_full, 0, buf, 5, 4
    CHECK_EQ rax, 5, "pread_full joins partial reads and retries EINTR"
    lea  rdi, [buf]
    lea  rsi, [letters + 4]
    mov  edx, 5
    call t_bytes_eq
    CHECK_EQ32 eax, 1, "pread_full reads from the given offset"

    SCRIPT letters, letters_len, 4, 0
    CALL4 asm64_pread_full, 0, buf, 8, 7
    CHECK_EQ rax, 3, "pread_full stops at end of file"
    CALL4 asm64_pread_full, 0, buf, 8, 100
    CHECK_EQ rax, 0, "pread_full past end of file returns 0"
    mov  qword [sys_calls], 0
    CALL4 asm64_pread_full, 0, buf, 0, 0
    CHECK_EQ rax, 0, "pread_full with n = 0 returns 0"
    CHECK_EQ qword [sys_calls], 0, "pread_full with n = 0 makes no system call"

    FAIL -EIO
    CALL4 asm64_pread_full, 0, buf, 8, 0
    CHECK_EQ rax, -EIO, "pread_full returns a read error"

; ---- buffered reader
    SCRIPT lines, lines_len, 3, 1
    CALL4 asm64_reader_init, reader, 0, rbuf, 5
    READ_LINE
    LINE_IS 3, lines, "read_line strips CRLF"
    READ_LINE
    LINE_IS 3, lines + 5, "read_line strips LF"
    READ_LINE
    CHECK_EQ rax, ASM64_RL_TOO_LONG, "read_line reports a line longer than cap"
    READ_LINE
    LINE_IS 3, a_cr_b, "read_line keeps a lone CR and resumes after a long line"
    READ_LINE
    CHECK_EQ rax, 0, "read_line returns an empty line"
    READ_LINE
    LINE_IS 5, last_cr, "read_line keeps a CR before end of file"
    READ_LINE
    CHECK_EQ rax, ASM64_RL_EOF, "read_line reports end of file"
    READ_LINE
    CHECK_EQ rax, ASM64_RL_EOF, "read_line end of file is sticky"

    SCRIPT hello, 8, 8, 0
    CALL4 asm64_reader_init, reader, 0, rbuf, 5
    READ_LINE
    LINE_IS 8, hello, "read_line accepts a line of exactly cap bytes"

    SCRIPT letters, 0, 1, 0
    CALL4 asm64_reader_init, reader, 0, rbuf, 5
    CALL1 asm64_reader_getc, reader
    CHECK_EQ rax, ASM64_RL_EOF, "getc on empty input returns EOF"

    FAIL -EIO
    CALL4 asm64_reader_init, reader, 0, rbuf, 5
    READ_LINE
    CHECK_EQ rax, ASM64_RL_IO_ERROR, "read_line reports a read error"
    CHECK_EQ qword [reader + ASM64_READER_ERROR], -EIO, "the reader keeps the errno"

; ---- buffered writer
    SCRIPT letters, 0, 3, 1
    CALL4 asm64_writer_init, writer, 1, wbuf, 4
    CALL3 asm64_writer_write, writer, hw, hw_len
    CHECK_EQ rax, 0, "writer_write returns 0"
    CHECK_EQ qword [cap_len], 8, "writer_write flushes only full buffers"
    CALL1 asm64_writer_flush, writer
    CHECK_EQ rax, 0, "writer_flush returns 0"
    CHECK_EQ qword [cap_len], hw_len, "writer_flush writes the rest"
    lea  rdi, [captured]
    lea  rsi, [hw]
    mov  edx, hw_len
    call t_bytes_eq
    CHECK_EQ32 eax, 1, "the writer keeps the byte order"
    mov  qword [sys_calls], 0
    CALL1 asm64_writer_flush, writer
    CHECK_EQ qword [sys_calls], 0, "writer_flush of an empty buffer makes no system call"

    FAIL -EPIPE
    CALL4 asm64_writer_init, writer, 1, wbuf, 4
    CALL3 asm64_writer_write, writer, hw, 6
    CHECK_EQ rax, -EPIPE, "writer_write returns a flush error"
    CHECK_EQ qword [writer + ASM64_WRITER_LEN], 0, "a failed flush leaves the writer buffer empty"

; ---- real system calls
    mov  qword [fake], 0
    CALL3 asm64_write_all, -1, hello, 1
    CHECK_EQ rax, -EBADF, "write_all to a bad descriptor returns -EBADF"
    CALL3 asm64_read, -1, buf, 1
    CHECK_EQ rax, -EBADF, "read from a bad descriptor returns -EBADF"

; ---- stack alignment at every wrapped call
    cmp  qword [wrapped], 40
    ASSERT a, "the wrappers saw the library's internal calls"
    CHECK_EQ qword [misaligned], 0, "RSP was 16-byte aligned at every wrapped call"

    jmp  t_finish

section .note.GNU-stack noalloc noexec nowrite progbits
