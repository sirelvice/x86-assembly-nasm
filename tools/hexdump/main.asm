; tools/hexdump - display a file or standard input in hexadecimal and ASCII
;
; Usage: hexdump [-w WIDTH] [-s OFFSET] [-n LENGTH] [--] FILE
;        hexdump --help
; FILE "-" is standard input. See docs/hexdump.md for the output format.
;
; Structure:
;   _start          parse the arguments into width, offset, length, path
;   open_input      open FILE (owned, closed before exit) or use stdin
;   skip_to_offset  lseek when the input supports it, otherwise read and
;                   discard OFFSET bytes in bounded chunks
;   dump            read up to CHUNK bytes at a time, collect them into rows
;                   of WIDTH bytes and format each full row; then the
;                   partial last row and the final offset line
;
; Memory use is fixed: one input chunk, one output buffer, one row and one
; line buffer, all in .bss. Nothing depends on the size of the input.
;
; Exit status: 0 success; 1 invalid command line; 3 open, seek, read,
; write or close failure. Errors are one "error: ..." line on stderr.

default rel
%include "asm64.inc"

%define CHUNK       65536       ; bytes per read
%define OUT_SIZE    65536       ; output buffer
%define WIDTH_MAX   64
%define WIDTH_DEF   16
%define ESPIPE      29
%define EINVAL      22

section .rodata
help_text:
    db "Usage: hexdump [OPTION]... FILE", 10
    db "Display FILE, or standard input when FILE is -, in hexadecimal and ASCII.", 10
    db 10
    db "  -w WIDTH    bytes per row, 1 to 64 (default 16)", 10
    db "  -s OFFSET   start at byte OFFSET of the input", 10
    db "  -n LENGTH   display at most LENGTH bytes", 10
    db "  --          end of options; the next argument is the file", 10
    db "  --help      display this help and exit", 10
    db 10
    db "Numbers are decimal. Each row shows the offset of its first byte, the", 10
    db "bytes in hexadecimal and the printable ones as ASCII; the last line is", 10
    db "the offset just past the last byte shown.", 10
help_len equ $ - help_text

    opt_dashdash db "--", 0
    opt_help    db "--help", 0
    opt_w       db "-w", 0
    opt_s       db "-s", 0
    opt_n       db "-n", 0
    stdin_name  db "-", 0

%macro MSG 2
    %1 db %2
    %1_len equ $ - %1
%endmacro
    MSG m_unknown,   "error: unknown option: "
    MSG m_missing_w, "error: option requires a value: -w"
    MSG m_missing_s, "error: option requires a value: -s"
    MSG m_missing_n, "error: option requires a value: -n"
    MSG m_bad_w,     "error: invalid width: "
    MSG m_range_w,   "error: width out of range (1 to 64): "
    MSG m_bad_s,     "error: invalid offset: "
    MSG m_range_s,   "error: offset out of range: "
    MSG m_bad_n,     "error: invalid length: "
    MSG m_range_n,   "error: length out of range: "
    MSG m_no_file,   "error: missing file operand (use - for standard input)"
    MSG m_two_files, "error: too many file operands: "
    MSG m_open,      "error: cannot open file"
    MSG m_seek,      "error: cannot seek"
    MSG m_read,      "error: read failed"
    MSG m_write,     "error: write failed"
    MSG m_close,     "error: close failed"
    newline     db 10

section .data
    width       dq WIDTH_DEF
    length      dq -1           ; bytes still to display; -1 = no limit
    fd          dq -1
    owned       dq 0            ; 1 if fd must be closed
    start_given dq 0            ; 1 if -s was given, even as -s 0
    at_eof      dq 0            ; 1 once a read returned end of file

section .bss
    start       resq 1          ; OFFSET
    path        resq 1
    position    resq 1          ; offset of the next row
    row_fill    resq 1          ; bytes collected for the current row
    writer      resb ASM64_WRITER_SIZE
    out_buf     resb OUT_SIZE
    chunk       resb CHUNK
    row         resb WIDTH_MAX
    line        resb 320        ; 16 + 2 + 3 * 64 + 3 + 64 + 2 = 279

