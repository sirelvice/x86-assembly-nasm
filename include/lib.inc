; include/lib.inc - interface to the shared routines in lib/x86/.
;
; Calling convention for every routine (i386 System V / cdecl):
;   - arguments are pushed right to left; the caller removes them
;   - the result is returned in EAX
;   - EAX, ECX and EDX may be clobbered; EBX, ESI, EDI and EBP are preserved
;   - the direction flag must be clear on entry and is clear on return
;
; Routines whose name ends in _or_die, and die itself, do not return on
; failure: they print an "error: ..." line on stderr and exit with one of the
; statuses below.

%ifndef LIB_INC
%define LIB_INC

; Process exit statuses used throughout the repository
%define EXIT_OK         0
%define EXIT_INPUT      1       ; invalid input or unrepresentable result
%define EXIT_ARITH      2       ; arithmetic overflow or division by zero
%define EXIT_IO         3       ; read or write failure

; read_line results (non-negative results are line lengths)
%define RL_EOF          -1
%define RL_TOO_LONG     -2
%define RL_IO_ERROR     -3

; parse_int32 results
%define PARSE_OK        0
%define PARSE_INVALID   1
%define PARSE_RANGE     2

; Longest decimal text of a 32-bit integer: "-2147483648"
%define INT32_TEXT_MAX  11

%ifndef LIB_IMPLEMENTATION
; lib/x86/io.asm
extern read_line            ; int read_line(char *dst, int cap)
extern write_all            ; int write_all(int fd, const void *buf, int len)
; lib/x86/int32.asm
extern parse_int32          ; int parse_int32(const char *s, int len, int32_t *out)
extern format_int32         ; int format_int32(int32_t value, char *buf)
extern format_uint32        ; int format_uint32(uint32_t value, char *buf)
; lib/x86/runtime.asm
extern die                  ; void die(const char *msg, int len, int status)
extern write_or_die         ; void write_or_die(const void *buf, int len)
extern read_line_or_die     ; int read_line_or_die(char *dst, int cap)
extern read_int32_or_die    ; int32_t read_int32_or_die(void)
extern print_int32_line     ; void print_int32_line(const char *prefix, int len, int32_t v)
extern print_uint32_line    ; void print_uint32_line(const char *prefix, int len, uint32_t v)
%endif

%endif
