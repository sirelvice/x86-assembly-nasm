; Program: call and ret with the cdecl convention
;
; Shows how a function is called, how it receives arguments and how it
; returns a value, using both libasm32 routines and a function defined here.
;
; Output (with the default values):
;   strlen("call and ret") = 12
;   sum = 56
;
; What happens on `call fn`:
;   1. the caller pushes the arguments, last argument first
;   2. `call` pushes the return address and jumps to fn
;   3. fn builds a stack frame (push ebp / mov ebp, esp), so its arguments
;      are at [ebp+8], [ebp+12], ... and its locals at [ebp-4], [ebp-8], ...
;   4. fn leaves its result in EAX, restores the registers it must preserve
;      (EBX, ESI, EDI, EBP) and executes `ret`, which pops the return address
;   5. the caller removes the arguments with `add esp, 4 * count`
;
; The values to sum can be changed when assembling, for example
;   nasm ... "-DVALUES=2147483647,1"
; which makes the sum overflow: the program then prints
; "error: arithmetic overflow" and exits with status 2.
;
; Exit status: 0 success; 2 overflow; 3 write failure.
;
; Build: make  (see docs/build-and-test.md; this program links libasm32.a)

%include "linux32.inc"
%include "asm32.inc"

%ifndef VALUES
%define VALUES 7, -3, 12, 40
%endif

section .rodata
    text        db "call and ret", 0
    len_msg     db 'strlen("call and ret") = '
    len_msg_len equ $ - len_msg
    sum_msg     db "sum = "
    sum_msg_len equ $ - sum_msg

    values      dd VALUES
    count       equ ($ - values) / 4

section .bss
    total       resd 1

section .text
    global _start

; int sum_array(const int32_t *values, int count, int32_t *out)
;
; Adds count values with asm32_add_i32. Returns ASM32_OK and stores the sum
; in *out, or returns ASM32_E_OVERFLOW and leaves *out unchanged.
;
; Stack frame after the prologue:
;   [ebp+16]  out
;   [ebp+12]  count
;   [ebp+8]   values
;   [ebp+4]   return address
;   [ebp]     caller's EBP
;   [ebp-4]   running sum (local)
;   [ebp-8]   saved ESI
;   [ebp-12]  saved EDI
sum_array:
    push ebp
    mov  ebp, esp
    sub  esp, 4                 ; room for the local
    push esi                    ; callee-saved: restore before ret
    push edi

    mov  dword [ebp-4], 0
    mov  esi, [ebp+8]           ; ESI = current element
    mov  edi, [ebp+12]          ; EDI = elements left
    xor  eax, eax               ; status ASM32_OK if count is 0
.next:
    test edi, edi
    jz   .done
    lea  eax, [ebp-4]
    push eax                    ; int32_t *result = &sum
    push dword [esi]            ; b = values[i]
    push dword [ebp-4]          ; a = sum
    call asm32_add_i32          ; EAX = status; ECX and EDX may change
    add  esp, 12
    test eax, eax
    jnz  .return                ; overflow: return the status as it is
    add  esi, 4
    dec  edi
    jmp  .next
.done:
    mov  ecx, [ebp+16]
    mov  edx, [ebp-4]
    mov  [ecx], edx             ; *out = sum
.return:
    pop  edi
    pop  esi
    mov  esp, ebp               ; drop the local
    pop  ebp
    ret

_start:
; ---- a library function that returns a value: asm32_strlen ----
    push text
    call asm32_strlen           ; EAX = 12
    add  esp, 4

    push eax
    push len_msg_len
    push len_msg
    call asm32_print_uint32_line
    add  esp, 12

; ---- a function defined above, which itself calls the library ----
    push total
    push count
    push values
    call sum_array
    add  esp, 12

    push eax
    call asm32_check_arith_or_die   ; exits if the status is not ASM32_OK
    add  esp, 4

    push dword [total]
    push sum_msg_len
    push sum_msg
    call asm32_print_int32_line
    add  esp, 12

    mov  eax, SYS_EXIT
    mov  ebx, ASM32_EXIT_OK
    int  0x80

; Mark the stack non-executable. Without this note ld emits no PT_GNU_STACK
; header and the kernel maps the stack and data as executable.
section .note.GNU-stack noalloc noexec nowrite progbits