section .text
    global _start

; ------------------------------------------------------------ arguments
; RBX = argc, R12 = argv, R13 = index, R14 = 1 after "--"
_start:
    mov  rbx, [rsp]
    lea  r12, [rsp + 8]
    mov  r13d, 1
    xor  r14d, r14d
.next_arg:
    cmp  r13, rbx
    jae  .args_done
    mov  r15, [r12 + 8*r13]     ; the argument
    test r14d, r14d
    jnz  .operand
    cmp  byte [r15], '-'
    jne  .operand
    cmp  byte [r15 + 1], 0
    je   .operand               ; "-" alone names standard input
    mov  rdi, r15
    lea  rsi, [opt_dashdash]
    call asm64_strcmp
    test eax, eax
    jnz  .not_dashdash
    mov  r14d, 1
    inc  r13
    jmp  .next_arg
.not_dashdash:
    mov  rdi, r15
    lea  rsi, [opt_help]
    call asm64_strcmp
    test eax, eax
    jz   show_help
    mov  rdi, r15
    lea  rsi, [opt_w]
    call asm64_strcmp
    test eax, eax
    jz   .opt_w
    mov  rdi, r15
    lea  rsi, [opt_s]
    call asm64_strcmp
    test eax, eax
    jz   .opt_s
    mov  rdi, r15
    lea  rsi, [opt_n]
    call asm64_strcmp
    test eax, eax
    jz   .opt_n
    lea  rdi, [m_unknown]
    mov  esi, m_unknown_len
    mov  rdx, r15
    jmp  usage_error

.opt_w:
    lea  rdi, [m_missing_w]
    mov  esi, m_missing_w_len
    call option_value           ; RAX = value text, R13 advanced
    mov  r15, rax
    call parse_number           ; RAX = value, EDX = status
    test edx, edx
    jnz  .bad_w
    test rax, rax
    jz   .range_w
    cmp  rax, WIDTH_MAX
    ja   .range_w
    mov  [width], rax
    jmp  .next_arg
.bad_w:
    cmp  edx, ASM64_PARSE_RANGE
    je   .range_w
    lea  rdi, [m_bad_w]
    mov  esi, m_bad_w_len
    mov  rdx, r15
    jmp  usage_error
.range_w:
    lea  rdi, [m_range_w]
    mov  esi, m_range_w_len
    mov  rdx, r15
    jmp  usage_error

.opt_s:
    lea  rdi, [m_missing_s]
    mov  esi, m_missing_s_len
    call option_value
    mov  r15, rax
    call parse_number
    test edx, edx
    jnz  .bad_s
    test rax, rax
    js   .range_s               ; lseek offsets are signed: at most 2^63 - 1
    mov  [start], rax
    mov  qword [start_given], 1
    jmp  .next_arg
.bad_s:
    cmp  edx, ASM64_PARSE_RANGE
    je   .range_s
    lea  rdi, [m_bad_s]
    mov  esi, m_bad_s_len
    mov  rdx, r15
    jmp  usage_error
.range_s:
    lea  rdi, [m_range_s]
    mov  esi, m_range_s_len
    mov  rdx, r15
    jmp  usage_error

.opt_n:
    lea  rdi, [m_missing_n]
    mov  esi, m_missing_n_len
    call option_value
    mov  r15, rax
    call parse_number
    test edx, edx
    jnz  .bad_n
    mov  [length], rax
    jmp  .next_arg
.bad_n:
    cmp  edx, ASM64_PARSE_RANGE
    je   .range_n
    lea  rdi, [m_bad_n]
    mov  esi, m_bad_n_len
    mov  rdx, r15
    jmp  usage_error
.range_n:
    lea  rdi, [m_range_n]
    mov  esi, m_range_n_len
    mov  rdx, r15
    jmp  usage_error

