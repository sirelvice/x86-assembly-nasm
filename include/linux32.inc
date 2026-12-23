; include/linux32.inc - Linux i386 system call numbers and related constants.
;
; i386 system calls: number in EAX, arguments in EBX, ECX, EDX, ESI, EDI, EBP,
; then `int 0x80`. The result comes back in EAX; a value in -4095..-1 is a
; negated errno. All other registers are preserved by the kernel.

%ifndef LINUX32_INC
%define LINUX32_INC

%define SYS_EXIT    1
%define SYS_READ    3
%define SYS_WRITE   4

%define STDIN       0
%define STDOUT      1
%define STDERR      2

%define EINTR       4
%define EIO         5

%endif
