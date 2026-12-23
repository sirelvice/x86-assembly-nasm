; Program: Integer Division (a / b), single-digit result
;
; Computes:
;   result = a / b
; and prints the quotient when it is a single digit (0-9).
;
; Concepts:
; - idiv instruction: divides EDX:EAX by the operand
; - cdq sign-extends EAX into EDX first (this overwrites EDX)
; - quotient in EAX, remainder in EDX; the quotient is truncated toward zero
; - idiv raises a divide error (the process gets SIGFPE) when the divisor is
;   zero or the quotient does not fit (INT_MIN / -1), so both are checked
;   before dividing
; - digit to ASCII: '0' + digit works only for 0..9, so other quotients are
;   rejected rather than printed as the wrong character
;   (see multi_digit.asm for any value)
;
; To try other values, edit A_VALUE / B_VALUE below or override them when
; assembling (nasm ... -DA_VALUE=9 -DB_VALUE=1).
;
; Exit status: 0 success; 1 quotient is not a single digit; 2 division by
; zero or overflow. Errors are reported on stderr.
;
; Build (standalone, from this directory):
;   nasm -f elf32 main.asm -o main.o && ld -m elf_i386 -o main main.o
; or from the repository root: make

%ifndef A_VALUE
%define A_VALUE 20
%endif
%ifndef B_VALUE
%define B_VALUE 4
%endif

section .data
    a dd A_VALUE
    b dd B_VALUE

    msg db "Result = "
    msg_len equ $ - msg

    err_div0        db "error: division by zero", 10
    err_div0_len    equ $ - err_div0
    err_ovf         db "error: arithmetic overflow", 10
    err_ovf_len     equ $ - err_ovf
    err_digit       db "error: result is not a single digit", 10
    err_digit_len   equ $ - err_digit

section .bss
    digit resb 2                ; the digit and a newline

section .text
    global _start

_start:
    ; check the divisor before dividing
    mov ebx, [b]
    test ebx, ebx
    jz division_by_zero
    mov eax, [a]
    cmp ebx, -1
    jne divide
    cmp eax, 0x80000000         ; INT_MIN / -1 does not fit in 32 bits
    je overflow

divide:
    ; prepare for division (very important)
    cdq                         ; sign-extend eax into edx

    ; divide edx:eax by b
    idiv ebx                    ; eax = quotient, edx = remainder

    ; only 0..9 can be shown as '0' + digit; the unsigned compare also
    ; rejects negative quotients (they look like very large unsigned values)
    cmp eax, 9
    ja not_single_digit

    add eax, '0'
    mov [digit], al
    mov byte [digit + 1], 10

    ; print "Result = "
    mov eax, 4
    mov ebx, 1
    mov ecx, msg
    mov edx, msg_len
    int 0x80

    ; print digit and newline
    mov eax, 4
    mov ebx, 1
    mov ecx, digit
    mov edx, 2
    int 0x80

    ; exit 0
    mov eax, 1
    xor ebx, ebx
    int 0x80

division_by_zero:
    mov ecx, err_div0
    mov edx, err_div0_len
    mov esi, 2
    jmp fail

overflow:
    mov ecx, err_ovf
    mov edx, err_ovf_len
    mov esi, 2
    jmp fail

not_single_digit:
    mov ecx, err_digit
    mov edx, err_digit_len
    mov esi, 1

; ECX = message, EDX = length, ESI = exit status
fail:
    mov eax, 4
    mov ebx, 2                  ; stderr
    int 0x80
    mov eax, 1
    mov ebx, esi
    int 0x80

; Mark the stack non-executable. Without this note ld emits no PT_GNU_STACK
; header and the kernel maps the stack and data as executable.
section .note.GNU-stack noalloc noexec nowrite progbits
