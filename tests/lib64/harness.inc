; tests/lib64/harness.inc - assertion macros for the libasm64 unit tests.
;
; A test program is a flat sequence of checks in _start (where RSP is
; 16-byte aligned) that ends with `jmp t_finish`. Each check prints
; "ok - <description>" or "not ok - <description>"; the process exits with 0
; only if every check passed and at least one ran.
;
; The macros change RAX, RCX, RDX, RSI, RDI, R8-R11 and, through CCALL, the
; callee-saved registers, so test code must not keep values in registers
; across a macro. Do not push inside _start: the macros rely on RSP keeping
; its initial alignment.

%ifndef HARNESS64_INC
%define HARNESS64_INC

default rel
%include "asm64.inc"

extern t_report             ; void t_report(int ok, const char *msg, size_t len)
extern t_check_abi          ; void t_check_abi(const char *name, size_t len)
extern t_bytes_eq           ; int  t_bytes_eq(const void *a, const void *b, size_t n)
extern t_bytes_all          ; int  t_bytes_all(const void *p, int value, size_t n)
extern t_guard_page         ; void *t_guard_page(void)
extern t_finish             ; jumped to; never returns
extern t_saved              ; registers captured by CCALL
extern t_ret                ; RAX and RDX returned by the last CCALL

%define T_RBX          0
%define T_RBP          8
%define T_R12         16
%define T_R13         24
%define T_R14         32
%define T_R15         40
%define T_RSP_AFTER   48
%define T_FLAGS       56
%define T_RSP_ALIGNED 64
%define T_RSP_BEFORE  72

%define CANARY_RBX 0xB0B0B0B0B0B0B0B0
%define CANARY_RBP 0xEBEBEBEBEBEBEBEB
%define CANARY_R12 0x1212121212121212
%define CANARY_R13 0x1313131313131313
%define CANARY_R14 0x1414141414141414
%define CANARY_R15 0x1515151515151515

; ASSERT cc, "description": passes when condition code cc holds now
%macro ASSERT 2
[section .rodata]
%%msg db %2
%%len equ $ - %%msg
__?SECT?__
    set%+1 al
    movzx edi, al
    lea  rsi, [rel %%msg]
    mov  edx, %%len
    call t_report
%endmacro

; CHECK_EQ operand64, value64, "description"
; operand64 is a 64-bit register other than R11 or a qword memory reference.
%macro CHECK_EQ 3
    mov  r11, %2
    cmp  %1, r11
    ASSERT e, %3
%endmacro

; CHECK_EQ32 operand, imm32, "description": a direct 32-bit or byte compare
%macro CHECK_EQ32 3
    cmp  %1, %2
    ASSERT e, %3
%endmacro

; CCALL function
; Calls a function whose register arguments are already loaded, with RSP
; 16-byte aligned at the call. Callee-saved registers hold canaries and the
; unused scratch registers hold junk. Afterwards one check reports whether
; RBX, RBP and R12-R15 survived, RSP came back unchanged and DF is clear.
; RAX holds the return value; RAX and RDX are also saved at t_ret and
; t_ret + 8.
%macro CCALL 1
%defstr %%name %1
[section .rodata]
%%msg db %%name
%%len equ $ - %%msg
__?SECT?__
    mov  [t_saved + T_RSP_BEFORE], rsp
    and  rsp, -16
    mov  [t_saved + T_RSP_ALIGNED], rsp
    mov  rbx, CANARY_RBX
    mov  rbp, CANARY_RBP
    mov  r12, CANARY_R12
    mov  r13, CANARY_R13
    mov  r14, CANARY_R14
    mov  r15, CANARY_R15
    mov  rax, 0x0A0A0A0A0A0A0A0A
    mov  r10, 0x1010101010101010
    mov  r11, 0x1111111111111111
    call %1
    mov  [t_saved + T_RBX], rbx
    mov  [t_saved + T_RBP], rbp
    mov  [t_saved + T_R12], r12
    mov  [t_saved + T_R13], r13
    mov  [t_saved + T_R14], r14
    mov  [t_saved + T_R15], r15
    mov  [t_saved + T_RSP_AFTER], rsp
    pushfq
    pop  qword [t_saved + T_FLAGS]
    mov  rsp, [t_saved + T_RSP_BEFORE]
    mov  [t_ret], rax
    mov  [t_ret + 8], rdx
    lea  rdi, [rel %%msg]
    mov  esi, %%len
    call t_check_abi
    mov  rax, [t_ret]
%endmacro

; CALL1/CALL2/CALL3/CALL4 function, args...: load arguments, then CCALL.
; Later arguments must not name registers that earlier ones overwrite.
%macro CALL1 2
    mov  rdi, %2
    CCALL %1
%endmacro
%macro CALL2 3
    mov  rdi, %2
    mov  rsi, %3
    CCALL %1
%endmacro
%macro CALL3 4
    mov  rdi, %2
    mov  rsi, %3
    mov  rdx, %4
    CCALL %1
%endmacro
%macro CALL4 5
    mov  rdi, %2
    mov  rsi, %3
    mov  rdx, %4
    mov  rcx, %5
    CCALL %1
%endmacro

%endif
