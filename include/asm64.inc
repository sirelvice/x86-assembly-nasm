; include/asm64.inc - public interface of libasm64 (lib/x86_64/*.asm).
;
; Full reference: docs/library64.md.
;
; Calling convention for every routine (AMD64 System V ABI):
;   - integer and pointer arguments in RDI, RSI, RDX, RCX, R8, R9
;   - the result in RAX (asm64_errno_text also returns a length in RDX)
;   - RAX, RCX, RDX, RSI, RDI, R8-R11 may be clobbered; RBX, RBP, R12-R15
;     and RSP are preserved
;   - RSP must be 16-byte aligned at the call instruction
;   - the direction flag must be clear on entry and is clear on return
;
; Public symbols start with asm64_ and constants with ASM64_. Routines whose
; name contains "die" print one "error: ..." line on stderr and exit.

%ifndef ASM64_INC
%define ASM64_INC

; Process exit statuses (the same values as the 32-bit library)
%define ASM64_EXIT_OK       0
%define ASM64_EXIT_INPUT    1
%define ASM64_EXIT_ARITH    2
%define ASM64_EXIT_IO       3

; Checked arithmetic status codes
%define ASM64_OK            0
%define ASM64_E_OVERFLOW    1
%define ASM64_E_DIVZERO     2

; Parsing status codes
%define ASM64_PARSE_OK      0
%define ASM64_PARSE_INVALID 1
%define ASM64_PARSE_RANGE   2

; asm64_reader_getc and asm64_read_line results (non-negative: data)
%define ASM64_RL_EOF        -1
%define ASM64_RL_TOO_LONG   -2
%define ASM64_RL_IO_ERROR   -3  ; the negated errno is in the reader's error field

; Longest decimal text of a 64-bit integer: "-9223372036854775808" and
; "18446744073709551615" are both 20 bytes
%define ASM64_INT64_TEXT_MAX 20

; Buffered reader: caller-allocated, ASM64_READER_SIZE bytes, 8-byte aligned
%define ASM64_READER_FD     0
%define ASM64_READER_BUF    8
%define ASM64_READER_CAP    16
%define ASM64_READER_POS    24
%define ASM64_READER_LEN    32
%define ASM64_READER_EOF    40
%define ASM64_READER_ERROR  48
%define ASM64_READER_SIZE   56

; Buffered writer: caller-allocated, ASM64_WRITER_SIZE bytes, 8-byte aligned
%define ASM64_WRITER_FD     0
%define ASM64_WRITER_BUF    8
%define ASM64_WRITER_CAP    16
%define ASM64_WRITER_LEN    24
%define ASM64_WRITER_SIZE   32

; open(2) flags and mode bits
%define ASM64_O_RDONLY      0
%define ASM64_O_WRONLY      1
%define ASM64_O_RDWR        2
%define ASM64_O_CREAT       0x40
%define ASM64_O_TRUNC       0x200
%define ASM64_O_APPEND      0x400
%define ASM64_O_CLOEXEC     0x80000

; lseek(2) whence
%define ASM64_SEEK_SET      0
%define ASM64_SEEK_CUR      1
%define ASM64_SEEK_END      2

; fstat(2): struct stat is ASM64_STAT_SIZE bytes; st_mode is a 32-bit field
%define ASM64_STAT_SIZE     144
%define ASM64_STAT_MODE     24
%define ASM64_STAT_ST_SIZE  48
%define ASM64_S_IFMT        0xF000
%define ASM64_S_IFREG       0x8000

; mmap(2) protection and flags
%define ASM64_PROT_NONE     0
%define ASM64_PROT_READ     1
%define ASM64_PROT_WRITE    2
%define ASM64_MAP_SHARED    1
%define ASM64_MAP_PRIVATE   2
%define ASM64_MAP_ANONYMOUS 0x20

%ifndef ASM64_IMPLEMENTATION
; lib/x86_64/mem.asm
extern asm64_memcpy         ; void *asm64_memcpy(void *dst, const void *src, size_t n)
extern asm64_memmove        ; void *asm64_memmove(void *dst, const void *src, size_t n)
extern asm64_memset         ; void *asm64_memset(void *dst, int c, size_t n)
extern asm64_memcmp         ; int   asm64_memcmp(const void *a, const void *b, size_t n)
; lib/x86_64/string.asm
extern asm64_strlen         ; size_t asm64_strlen(const char *s)
extern asm64_strcmp         ; int    asm64_strcmp(const char *a, const char *b)
extern asm64_strncmp        ; int    asm64_strncmp(const char *a, const char *b, size_t n)
extern asm64_strchr         ; char  *asm64_strchr(const char *s, int c)
extern asm64_memchr         ; void  *asm64_memchr(const void *s, int c, size_t n)
; lib/x86_64/arith.asm
extern asm64_add_i64        ; int asm64_add_i64(int64_t a, int64_t b, int64_t *sum)
extern asm64_sub_i64        ; int asm64_sub_i64(int64_t a, int64_t b, int64_t *diff)
extern asm64_mul_i64        ; int asm64_mul_i64(int64_t a, int64_t b, int64_t *product)
extern asm64_div_i64        ; int asm64_div_i64(int64_t a, int64_t b, int64_t *quot, int64_t *rem)
; lib/x86_64/int64.asm
extern asm64_parse_i64      ; int    asm64_parse_i64(const char *s, size_t len, int64_t *out)
extern asm64_parse_u64      ; int    asm64_parse_u64(const char *s, size_t len, uint64_t *out)
extern asm64_format_i64     ; size_t asm64_format_i64(int64_t v, char *buf)
extern asm64_format_u64     ; size_t asm64_format_u64(uint64_t v, char *buf)
extern asm64_format_hex     ; size_t asm64_format_hex(uint64_t v, size_t min_digits, char *buf)
; lib/x86_64/sys.asm (raw system calls: result or negated errno)
extern asm64_sys_read       ; ssize_t asm64_sys_read(int fd, void *buf, size_t n)
extern asm64_sys_write      ; ssize_t asm64_sys_write(int fd, const void *buf, size_t n)
extern asm64_sys_pread      ; ssize_t asm64_sys_pread(int fd, void *buf, size_t n, off_t off)
extern asm64_sys_fstat      ; int     asm64_sys_fstat(int fd, struct stat *st)
extern asm64_sys_open       ; int     asm64_sys_open(const char *path, int flags, int mode)
extern asm64_sys_close      ; int     asm64_sys_close(int fd)
extern asm64_sys_lseek      ; off_t   asm64_sys_lseek(int fd, off_t offset, int whence)
extern asm64_sys_mmap       ; void   *asm64_sys_mmap(void *addr, size_t len, int prot, int flags, int fd, off_t off)
extern asm64_sys_munmap     ; int     asm64_sys_munmap(void *addr, size_t len)
extern asm64_exit           ; void    asm64_exit(int status), does not return
; lib/x86_64/io.asm
extern asm64_read           ; ssize_t asm64_read(int fd, void *buf, size_t n)
extern asm64_read_full      ; ssize_t asm64_read_full(int fd, void *buf, size_t n)
extern asm64_pread_full     ; ssize_t asm64_pread_full(int fd, void *buf, size_t n, off_t off)
extern asm64_write_all      ; ssize_t asm64_write_all(int fd, const void *buf, size_t n)
; lib/x86_64/bufio.asm
extern asm64_reader_init    ; void    asm64_reader_init(reader *r, int fd, void *buf, size_t cap)
extern asm64_reader_getc    ; int64_t asm64_reader_getc(reader *r)
extern asm64_read_line      ; int64_t asm64_read_line(reader *r, char *dst, size_t cap)
extern asm64_writer_init    ; void    asm64_writer_init(writer *w, int fd, void *buf, size_t cap)
extern asm64_writer_write   ; ssize_t asm64_writer_write(writer *w, const void *data, size_t n)
extern asm64_writer_flush   ; ssize_t asm64_writer_flush(writer *w)
; lib/x86_64/runtime.asm
extern asm64_die            ; void asm64_die(const char *msg, size_t len, int status)
extern asm64_die_errno      ; void asm64_die_errno(const char *what, size_t len, int64_t err, int status)
extern asm64_errno_text     ; {char *, size_t} asm64_errno_text(int64_t err)
extern asm64_write_or_die   ; void asm64_write_or_die(const void *buf, size_t len)
extern asm64_check_arith_or_die ; void asm64_check_arith_or_die(int status)
%endif

%endif