.operand:
    cmp  qword [path], 0
    jne  .two_files
    mov  [path], r15
    inc  r13
    jmp  .next_arg
.two_files:
    lea  rdi, [m_two_files]
    mov  esi, m_two_files_len
    mov  rdx, r15
    jmp  usage_error

.args_done:
    cmp  qword [path], 0
    jne  main
    lea  rdi, [m_no_file]
    mov  esi, m_no_file_len
    xor  edx, edx
    jmp  usage_error

; ---------------------------------------------------------------- main
main:
    call open_input
    call skip_to_offset
    lea  rdi, [writer]
    mov  esi, 1
    lea  rdx, [out_buf]
    mov  ecx, OUT_SIZE
    call asm64_writer_init
    call dump
    lea  rdi, [writer]
    call asm64_writer_flush
    test rax, rax
    jnz  write_failed
    cmp  qword [owned], 0
    je   .exit
    mov  rdi, [fd]
    mov  qword [owned], 0       ; never close twice, even on failure
    call asm64_sys_close
    test rax, rax
    jnz  .close_failed
.exit:
    xor  edi, edi
    call asm64_exit
.close_failed:
    lea  rdi, [m_close]
    mov  esi, m_close_len
    mov  rdx, rax
    jmp  io_error

show_help:
    lea  rdi, [help_text]
    mov  esi, help_len
    call asm64_write_or_die
    xor  edi, edi
    call asm64_exit

; ------------------------------------------------------------- helpers

; option_value: RDI/RSI = "missing value" message. Returns in RAX the
; argument after the option and advances R13 past both, or exits.
; Called from _start's frame: entry RSP is 8 past alignment.
option_value:
    lea  rax, [r13 + 1]
    cmp  rax, rbx
    jae  .missing
    add  r13, 2
    mov  rax, [r12 + 8*rax]
    ret
.missing:
    xor  edx, edx
    jmp  usage_error

; parse_number: R15 = NUL-terminated text. Returns RAX = value and
; EDX = ASM64_PARSE_* status (asm64_parse_u64).
parse_number:
    sub  rsp, 24                ; 8 bytes for the value, 16 keep alignment
    mov  rdi, r15
    call asm64_strlen
    mov  rdi, r15
    mov  rsi, rax
    mov  rdx, rsp
    call asm64_parse_u64
    mov  edx, eax
    mov  rax, [rsp]
    add  rsp, 24
    ret

; usage_error(msg, len, arg): writes msg, then arg if not NULL, then a
; newline to stderr, and exits with status 1. Never returns, so it may use
; any register and needs no alignment fix: it realigns RSP itself.
usage_error:
    and  rsp, -16
    mov  r12, rdx
    mov  rdx, rsi
    mov  rsi, rdi
    mov  edi, 2
    call asm64_write_all
    test r12, r12
    jz   .newline
    mov  rdi, r12
    call asm64_strlen
    mov  rdx, rax
    mov  rsi, r12
    mov  edi, 2
    call asm64_write_all
.newline:
    mov  edi, 2
    lea  rsi, [newline]
    mov  edx, 1
    call asm64_write_all
    mov  edi, ASM64_EXIT_INPUT
    call asm64_exit

; io_error(msg, len, -errno): closes the input if owned and exits with
; status 3 after "msg: <reason>". Output already buffered is discarded.
io_error:
    and  rsp, -16
    mov  rbx, rdi
    mov  r12, rsi
    mov  r13, rdx
    cmp  qword [owned], 0
    je   .report
    mov  qword [owned], 0
    mov  rdi, [fd]
    call asm64_sys_close
.report:
    mov  rdi, rbx
    mov  rsi, r12
    mov  rdx, r13
    mov  ecx, ASM64_EXIT_IO
    call asm64_die_errno

