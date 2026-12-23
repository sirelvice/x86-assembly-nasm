; tests/lib64/test_sys.asm - system call wrappers, file errors, memory
; mapping and asm64_errno_text, against the real kernel.
;
; /proc/self/exe (this test's own ELF file) serves as a readable file that
; exists everywhere; "/" serves as a directory.

%include "harness.inc"

%define ENOENT  2
%define EBADF   9
%define EISDIR  21
%define EINVAL  22

section .rodata
    self        db "/proc/self/exe", 0
    root        db "/", 0
    missing     db "/nonexistent-asm64-test/file", 0
    elf_magic   db 0x7F, "ELF"
    noent_text  db "no such file or directory"
    noent_len   equ $ - noent_text
    unknown     db "unknown error"
    unknown_len equ $ - unknown

section .bss
    fd          resq 1
    st          resb ASM64_STAT_SIZE
    size        resq 1
    map         resq 1
    buf         resb 32

section .text
    global _start

_start:
; ---- open, read, lseek, close
    CALL3 asm64_sys_open, missing, ASM64_O_RDONLY, 0
    CHECK_EQ rax, -ENOENT, "open of a missing file returns -ENOENT"

    CALL3 asm64_sys_open, self, ASM64_O_RDONLY | ASM64_O_CLOEXEC, 0
    mov  [fd], rax
    test rax, rax
    ASSERT ns, "open of an existing file returns a descriptor"

    CALL3 asm64_sys_read, [fd], buf, 4
    CHECK_EQ rax, 4, "read returns the bytes read"
    mov  rdi, buf
    lea  rsi, [elf_magic]
    mov  edx, 4
    call t_bytes_eq
    CHECK_EQ32 eax, 1, "read stores the file's first bytes"

    CALL3 asm64_sys_lseek, [fd], 0, ASM64_SEEK_END
    mov  [size], rax
    cmp  rax, 64
    ASSERT g, "lseek to the end returns the file size"

    CALL3 asm64_sys_lseek, [fd], 1, ASM64_SEEK_SET
    CHECK_EQ rax, 1, "lseek from the start returns the new offset"
    CALL3 asm64_read_full, [fd], buf, 3
    CHECK_EQ rax, 3, "read_full after a seek reads the requested bytes"
    CHECK_EQ32 byte [buf], 'E', "read_full continues from the new offset"

    CALL3 asm64_sys_lseek, [fd], -1, ASM64_SEEK_SET
    CHECK_EQ rax, -EINVAL, "lseek to a negative offset returns -EINVAL"

    CALL3 asm64_sys_lseek, [fd], 0, ASM64_SEEK_SET
    CALL3 asm64_read_full, [fd], buf, 32
    CHECK_EQ rax, 32, "read_full fills the whole buffer from a regular file"

    CALL2 asm64_sys_fstat, [fd], st
    CHECK_EQ rax, 0, "fstat returns 0"
    mov  eax, [st + ASM64_STAT_MODE]
    and  eax, ASM64_S_IFMT
    CHECK_EQ32 eax, ASM64_S_IFREG, "fstat reports a regular file"
    mov  rax, [st + ASM64_STAT_ST_SIZE]
    CHECK_EQ rax, [size], "fstat reports the size lseek found"

    CALL4 asm64_pread_full, [fd], buf, 3, 1
    CHECK_EQ rax, 3, "pread_full reads the requested bytes"
    CHECK_EQ32 byte [buf], 'E', "pread_full reads at the given offset"
    CALL3 asm64_sys_lseek, [fd], 0, ASM64_SEEK_CUR
    CHECK_EQ rax, 32, "pread_full leaves the file position unchanged"
    mov  r8, [size]
    CALL4 asm64_pread_full, [fd], buf, 8, r8
    CHECK_EQ rax, 0, "pread_full at the end of the file returns 0"
    CALL4 asm64_sys_pread, [fd], buf, 1, -1
    CHECK_EQ rax, -EINVAL, "pread at a negative offset returns -EINVAL"

    CALL3 asm64_sys_write, [fd], buf, 1
    CHECK_EQ rax, -EBADF, "write to a read-only descriptor returns -EBADF"

; ---- mmap of the file
    mov  rdi, 0
    mov  rsi, [size]
    mov  edx, ASM64_PROT_READ
    mov  ecx, ASM64_MAP_PRIVATE
    mov  r8, [fd]
    xor  r9d, r9d
    CCALL asm64_sys_mmap
    mov  [map], rax
    cmp  rax, -4095
    ASSERT b, "mmap of a file returns an address"
    mov  rdi, [map]
    lea  rsi, [elf_magic]
    mov  edx, 4
    call t_bytes_eq
    CHECK_EQ32 eax, 1, "mmap shows the file contents"

    CALL1 asm64_sys_close, [fd]
    CHECK_EQ rax, 0, "close returns 0"
    mov  rax, [map]
    CHECK_EQ32 byte [rax + 1], 'E', "a mapping stays valid after its descriptor is closed"

    CALL2 asm64_sys_munmap, [map], [size]
    CHECK_EQ rax, 0, "munmap returns 0"

    CALL1 asm64_sys_close, [fd]
    CHECK_EQ rax, -EBADF, "close of a closed descriptor returns -EBADF"
    CALL3 asm64_sys_read, [fd], buf, 1
    CHECK_EQ rax, -EBADF, "read of a closed descriptor returns -EBADF"
    CALL3 asm64_read, [fd], buf, 1
    CHECK_EQ rax, -EBADF, "asm64_read passes errors through"
    CALL2 asm64_sys_fstat, [fd], st
    CHECK_EQ rax, -EBADF, "fstat of a closed descriptor returns -EBADF"

; ---- anonymous mappings and mapping errors
    mov  edi, 0
    mov  esi, 8192
    mov  edx, ASM64_PROT_READ | ASM64_PROT_WRITE
    mov  ecx, ASM64_MAP_PRIVATE | ASM64_MAP_ANONYMOUS
    mov  r8, -1
    xor  r9d, r9d
    CCALL asm64_sys_mmap
    mov  [map], rax
    cmp  rax, -4095
    ASSERT b, "anonymous mmap returns an address"
    mov  rax, [map]
    CHECK_EQ32 byte [rax + 8191], 0, "anonymous memory starts zeroed"
    mov  rax, [map]
    mov  byte [rax + 8191], 7
    CHECK_EQ32 byte [rax + 8191], 7, "anonymous memory is writable"
    mov  r8, [map]
    add  r8, 1
    CALL2 asm64_sys_munmap, r8, 4096
    CHECK_EQ rax, -EINVAL, "munmap of an unaligned address returns -EINVAL"
    CALL2 asm64_sys_munmap, [map], 8192
    CHECK_EQ rax, 0, "munmap of an anonymous mapping returns 0"

    mov  edi, 0
    mov  esi, 0
    mov  edx, ASM64_PROT_READ
    mov  ecx, ASM64_MAP_PRIVATE | ASM64_MAP_ANONYMOUS
    mov  r8, -1
    xor  r9d, r9d
    CCALL asm64_sys_mmap
    CHECK_EQ rax, -EINVAL, "mmap of length 0 returns -EINVAL"

; ---- directories
    CALL3 asm64_sys_open, root, ASM64_O_RDONLY, 0
    mov  [fd], rax
    test rax, rax
    ASSERT ns, "open of a directory for reading succeeds"
    CALL3 asm64_read, [fd], buf, 8
    CHECK_EQ rax, -EISDIR, "read of a directory returns -EISDIR"
    CALL1 asm64_sys_close, [fd]
    CHECK_EQ rax, 0, "close of the directory returns 0"

; ---- errno text
    CALL1 asm64_errno_text, -ENOENT
    CHECK_EQ qword [t_ret + 8], noent_len, "errno_text returns the length in RDX"
    mov  rdi, [t_ret]
    lea  rsi, [noent_text]
    mov  edx, noent_len
    call t_bytes_eq
    CHECK_EQ32 eax, 1, "errno_text describes -ENOENT"
    CALL1 asm64_errno_text, ENOENT
    CHECK_EQ qword [t_ret + 8], noent_len, "errno_text accepts a positive errno"
    CALL1 asm64_errno_text, 9999
    CHECK_EQ qword [t_ret + 8], unknown_len, "errno_text reports an unknown errno"
    mov  rdi, [t_ret]
    lea  rsi, [unknown]
    mov  edx, unknown_len
    call t_bytes_eq
    CHECK_EQ32 eax, 1, "errno_text text for an unknown errno"
    CALL1 asm64_errno_text, 0
    CHECK_EQ qword [t_ret + 8], unknown_len, "errno_text of 0 is unknown"

    jmp  t_finish

section .note.GNU-stack noalloc noexec nowrite progbits
