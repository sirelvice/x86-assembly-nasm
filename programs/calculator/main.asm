; Program: Interactive Calculator (FIXED)
section .data
    prompt1   db "Enter first number: ", 0
    p1_len    equ $ - prompt1
    prompt2   db "Enter second number: ", 0
    p2_len    equ $ - prompt2
    prompt_op db "Enter operator (+ - * /): ", 0
    op_len    equ $ - prompt_op
    msg       db "Result = ", 0
    msg_len   equ $ - msg
    newline   db 10

section .bss
    buf1   resb 16
    buf2   resb 16
    op     resb 4
    buffer resb 32
    a_val  resd 1
    b_val  resd 1
    neg_flag resd 1

section .text
    global _start

_start:

; ===== PRINT PROMPT 1 =====
    mov eax, 4
    mov ebx, 1
    mov ecx, prompt1
    mov edx, p1_len
    int 0x80

; ===== READ FIRST NUMBER =====
    mov eax, 3
    mov ebx, 0
    mov ecx, buf1
    mov edx, 16
    int 0x80

; ===== CONVERT BUF1 TO INTEGER =====
    mov esi, buf1
    xor eax, eax
.conv1:
    mov cl, [esi]
    cmp cl, 10
    je  .done1
    cmp cl, 13
    je  .done1
    sub cl, '0'
    movzx ecx, cl
    imul eax, eax, 10
    add  eax, ecx
    inc  esi
    jmp  .conv1
.done1:
    mov [a_val], eax

; ===== PRINT PROMPT 2 =====
    mov eax, 4
    mov ebx, 1
    mov ecx, prompt2
    mov edx, p2_len
    int 0x80

; ===== READ SECOND NUMBER =====
    mov eax, 3
    mov ebx, 0
    mov ecx, buf2
    mov edx, 16
    int 0x80

; ===== CONVERT BUF2 TO INTEGER =====
    mov esi, buf2
    xor eax, eax
.conv2:
    mov cl, [esi]
    cmp cl, 10
    je  .done2
    cmp cl, 13
    je  .done2
    sub cl, '0'
    movzx ecx, cl
    imul eax, eax, 10
    add  eax, ecx
    inc  esi
    jmp  .conv2
.done2:
    mov [b_val], eax

; ===== PRINT OPERATOR PROMPT =====
    mov eax, 4
    mov ebx, 1
    mov ecx, prompt_op
    mov edx, op_len
    int 0x80

; ===== READ OPERATOR =====
    mov eax, 3
    mov ebx, 0
    mov ecx, op
    mov edx, 4
    int 0x80

; ===== ALL I/O DONE — NOW load values safely =====
    mov al,  [op]          ; operator character
    mov ecx, [a_val]       ; a
    mov edx, [b_val]       ; b

; ===== DISPATCH =====
    cmp al, '+'
    je  do_add
    cmp al, '-'
    je  do_sub
    cmp al, '*'
    je  do_mul
    cmp al, '/'
    je  do_div
    jmp exit_program

do_add:
    mov eax, ecx
    add eax, edx
    jmp print_result

do_sub:
    mov eax, ecx
    sub eax, edx
    jmp print_result

do_mul:
    mov eax, ecx
    imul eax, edx
    jmp print_result

do_div:
    cmp edx, 0
    je  exit_program
    mov eax, ecx
    cdq
    idiv edx
    jmp print_result

; ===== PRINT RESULT =====
; On entry: eax = result
print_result:
    ; --- handle negative ---
    mov dword [neg_flag], 0
    cmp eax, 0
    jge .build_digits
    neg eax
    mov dword [neg_flag], 1

.build_digits:
    ; Write digits into buffer[] LSB-first
    mov edi, buffer        ; write pointer
    mov ecx, 0             ; digit count
.digit_loop:
    xor edx, edx
    push ecx               ; save count across div (div trashes edx, ecx ok)
    mov ecx, 10
    div ecx                ; eax=quot, edx=remainder
    pop ecx
    add dl, '0'
    mov [edi], dl
    inc edi
    inc ecx
    cmp eax, 0
    jne .digit_loop

    ; append '-' sign if negative
    cmp dword [neg_flag], 1
    jne .print_label
    mov byte [edi], '-'
    inc edi
    inc ecx

.print_label:
    ; print "Result = "
    push ecx               ; save digit count
    push edi               ; save end pointer
    mov eax, 4
    mov ebx, 1
    mov ecx, msg
    mov edx, msg_len
    int 0x80
    pop edi                ; restore end pointer
    pop ecx                ; restore digit count

.print_loop:
    cmp ecx, 0
    je  .print_done
    dec edi                ; point to next digit (reverse order)
    push ecx
    push edi
    mov eax, 4
    mov ebx, 1
    mov ecx, edi
    mov edx, 1
    int 0x80
    pop edi
    pop ecx
    dec ecx
    jmp .print_loop

.print_done:
    ; print newline
    mov eax, 4
    mov ebx, 1
    mov ecx, newline
    mov edx, 1
    int 0x80
    jmp exit_program

exit_program:
    mov eax, 1
    xor ebx, ebx
    int 0x80