; read_failed / write_failed: RAX = -errno. Rows written before a read
; error are flushed first, so the output shows how far the dump got.
read_failed:
    and  rsp, -16
    mov  rbx, rax
    lea  rdi, [writer]
    call asm64_writer_flush
    lea  rdi, [m_read]
    mov  esi, m_read_len
    mov  rdx, rbx
    jmp  io_error
write_failed:
    lea  rdi, [m_write]
    mov  esi, m_write_len
    mov  rdx, rax
    jmp  io_error

; open_input: stdin for "-", otherwise open the file (owned).
open_input:
    sub  rsp, 8
    mov  rdi, [path]
    lea  rsi, [stdin_name]
    call asm64_strcmp
    test eax, eax
    jnz  .file
    mov  qword [fd], 0
    add  rsp, 8
    ret
.file:
    mov  rdi, [path]
    mov  esi, ASM64_O_RDONLY | ASM64_O_CLOEXEC
    xor  edx, edx
    call asm64_sys_open
    test rax, rax
    js   .failed
    mov  [fd], rax
    mov  qword [owned], 1
    add  rsp, 8
    ret
.failed:
    lea  rdi, [m_open]
    mov  esi, m_open_len
    mov  rdx, rax
    jmp  io_error

; skip_to_offset: position the input at OFFSET when -s was given, even as
; -s 0, so an inherited descriptor that is not at its start is moved to the
; absolute offset. A seekable input is moved with lseek; a pipe or terminal
; (ESPIPE) is read and discarded up to OFFSET in CHUNK-sized pieces, stopping
; early at end of input, which is then remembered so that nothing more is
; read. Either way the rows are labelled from OFFSET on. Without -s the input
; is read from where it is, and offsets count from there.
;
; A regular file returns EINVAL for lseek(SEEK_SET) when OFFSET is beyond
; the largest size its file system allows. That offset is past the end of
; the file, so nothing is shown, as for any other offset past the end. EINVAL
; can have other causes, so it is accepted only when lseek(SEEK_END)
; confirms that the input has a size and that the size is below OFFSET;
; otherwise the original error is reported.
skip_to_offset:
    push rbx
    mov  rax, [start]
    mov  [position], rax
    cmp  qword [start_given], 0
    je   .done                  ; no -s: start where the input is
    mov  rdi, [fd]
    mov  rsi, rax
    mov  edx, ASM64_SEEK_SET
    call asm64_sys_lseek
    test rax, rax
    jns  .done
    cmp  rax, -EINVAL
    je   .check_size
    cmp  rax, -ESPIPE
    jne  .seek_failed
    mov  rbx, [start]           ; bytes still to discard
.discard:
    test rbx, rbx
    jz   .done
    mov  rdx, rbx
    cmp  rdx, CHUNK
    jbe  .read
    mov  edx, CHUNK
.read:
    mov  rdi, [fd]
    lea  rsi, [chunk]
    call asm64_read
    test rax, rax
    js   read_failed
    jz   .ended                 ; input ended before OFFSET
    sub  rbx, rax
    jmp  .discard
.ended:
    mov  qword [at_eof], 1      ; dump must not read again
    jmp  .done
.done:
    pop  rbx
    ret
.check_size:
    mov  rbx, rax               ; keep the original error
    mov  rdi, [fd]
    xor  esi, esi
    mov  edx, ASM64_SEEK_END
    call asm64_sys_lseek        ; RAX = size, or an error
    test rax, rax
    js   .unexplained
    cmp  rax, [start]
    jae  .unexplained           ; OFFSET is inside the input: not a size limit
    mov  qword [length], 0      ; past the end: show nothing
    jmp  .done
.unexplained:
    mov  rax, rbx
.seek_failed:
    lea  rdi, [m_seek]
    mov  esi, m_seek_len
    mov  rdx, rax
    jmp  io_error

; dump: read the rest of the input (at most LENGTH bytes) and write the
; rows and the final offset line.
; RBX = bytes left in the current chunk, R12 = next chunk byte.
dump:
    push rbx
    push r12
    push r13                    ; three pushes: aligned
