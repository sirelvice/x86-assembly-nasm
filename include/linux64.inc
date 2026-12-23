; include/linux64.inc - Linux x86-64 system call numbers and constants.
;
; x86-64 system calls use the `syscall` instruction: the number goes in RAX,
; arguments in RDI, RSI, RDX, R10, R8, R9 (R10, not RCX, holds the fourth),
; and the result comes back in RAX. A result from -4095 to -1 is a negated
; errno. `syscall` overwrites RCX (return address) and R11 (saved RFLAGS);
; every other register is preserved.

%ifndef LINUX64_INC
%define LINUX64_INC

%define SYS64_READ      0
%define SYS64_WRITE     1
%define SYS64_OPEN      2
%define SYS64_CLOSE     3
%define SYS64_FSTAT     5
%define SYS64_LSEEK     8
%define SYS64_MMAP      9
%define SYS64_MPROTECT  10
%define SYS64_MUNMAP    11
%define SYS64_PREAD64   17
%define SYS64_EXIT      60

%define STDIN   0
%define STDOUT  1
%define STDERR  2

%define EINTR   4
%define EIO     5
%define EBADF   9

%endif
