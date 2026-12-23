; lib/x86/runtime.asm - error reporting and "do it or exit" helpers.
;
; These wrap io.asm and int32.asm for programs that cannot continue after an
; error. Each failure prints one "error: ..." line on stderr and exits with a
; status from include/lib.inc. Calling convention: cdecl.

%define LIB_IMPLEMENTATION
%include "linux32.inc"
%include "lib.inc"

extern read_line
extern write_all
extern parse_int32
extern format_int32
extern format_uint32

global die
global write_or_die
global read_line_or_die
global read_int32_or_die
global print_int32_line
global print_uint32_line

%define NUM_LINE_MAX 32         ; longest accepted line for a number

section .rodata
    err_eof         db "error: unexpected end of input", 10
    err_eof_len     equ $ - err_eof
    err_long        db "error: input line too long", 10
    err_long_len    equ $ - err_long
    err_read        db "error: read failed", 10
    err_read_len    equ $ - err_read
    err_write       db "error: write failed", 10
    err_write_len   equ $ - err_write
    err_num         db "error: invalid number", 10
    err_num_len     equ $ - err_num
    err_range       db "error: number out of range", 10
    err_range_len   equ $ - err_range

section .bss
    num_line    resb NUM_LINE_MAX
    num_value   resd 1
    text_buf    resb INT32_TEXT_MAX + 1     ; digits plus '\n'

section .text

; void die(const char *msg, int len, int status) - does not return
; Writes msg to stderr (a failure there cannot be reported) and exits.
die:
    push ebp
    mov  ebp, esp
    push dword [ebp+12]
    push dword [ebp+8]
    push STDERR
    call write_all
    add  esp, 12
    mov  eax, SYS_EXIT
    mov  ebx, [ebp+16]
    int  0x80

; void write_or_die(const void *buf, int len)
; Writes all of buf to stdout, or exits with EXIT_IO.
write_or_die:
    push ebp
    mov  ebp, esp
    push dword [ebp+12]
    push dword [ebp+8]
    push STDOUT
    call write_all
    add  esp, 12
    test eax, eax
    jnz  .fail
    pop  ebp
    ret
.fail:
    push EXIT_IO
    push err_write_len
    push err_write
    call die

; int read_line_or_die(char *dst, int cap)
; As read_line, but returns only a line length. End of input and over-long
; lines exit with EXIT_INPUT; a read failure exits with EXIT_IO.
read_line_or_die:
    push ebp
    mov  ebp, esp
    push dword [ebp+12]
    push dword [ebp+8]
    call read_line
    add  esp, 8
    test eax, eax
    js   .fail
    pop  ebp
    ret
.fail:
    cmp  eax, RL_EOF
    je   .eof
    cmp  eax, RL_TOO_LONG
    je   .too_long
    push EXIT_IO
    push err_read_len
    push err_read
    call die
.eof:
    push EXIT_INPUT
    push err_eof_len
    push err_eof
    call die
.too_long:
    push EXIT_INPUT
    push err_long_len
    push err_long
    call die

; int32_t read_int32_or_die(void)
; Reads one line and parses it with parse_int32. Malformed or out-of-range
; numbers exit with EXIT_INPUT, as do the read_line_or_die failures.
read_int32_or_die:
    push NUM_LINE_MAX
    push num_line
    call read_line_or_die
    add  esp, 8
    push num_value
    push eax
    push num_line
    call parse_int32
    add  esp, 12
    cmp  eax, PARSE_OK
    jne  .fail
    mov  eax, [num_value]
    ret
.fail:
    cmp  eax, PARSE_RANGE
    je   .range
    push EXIT_INPUT
    push err_num_len
    push err_num
    call die
.range:
    push EXIT_INPUT
    push err_range_len
    push err_range
    call die

; void print_int32_line(const char *prefix, int len, int32_t value)
; Writes prefix, the signed decimal value and '\n' to stdout, or exits.
print_int32_line:
    push ebp
    mov  ebp, esp
    push dword [ebp+12]
    push dword [ebp+8]
    call write_or_die
    add  esp, 8
    push text_buf
    push dword [ebp+16]
    call format_int32
    add  esp, 8
    jmp  write_number_line

; void print_uint32_line(const char *prefix, int len, uint32_t value)
; Writes prefix, the unsigned decimal value and '\n' to stdout, or exits.
print_uint32_line:
    push ebp
    mov  ebp, esp
    push dword [ebp+12]
    push dword [ebp+8]
    call write_or_die
    add  esp, 8
    push text_buf
    push dword [ebp+16]
    call format_uint32
    add  esp, 8
    ; fall through

; Shared tail of the two print routines: EAX = digits in text_buf.
; Appends '\n', writes, and returns from the caller's frame.
write_number_line:
    mov  byte [text_buf + eax], 10
    inc  eax
    push eax
    push text_buf
    call write_or_die
    add  esp, 8
    pop  ebp
    ret

section .note.GNU-stack noalloc noexec nowrite progbits