.read_more:
    cmp  qword [at_eof], 0
    jne  .finish                ; never read again after end of file
    mov  rdx, [length]
    test rdx, rdx
    jz   .finish
    cmp  rdx, CHUNK
    jbe  .read
    mov  edx, CHUNK
.read:
    mov  rdi, [fd]
    lea  rsi, [chunk]
    call asm64_read             ; retries EINTR; partial reads are normal
    test rax, rax
    js   read_failed
    jz   .finish
    sub  [length], rax          ; -1 (no limit) stays huge
    mov  rbx, rax
    lea  r12, [chunk]
.fill:
    test rbx, rbx
    jz   .read_more
    mov  rcx, [width]
    mov  rdi, [row_fill]
    sub  rcx, rdi               ; room left in the row
    cmp  rcx, rbx
    jbe  .copy
    mov  rcx, rbx
.copy:
    lea  rax, [row]
    add  rdi, rax
    mov  rsi, r12
    add  [row_fill], rcx
    add  r12, rcx
    sub  rbx, rcx
    rep  movsb
    mov  rax, [row_fill]
    cmp  rax, [width]
    jb   .fill
    mov  rdi, rax
    call emit_row
    mov  qword [row_fill], 0
    jmp  .fill
.finish:
    mov  rdi, [row_fill]
    test rdi, rdi
    jz   .final_line
    call emit_row               ; the partial last row
.final_line:
    mov  rdi, [position]
    mov  esi, 8
    lea  rdx, [line]
    call asm64_format_hex
    lea  rcx, [line]
    mov  byte [rcx + rax], 10
    lea  rdi, [writer]
    lea  rsi, [line]
    lea  rdx, [rax + 1]
    call asm64_writer_write
    test rax, rax
    jnz  write_failed
    pop  r13
    pop  r12
    pop  rbx
    ret

; emit_row(count): format the row at [position] with count bytes:
;   OFFSET "  " HH " " HH ... (padded to WIDTH) "  |" ASCII "|" "\n"
; RBX = output pointer, R12 = index, R13 = count.
emit_row:
    push rbx
    push r12
    push r13
    mov  r13, rdi
    mov  rdi, [position]
    mov  esi, 8
    lea  rdx, [line]
    call asm64_format_hex
    lea  rbx, [line + rax]
    mov  word [rbx], '  '
    add  rbx, 2
    xor  r12d, r12d
.hex:
    cmp  r12, [width]
    jae  .ascii
    test r12, r12
    jz   .no_space
    mov  byte [rbx], ' '
    inc  rbx
.no_space:
    cmp  r12, r13
    jae  .pad
    lea  rax, [row]
    movzx edi, byte [rax + r12]
    mov  esi, 2
    mov  rdx, rbx
    call asm64_format_hex
    jmp  .advance
.pad:
    mov  word [rbx], '  '
.advance:
    add  rbx, 2
    inc  r12
    jmp  .hex
.ascii:
    mov  byte [rbx], ' '
    mov  word [rbx + 1], ' |'
    add  rbx, 3
    xor  r12d, r12d
    lea  rcx, [row]
.char:
    cmp  r12, r13
    jae  .close
    mov  al, [rcx + r12]
    cmp  al, 0x20
    jb   .dot
    cmp  al, 0x7E
    jbe  .store
.dot:
    mov  al, '.'
.store:
    mov  [rbx], al
    inc  rbx
    inc  r12
    jmp  .char
.close:
    mov  word [rbx], `|\n`
    add  rbx, 2
    add  [position], r13
    lea  rdi, [writer]
    lea  rsi, [line]
    mov  rdx, rbx
    sub  rdx, rsi
    call asm64_writer_write
    test rax, rax
    jnz  write_failed
    pop  r13
    pop  r12
    pop  rbx
    ret

section .note.GNU-stack noalloc noexec nowrite progbits
