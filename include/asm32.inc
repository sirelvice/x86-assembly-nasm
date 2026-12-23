; include/asm32.inc - public interface of libasm32 (lib/x86/*.asm).
;
; Full reference: docs/library.md.
;
; Calling convention for every routine (i386 System V / cdecl):
;   - arguments are pushed right to left; the caller removes them
;   - the result is returned in EAX
;   - EAX, ECX and EDX may be clobbered; EBX, ESI, EDI, EBP and ESP are
;     preserved
;   - the direction flag must be clear on entry and is clear on return
;
; Every public symbol starts with asm32_ and every constant with ASM32_, so
; the library can be linked next to other code (including a C library)
; without name collisions.
;
; Routines whose name ends in _or_die, and asm32_die itself, do not return
; on failure: they print one "error: ..." line on stderr and exit with one
; of the ASM32_EXIT_* statuses.

%ifndef ASM32_INC
%define ASM32_INC

; Process exit statuses used throughout the repository
%define ASM32_EXIT_OK           0
%define ASM32_EXIT_INPUT        1   ; invalid input or unrepresentable result
%define ASM32_EXIT_ARITH        2   ; arithmetic overflow or division by zero
%define ASM32_EXIT_IO           3   ; read or write failure

; Status codes of the checked arithmetic routines
%define ASM32_OK                0
%define ASM32_E_OVERFLOW        1   ; the true result does not fit in 32 bits
%define ASM32_E_DIVZERO         2   ; division by zero

; asm32_read_line results (non-negative results are line lengths)
%define ASM32_RL_EOF            -1
%define ASM32_RL_TOO_LONG       -2
%define ASM32_RL_IO_ERROR       -3

; asm32_parse_int32 results
%define ASM32_PARSE_OK          0
%define ASM32_PARSE_INVALID     1
%define ASM32_PARSE_RANGE       2

; Longest decimal text of a 32-bit integer: "-2147483648"
%define ASM32_INT32_TEXT_MAX    11

%ifndef ASM32_IMPLEMENTATION
; lib/x86/mem.asm
extern asm32_memcpy         ; void *asm32_memcpy(void *dst, const void *src, size_t n)
extern asm32_memmove        ; void *asm32_memmove(void *dst, const void *src, size_t n)
extern asm32_memset         ; void *asm32_memset(void *dst, int c, size_t n)
extern asm32_memcmp         ; int   asm32_memcmp(const void *a, const void *b, size_t n)
; lib/x86/string.asm
extern asm32_strlen         ; size_t asm32_strlen(const char *s)
extern asm32_strcmp         ; int    asm32_strcmp(const char *a, const char *b)
extern asm32_strncmp        ; int    asm32_strncmp(const char *a, const char *b, size_t n)
extern asm32_strchr         ; char  *asm32_strchr(const char *s, int c)
; lib/x86/arith.asm
extern asm32_add_i32        ; int asm32_add_i32(int32_t a, int32_t b, int32_t *sum)
extern asm32_sub_i32        ; int asm32_sub_i32(int32_t a, int32_t b, int32_t *diff)
extern asm32_mul_i32        ; int asm32_mul_i32(int32_t a, int32_t b, int32_t *product)
extern asm32_div_i32        ; int asm32_div_i32(int32_t a, int32_t b, int32_t *quot, int32_t *rem)
; lib/x86/io.asm
extern asm32_read_line      ; int asm32_read_line(char *dst, int cap)
extern asm32_write_all      ; int asm32_write_all(int fd, const void *buf, int len)
; lib/x86/int32.asm
extern asm32_parse_int32    ; int asm32_parse_int32(const char *s, int len, int32_t *out)
extern asm32_format_int32   ; int asm32_format_int32(int32_t value, char *buf)
extern asm32_format_uint32  ; int asm32_format_uint32(uint32_t value, char *buf)
; lib/x86/runtime.asm
extern asm32_die                ; void asm32_die(const char *msg, int len, int status)
extern asm32_write_or_die       ; void asm32_write_or_die(const void *buf, int len)
extern asm32_read_line_or_die   ; int  asm32_read_line_or_die(char *dst, int cap)
extern asm32_read_int32_or_die  ; int32_t asm32_read_int32_or_die(void)
extern asm32_print_int32_line   ; void asm32_print_int32_line(const char *prefix, int len, int32_t v)
extern asm32_print_uint32_line  ; void asm32_print_uint32_line(const char *prefix, int len, uint32_t v)
extern asm32_check_arith_or_die ; void asm32_check_arith_or_die(int status)
%endif

%endif
