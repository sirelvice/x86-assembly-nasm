; tests/lib/harness.inc - assertion macros for the libasm32 unit tests.
;
; A test program is a flat sequence of checks in _start that ends with
; `jmp t_finish`. Output is one line per check, "ok - <description>" or
; "not ok - <description>", followed by a summary line. The process exits
; with 0 only if every check passed (and at least one ran).
;
; The macros use EAX, ECX and EDX and may change EBX, ESI, EDI and EBP
; (CCALL loads them with canaries), so test code must not keep values in
; registers across a macro.

%ifndef HARNESS_INC
%define HARNESS_INC

%include "asm32.inc"

extern t_report             ; void t_report(int ok, const char *msg, int len)
extern t_check_abi          ; void t_check_abi(const char *name, int len)
extern t_bytes_eq           ; int  t_bytes_eq(const void *a, const void *b, int n)
extern t_bytes_all          ; int  t_bytes_all(const void *p, int value, int n)
extern t_guard_page         ; void *t_guard_page(void)
extern t_finish             ; jumped to, never returns
extern t_saved              ; register values captured by CCALL

; Offsets into t_saved
%define T_EBX    0
%define T_ESI    4
%define T_EDI    8
%define T_EBP   12
%define T_ESP   16          ; ESP after the call returned
%define T_FLAGS 20
%define T_EXPECT_ESP 24     ; ESP just before the call

; Canary values loaded into the callee-saved registers before each call
%define CANARY_EBX 0xB0B0B0B0
%define CANARY_ESI 0x51515151
%define CANARY_EDI 0xD1D1D1D1
%define CANARY_EBP 0xEBEBEBEB

; ASSERT cc, "description"
; Records a check that passes when condition code cc holds for the flags as
; they are now (for example after a cmp). cc is e, ne, l, g, b, a, ...
%macro ASSERT 2
[section .rodata]
%%msg db %2
%%len equ $ - %%msg
__?SECT?__
    set%+1 al
    movzx eax, al
    push %%len
    push %%msg
    push eax
    call t_report
    add  esp, 12
%endmacro

; CHECK_EQ operand, expected, "description"
; operand is a register or a dword memory reference.
%macro CHECK_EQ 3
    cmp  %1, %2
    ASSERT e, %3
%endmacro

; CCALL function, argument_count
; Calls a function whose arguments the test has already pushed, and checks
; the calling convention: EBX, ESI, EDI and EBP keep their values, ESP is
; unchanged by the callee, and the direction flag is clear on return. The
; scratch registers are loaded with junk so a routine cannot depend on them.
; Afterwards the arguments are removed and EAX holds the return value.
%macro CCALL 2
%defstr %%name %1
[section .rodata]
%%msg db %%name
%%len equ $ - %%msg
__?SECT?__
    mov  [t_saved + T_EXPECT_ESP], esp
    mov  ebx, CANARY_EBX
    mov  esi, CANARY_ESI
    mov  edi, CANARY_EDI
    mov  ebp, CANARY_EBP
    mov  ecx, 0x0C0C0C0C
    mov  edx, 0x0D0D0D0D
    mov  eax, 0x0A0A0A0A
    call %1
    mov  [t_saved + T_EBX], ebx
    mov  [t_saved + T_ESI], esi
    mov  [t_saved + T_EDI], edi
    mov  [t_saved + T_EBP], ebp
    mov  [t_saved + T_ESP], esp
    pushfd
    pop  dword [t_saved + T_FLAGS]
    push eax                    ; keep the return value across the check
    push %%len
    push %%msg
    call t_check_abi
    add  esp, 8
    pop  eax
    add  esp, 4 * %2
%endmacro

%endif
