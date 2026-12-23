; lib/x86/runtime.asm - error reporting and "do it or exit" helpers.
;
; These wrap io.asm and int32.asm for programs that cannot continue after an
; error. Each failure prints one "error: ..." line on stderr and exits with a
; status from include/asm32.inc. Calling convention: cdecl.

%define ASM32_IMPLEMENTATION
%include "linux32.inc"
%include "asm32.inc"

extern asm32_read_line
extern asm32_write_all
extern asm32_parse_int32
extern asm32_format_int32
extern asm32_format_uint32

global asm32_die
global asm32_write_or_die
global asm32_read_line_or_die
global asm32_read_int32_or_die
global asm32_print_int32_line
global asm32_print_uint32_line
global asm32_check_arith_or_die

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
    err_div0        db "error: division by zero", 10
    err_div0_len    equ $ - err_div0
    err_ovf         db "error: arithmetic overflow", 10
    err_ovf_len     equ $ - err_ovf

section .bss
    num_line    resb NUM_LINE_MAX
    num_value   resd 1
    text_buf    resb ASM32_INT32_TEXT_MAX + 1     ; digits plus '\n'

section .text

; void asm32_die(const char *msg, int len, int status) - does not return
; Writes msg to stderr (a failure there cannot be reported) and exits.
asm32_die:
    push ebp
    mov  ebp, esp
    push dword [ebp+12]
    push dword [ebp+8]
    push STDERR
    call asm32_write_all
    add  esp, 12
    mov  eax, SYS_EXIT
    mov  ebx, [ebp+16]
    int  0x80

; void asm32_write_or_die(const void *buf, int len)
; Writes all of buf to stdout, or exits with ASM32_EXIT_IO.
asm32_write_or_die:
    push ebp
    mov  ebp, esp
    push dword [ebp+12]
    push dword [ebp+8]
    push STDOUT
    call asm32_write_all
    add  esp, 12
    test eax, eax
    jnz  .fail
    pop  ebp
    ret
.fail:
    push ASM32_EXIT_IO
    push err_write_len
    push err_write
    call asm32_die

; int asm32_read_line_or_die(char *dst, int cap)
; As asm32_read_line, but returns only a line length. End of input and over-long
; lines exit with ASM32_EXIT_INPUT; a read failure exits with ASM32_EXIT_IO.
asm32_read_line_or_die:
    push ebp
    mov  ebp, esp
    push dword [ebp+12]
    push dword [ebp+8]
    call asm32_read_line
    add  esp, 8
    test eax, eax
    js   .fail
    pop  ebp
    ret
.fail:
    cmp  eax, ASM32_RL_EOF
    je   .eof
    cmp  eax, ASM32_RL_TOO_LONG
    je   .too_long
    push ASM32_EXIT_IO
    push err_read_len
    push err_read
    call asm32_die
.eof:
    push ASM32_EXIT_INPUT
    push err_eof_len
    push err_eof
    call asm32_die
.too_long:
    push ASM32_EXIT_INPUT
    push err_long_len
    push err_long
    call asm32_die

; int32_t asm32_read_int32_or_die(void)
; Reads one line and parses it with asm32_parse_int32. Malformed or out-of-range
; numbers exit with ASM32_EXIT_INPUT, as do the asm32_read_line_or_die failures.
asm32_read_int32_or_die:
    push NUM_LINE_MAX
    push num_line
    call asm32_read_line_or_die
    add  esp, 8
    push num_value
    push eax
    push num_line
    call asm32_parse_int32
    add  esp, 12
    cmp  eax, ASM32_PARSE_OK
    jne  .fail
    mov  eax, [num_value]
    ret
.fail:
    cmp  eax, ASM32_PARSE_RANGE
    je   .range
    push ASM32_EXIT_INPUT
    push err_num_len
    push err_num
    call asm32_die
.range:
    push ASM32_EXIT_INPUT
    push err_range_len
    push err_range
    call asm32_die

; void asm32_print_int32_line(const char *prefix, int len, int32_t value)
; Writes prefix, the signed decimal value and '\n' to stdout, or exits.
asm32_print_int32_line:
    push ebp
    mov  ebp, esp
    push dword [ebp+12]
    push dword [ebp+8]
    call asm32_write_or_die
    add  esp, 8
    push text_buf
    push dword [ebp+16]
    call asm32_format_int32
    add  esp, 8
    jmp  write_number_line

; void asm32_print_uint32_line(const char *prefix, int len, uint32_t value)
; Writes prefix, the unsigned decimal value and '\n' to stdout, or exits.
asm32_print_uint32_line:
    push ebp
    mov  ebp, esp
    push dword [ebp+12]
    push dword [ebp+8]
    call asm32_write_or_die
    add  esp, 8
    push text_buf
    push dword [ebp+16]
    call asm32_format_uint32
    add  esp, 8
    ; fall through

; Shared tail of the two print routines: EAX = digits in text_buf.
; Appends '\n', writes, and returns from the caller's frame.
write_number_line:
    mov  byte [text_buf + eax], 10
    inc  eax
    push eax
    push text_buf
    call asm32_write_or_die
    add  esp, 8
    pop  ebp
    ret

; void asm32_check_arith_or_die(int status)
; Returns if status is ASM32_OK. Otherwise reports the asm32_*_i32 failure
; ("division by zero" for ASM32_E_DIVZERO, "arithmetic overflow" for any
; other non-zero status) and exits with ASM32_EXIT_ARITH.
asm32_check_arith_or_die:
    mov  eax, [esp+4]
    test eax, eax
    jnz  .fail
    ret
.fail:
    push ASM32_EXIT_ARITH
    cmp  eax, ASM32_E_DIVZERO
    je   .div0
    push err_ovf_len
    push err_ovf
    call asm32_die
.div0:
    push err_div0_len
    push err_div0
    call asm32_die

section .note.GNU-stack noalloc noexec nowrite progbits
