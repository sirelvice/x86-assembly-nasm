; Program: Division with signed multi-digit output
;
; Computes a / b with idiv and prints the signed quotient in decimal.
;
; Concepts:
; - checking the divisor before idiv (zero, and INT_MIN / -1)
; - integer to ASCII: repeatedly divide by 10; each remainder is the next
;   digit, least significant first, so digits are written right to left
; - signed output: remember the sign, convert the magnitude, then prepend
;   '-'. The magnitude must be divided with unsigned `div`: for
;   INT_MIN (-2147483648), `neg` leaves 0x80000000, which as an unsigned
;   number is exactly 2147483648.
;
; To try other values, edit A_VALUE / B_VALUE below or override them when
; assembling (nasm ... -DA_VALUE=-7 -DB_VALUE=2).
;
; Exit status: 0 success; 2 division by zero or overflow (on stderr).
;
; Build (standalone, from this directory):
;   nasm -f elf32 multi_digit.asm -o multi_digit.o
;   ld -m elf_i386 -o multi_digit multi_digit.o
; or from the repository root: make

%ifndef A_VALUE
%define A_VALUE 123
%endif
%ifndef B_VALUE
%define B_VALUE 1
%endif

%define BUF_SIZE 12             ; '-' + up to 10 digits + '\n'

section .data
    a dd A_VALUE
    b dd B_VALUE

    msg db "Result = "
    msg_len equ $ - msg

    err_div0        db "error: division by zero", 10
    err_div0_len    equ $ - err_div0
    err_ovf         db "error: arithmetic overflow", 10
    err_ovf_len     equ $ - err_ovf

section .bss
    buffer resb BUF_SIZE

section .text
    global _start

_start:
    mov ebx, [b]
    test ebx, ebx
    jz division_by_zero
    mov eax, [a]
    cmp ebx, -1
    jne divide
    cmp eax, 0x80000000
    je overflow

divide:
    cdq
    idiv ebx                    ; eax = signed quotient

    ; ---- convert EAX to text, filling buffer from the end ----
    mov edi, buffer + BUF_SIZE  ; one past the end
    dec edi
    mov byte [edi], 10          ; the line ends with '\n'

    mov esi, eax                ; keep the original value for its sign
    test eax, eax
    jns convert_loop
    neg eax                     ; magnitude (unsigned)

convert_loop:
    xor edx, edx
    mov ecx, 10
    div ecx                     ; unsigned: eax = eax / 10, edx = digit

    add dl, '0'
    dec edi
    mov [edi], dl

    test eax, eax
    jnz convert_loop

    test esi, esi
    jns print
    dec edi
    mov byte [edi], '-'

print:
    ; print "Result = "
    mov eax, 4
    mov ebx, 1
    mov ecx, msg
    mov edx, msg_len
    int 0x80

    ; print the number and newline with one write
    mov eax, 4
    mov ebx, 1
    mov ecx, edi
    mov edx, buffer + BUF_SIZE
    sub edx, edi                ; length = end - start
    int 0x80

    ; exit 0
    mov eax, 1
    xor ebx, ebx
    int 0x80

division_by_zero:
    mov ecx, err_div0
    mov edx, err_div0_len
    jmp fail

overflow:
    mov ecx, err_ovf
    mov edx, err_ovf_len

; ECX = message, EDX = length; exit status 2
fail:
    mov eax, 4
    mov ebx, 2                  ; stderr
    int 0x80
    mov eax, 1
    mov ebx, 2
    int 0x80

; Mark the stack non-executable. Without this note ld emits no PT_GNU_STACK
; header and the kernel maps the stack and data as executable.
section .note.GNU-stack noalloc noexec nowrite progbits
