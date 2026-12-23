; tools/elfinspect - display the headers of an ELF32/i386 or ELF64/x86-64 file
;
; Usage: elfinspect [-hlSa] [--] FILE
;        elfinspect --help
; See docs/elfinspect.md for the output format and the validation rules.
;
; Structure:
;   _start          parse the arguments into the parts wanted and the path
;   open_input      open FILE without blocking, require a regular file and
;                   take its size from fstat
;   load_header     read and validate the ELF header
;   load_tables     validate the program and section header tables and the
;                   section name table, and resolve extended numbering
;   print_*         read one table entry at a time and print it
;
; The file is never mapped, loaded or executed. Every read is a pread of a
; range that was first checked against the file size, with overflow checks;
; a read that returns fewer bytes than that range means the file changed
; while it was being read and is reported. Memory use is fixed: no buffer
; size depends on the file's metadata.
;
; Exit status: 0 success; 1 invalid command line; 2 not a supported or
; well-formed ELF file, or warnings were reported; 3 open, read, write or
; close failure. Errors are one "error: ..." line, warnings "warning: ..."
; lines, on stderr.

default rel
%include "asm64.inc"

%define OUT_SIZE    65536
%define LINE_CAP    1024
%define NAME_MAX    256         ; bytes of a section name read at most
%define EI_NIDENT   16
%define O_NOCTTY    0x100
%define O_NONBLOCK  0x800       ; opening a FIFO or device must not block
%define EXIT_BAD    2

%define WANT_HEADER   1
%define WANT_PROGRAMS 2
%define WANT_SECTIONS 4

%define PT_LOAD      1
%define PT_GNU_STACK 0x6474e551
%define PF_X         1
%define PF_W         2
%define PF_R         4
%define SHT_NULL     0
%define SHT_STRTAB   3
%define SHT_NOBITS   8
%define PN_XNUM      0xffff
%define SHN_XINDEX   0xffff

; Header fields are decoded into arrays of qwords, zero-extended, so the
; rest of the program does not depend on the class. Field indexes:
%define E_TYPE       0
%define E_MACHINE    1
%define E_VERSION    2
%define E_ENTRY      3
%define E_PHOFF      4
%define E_SHOFF      5
%define E_FLAGS      6
%define E_EHSIZE     7
%define E_PHENTSIZE  8
%define E_PHNUM      9
%define E_SHENTSIZE  10
%define E_SHNUM      11
%define E_SHSTRNDX   12
%define EH_FIELDS    13

%define P_TYPE       0
%define P_FLAGS      1
%define P_OFFSET     2
%define P_VADDR      3
%define P_FILESZ     4
%define P_MEMSZ      5
%define P_ALIGN      6
%define PH_FIELDS    7

%define S_NAME       0
%define S_TYPE       1
%define S_FLAGS      2
%define S_ADDR       3
%define S_OFFSET     4
%define S_SIZE       5
%define S_LINK       6
%define S_INFO       7
%define S_ALIGN      8
%define SH_FIELDS    9

; BAD msg / BAD_NUM msg, value: report a malformed file and exit 2.
%macro BAD 1
    lea  rdi, [%1]
    xor  edx, edx
    mov  ecx, EXIT_BAD
    jmp  fail
%endmacro
%macro BAD_NUM 2
    mov  rsi, %2
    lea  rdi, [%1]
    mov  edx, 1
    mov  ecx, EXIT_BAD
    jmp  fail
%endmacro

section .rodata
help_text:
    db "Usage: elfinspect [-hlSa] [--] FILE", 10
    db "Display the headers of an ELF32 (i386) or ELF64 (x86-64) file.", 10
    db 10
    db "  -h          the ELF header", 10
    db "  -l          the program headers, the stack and W+X segment summary", 10
    db "  -S          the section headers", 10
    db "  -a          all of the above (the default)", 10
    db "  --          end of options; the next argument is the file", 10
    db "  --help      display this help and exit", 10
    db 10
    db "Options can be combined, as in -hl. The file is only read, never loaded", 10
    db "or executed. Exit status: 0 success, 1 invalid command line, 2 not a", 10
    db "supported or well-formed ELF file or warnings reported, 3 I/O error.", 10
help_len equ $ - help_text

    opt_help    db "--help", 0

%macro MSG 2
    %1 db %2
    %1_len equ $ - %1
%endmacro
    MSG m_unknown,   "error: unknown option: "
    MSG m_no_file,   "error: missing file operand"
    MSG m_two_files, "error: too many file operands: "
    MSG m_open,      "error: cannot open file"
    MSG m_stat,      "error: cannot get file status"
    MSG m_read,      "error: read failed"
    MSG m_write,     "error: write failed"
    MSG m_close,     "error: close failed"
    newline     db 10

; fatal messages (after "error: ")
    f_not_regular   db "not a regular file", 0
    f_changed       db "file changed while reading", 0
    f_not_elf       db "not an ELF file", 0
    f_trunc         db "truncated ELF header", 0
    f_class         db "invalid ELF class: ", 0
    f_big_endian    db "unsupported byte order: big-endian", 0
    f_data          db "invalid byte order: ", 0
    f_ident_version db "invalid ELF identification version: ", 0
    f_arch32        db "unsupported architecture for ELF32: machine ", 0
    f_arch64        db "unsupported architecture for ELF64: machine ", 0
    f_version       db "invalid ELF version: ", 0
    f_ehsize        db "invalid ELF header size: ", 0
    f_shentsize     db "invalid section header size: ", 0
    f_sht_bounds    db "section header table out of bounds", 0
    f_shnum_no_sht  db "section header count is not 0 but the table offset is 0", 0
    f_xnum_no_sht   db "extended program header count needs section header 0", 0
    f_phnum_no_pht  db "program header count is not 0 but the table offset is 0", 0
    f_phentsize     db "invalid program header size: ", 0
    f_pht_bounds    db "program header table out of bounds", 0
    f_shstrndx      db "section name table index out of range: ", 0
    f_shstr_type    db "section name table is not a string table", 0
    f_shstr_bounds  db "section name table out of bounds", 0

; warnings (after "warning: <prefix><index>")
    s_error         db "error: ", 0
    s_warning       db "warning: ", 0
    s_program       db "program header ", 0
    s_section       db "section ", 0
    w_seg_eof       db ": segment extends past end of file", 0
    w_filesz        db ": file size larger than memory size", 0
    w_data_eof      db ": data extends past end of file", 0
    w_name_range    db ": name offset out of range", 0
    w_name_unterm   db ": name not terminated", 0
    w_name_long     db ": name longer than 255 bytes", 0

; output text
    s_indent        db "  ", 0
    s_lparen        db " (", 0
    s_rparen        db ")", 0
    s_plus          db "+", 0
    s_wx            db " W+X", 0
    s_from_s0       db " (from section 0)", 0
    s_none          db "  none", 0
    s_invalid       db "<invalid>"
    s_invalid_len   equ $ - s_invalid
    h_elf           db "ELF header", 0
    h_programs      db "Program headers (", 0
    h_sections      db "Section headers (", 0
    l_class         db "Class", 0
    l_data          db "Byte order", 0
    l_version       db "ELF version", 0
    l_osabi         db "OS/ABI", 0
    l_abiversion    db "ABI version", 0
    l_type          db "Type", 0
    l_machine       db "Machine", 0
    l_entry         db "Entry point", 0
    l_phoff         db "Program header offset", 0
    l_shoff         db "Section header offset", 0
    l_flags         db "Flags", 0
    l_ehsize        db "Header size", 0
    l_phentsize     db "Program header size", 0
    l_phnum         db "Program header count", 0
    l_shentsize     db "Section header size", 0
    l_shnum         db "Section header count", 0
    l_shstrndx      db "Section name table index", 0
    v_elf32         db "ELF32", 0
    v_elf64         db "ELF64", 0
    v_little        db "little-endian", 0
    v_current       db "1 (current)", 0
    v_sysv          db "System V", 0
    v_gnu           db "GNU/Linux", 0
    v_unknown       db "unknown", 0
    v_i386          db "i386 (3)", 0
    v_x86_64        db "x86-64 (62)", 0
    s_stack_exec    db "  Stack: executable (PT_GNU_STACK has the E flag)", 0
    s_stack_noexec  db "  Stack: not executable (PT_GNU_STACK without the E flag)", 0
    s_stack_none    db "  Stack: not specified (no PT_GNU_STACK; the system default applies)", 0
    s_wx_count      db "  Writable and executable LOAD segments: ", 0
    c_index         db "Index", 0
    c_name          db "Name", 0
    c_type          db "Type", 0
    c_offset        db "Offset", 0
    c_vaddr         db "VirtAddr", 0
    c_filesz        db "FileSize", 0
    c_memsz         db "MemSize", 0
    c_address       db "Address", 0
    c_size          db "Size", 0
    c_align         db "Align", 0
    c_flags         db "Flags", 0

    n_et_none       db "NONE (no file type)", 0
    n_et_rel        db "REL (relocatable file)", 0
    n_et_exec       db "EXEC (executable file)", 0
    n_et_dyn        db "DYN (shared object or position-independent executable)", 0
    n_et_core       db "CORE (core file)", 0
    n_null          db "NULL", 0
    n_load          db "LOAD", 0
    n_dynamic       db "DYNAMIC", 0
    n_interp        db "INTERP", 0
    n_note          db "NOTE", 0
    n_shlib         db "SHLIB", 0
    n_phdr          db "PHDR", 0
    n_tls           db "TLS", 0
    n_gnu_eh_frame  db "GNU_EH_FRAME", 0
    n_gnu_stack     db "GNU_STACK", 0
    n_gnu_relro     db "GNU_RELRO", 0
    n_gnu_property  db "GNU_PROPERTY", 0
    n_progbits      db "PROGBITS", 0
    n_symtab        db "SYMTAB", 0
    n_strtab        db "STRTAB", 0
    n_rela          db "RELA", 0
    n_hash          db "HASH", 0
    n_nobits        db "NOBITS", 0
    n_rel           db "REL", 0
    n_dynsym        db "DYNSYM", 0
    n_init_array    db "INIT_ARRAY", 0
    n_fini_array    db "FINI_ARRAY", 0
    n_preinit_array db "PREINIT_ARRAY", 0
    n_group         db "GROUP", 0
    n_symtab_shndx  db "SYMTAB_SHNDX", 0
    n_gnu_hash      db "GNU_HASH", 0
    n_verdef        db "VERDEF", 0
    n_verneed       db "VERNEED", 0
    n_versym        db "VERSYM", 0
    n_x86_64_unwind db "X86_64_UNWIND", 0

; Field layouts: (offset, width) byte pairs in the order of the indexes above.
eh32_layout: db 16,2, 18,2, 20,4, 24,4, 28,4, 32,4, 36,4, 40,2, 42,2, 44,2, 46,2, 48,2, 50,2
eh64_layout: db 16,2, 18,2, 20,4, 24,8, 32,8, 40,8, 48,4, 52,2, 54,2, 56,2, 58,2, 60,2, 62,2
ph32_layout: db 0,4, 24,4, 4,4, 8,4, 16,4, 20,4, 28,4
ph64_layout: db 0,4, 4,4, 8,8, 16,8, 32,8, 40,8, 48,8
sh32_layout: db 0,4, 4,4, 8,4, 12,4, 16,4, 20,4, 24,4, 28,4, 32,4
sh64_layout: db 0,4, 4,4, 8,8, 16,8, 24,8, 32,8, 40,4, 44,4, 48,8

; Name tables: (value, name) qword pairs, ended by a null name.
align 8
et_names:
    dq 0, n_et_none, 1, n_et_rel, 2, n_et_exec, 3, n_et_dyn, 4, n_et_core
    dq 0, 0
pt_names:
    dq 0, n_null, 1, n_load, 2, n_dynamic, 3, n_interp, 4, n_note
    dq 5, n_shlib, 6, n_phdr, 7, n_tls
    dq 0x6474e550, n_gnu_eh_frame, 0x6474e551, n_gnu_stack
    dq 0x6474e552, n_gnu_relro, 0x6474e553, n_gnu_property
    dq 0, 0
sht_names_x86_64:               ; x86-64 only, then the common names
    dq 0x70000001, n_x86_64_unwind
sht_names:
    dq 0, n_null, 1, n_progbits, 2, n_symtab, 3, n_strtab, 4, n_rela
    dq 5, n_hash, 6, n_dynamic, 7, n_note, 8, n_nobits, 9, n_rel
    dq 10, n_shlib, 11, n_dynsym, 14, n_init_array, 15, n_fini_array
    dq 16, n_preinit_array, 17, n_group, 18, n_symtab_shndx
    dq 0x6ffffff6, n_gnu_hash, 0x6ffffffd, n_verdef
    dq 0x6ffffffe, n_verneed, 0x6fffffff, n_versym
    dq 0, 0
; Section flag letters: (mask, letter), ended by a zero mask.
shf_letters:
    dq 0x1, 'W', 0x2, 'A', 0x4, 'X', 0x10, 'M', 0x20, 'S', 0x40, 'I'
    dq 0x80, 'L', 0x100, 'O', 0x200, 'G', 0x400, 'T', 0x800, 'C'
    dq 0x200000, 'R', 0x80000000, 'E'
    dq 0, 0
; Table columns: (title, width), width -1 = address width + 2.
ph_columns:
    dq c_index, 6, c_type, 14, c_offset, -1, c_vaddr, -1, c_filesz, -1
    dq c_memsz, -1, c_align, 11, c_flags, 0
    dq 0, 0
sh_columns:
    dq c_index, 6, c_name, 20, c_type, 14, c_address, -1, c_offset, -1
    dq c_size, -1, c_align, 11, c_flags, 0
    dq 0, 0

section .data
    fd          dq -1
    bad_opt     db "-?", 0      ; "-X" for an unknown short option

section .bss align=8
    path        resq 1
    owned       resq 1          ; 1 if fd must be closed
    want        resq 1          ; WANT_* bits
    fsize       resq 1          ; file size from fstat
    warnings    resq 1
    line_len    resq 1
    name_warn   resq 1          ; warning text for the current section name
    ; class-dependent parameters
    is64        resq 1
    hexw        resq 1          ; hex digits of an address: 8 or 16
    ehsize_req  resq 1
    phent_req   resq 1
    shent_req   resq 1
    machine_req resq 1
    arch_msg    resq 1
    eh_layout   resq 1
    ph_layout   resq 1
    sh_layout   resq 1
    ; resolved counts (extended numbering applied)
    phnum       resq 1
    shnum       resq 1
    shstrndx    resq 1
    x_phnum     resq 1          ; 1 if the value came from section 0
    x_shnum     resq 1
    x_shstrndx  resq 1
    has_names   resq 1
    str_off     resq 1          ; section name table, validated in bounds
    str_size    resq 1
    eh          resq EH_FIELDS
    ph          resq PH_FIELDS
    sh          resq SH_FIELDS
    s0          resq SH_FIELDS
    st          resb ASM64_STAT_SIZE
    ehdr        resb 64
    rawbuf      resb 64         ; one table entry
    numbuf      resb 32
    name_raw    resb NAME_MAX
    name_buf    resb NAME_MAX
    line        resb LINE_CAP
    writer      resb ASM64_WRITER_SIZE
    out_buf     resb OUT_SIZE

section .text
    global _start

; ------------------------------------------------------------ arguments
; RBX = argc, R12 = argv, R13 = next index, R14 = 1 after "--"
_start:
    mov  rbx, [rsp]
    lea  r12, [rsp + 8]
    mov  r13d, 1
    xor  r14d, r14d
.next_arg:
    cmp  r13, rbx
    jae  .args_done
    mov  r15, [r12 + 8*r13]
    inc  r13
    test r14d, r14d
    jnz  .operand
    cmp  byte [r15], '-'
    jne  .operand
    cmp  byte [r15 + 1], 0
    je   .operand               ; "-" alone is a file name
    cmp  byte [r15 + 1], '-'
    jne  .short
    cmp  byte [r15 + 2], 0
    jne  .long
    mov  r14d, 1                ; "--"
    jmp  .next_arg
.long:
    mov  rdi, r15
    lea  rsi, [opt_help]
    call asm64_strcmp
    test eax, eax
    jz   show_help
    lea  rdi, [m_unknown]
    mov  esi, m_unknown_len
    mov  rdx, r15
    jmp  usage_error
.short:
    lea  rsi, [r15 + 1]
.letter:
    movzx eax, byte [rsi]
    test eax, eax
    jz   .next_arg
    inc  rsi
    mov  ecx, WANT_HEADER
    cmp  eax, 'h'
    je   .want
    mov  ecx, WANT_PROGRAMS
    cmp  eax, 'l'
    je   .want
    mov  ecx, WANT_SECTIONS
    cmp  eax, 'S'
    je   .want
    mov  ecx, WANT_HEADER | WANT_PROGRAMS | WANT_SECTIONS
    cmp  eax, 'a'
    je   .want
    mov  [bad_opt + 1], al
    lea  rdi, [m_unknown]
    mov  esi, m_unknown_len
    lea  rdx, [bad_opt]
    jmp  usage_error
.want:
    or   [want], rcx
    jmp  .letter

.operand:
    cmp  qword [path], 0
    jne  .two_files
    mov  [path], r15
    jmp  .next_arg
.two_files:
    lea  rdi, [m_two_files]
    mov  esi, m_two_files_len
    mov  rdx, r15
    jmp  usage_error

.args_done:
    cmp  qword [path], 0
    jne  .defaults
    lea  rdi, [m_no_file]
    mov  esi, m_no_file_len
    xor  edx, edx
    jmp  usage_error
.defaults:
    cmp  qword [want], 0
    jne  main
    mov  qword [want], WANT_HEADER | WANT_PROGRAMS | WANT_SECTIONS

; ---------------------------------------------------------------- main
; Everything is validated before anything is printed.
main:
    call open_input
    call load_header
    call load_tables
    lea  rdi, [writer]
    mov  esi, 1
    lea  rdx, [out_buf]
    mov  ecx, OUT_SIZE
    call asm64_writer_init
    xor  ebx, ebx               ; parts printed so far
    test qword [want], WANT_HEADER
    jz   .programs
    call print_header
    inc  ebx
.programs:
    test qword [want], WANT_PROGRAMS
    jz   .sections
    test ebx, ebx
    jz   .p
    call lb_out                 ; blank line between parts
.p: call print_programs
    inc  ebx
.sections:
    test qword [want], WANT_SECTIONS
    jz   .finish
    test ebx, ebx
    jz   .s
    call lb_out
.s: call print_sections
.finish:
    lea  rdi, [writer]
    call asm64_writer_flush
    test rax, rax
    jnz  write_failed
    mov  rdi, [fd]
    mov  qword [owned], 0       ; never close twice, even on failure
    call asm64_sys_close
    test rax, rax
    jnz  .close_failed
    xor  edi, edi
    cmp  qword [warnings], 0
    je   .exit
    mov  edi, EXIT_BAD
.exit:
    call asm64_exit
.close_failed:
    lea  rdi, [m_close]
    mov  esi, m_close_len
    mov  rdx, rax
    jmp  io_error

show_help:
    lea  rdi, [help_text]
    mov  esi, help_len
    call asm64_write_or_die
    xor  edi, edi
    call asm64_exit

; ------------------------------------------------------- error handling

; usage_error(msg, len, arg): writes msg, then arg if not NULL, then a
; newline to stderr, and exits with status 1. Never returns.
usage_error:
    and  rsp, -16
    mov  r12, rdx
    mov  rdx, rsi
    mov  rsi, rdi
    mov  edi, 2
    call asm64_write_all
    test r12, r12
    jz   .newline
    mov  rdi, r12
    call asm64_strlen
    mov  rdx, rax
    mov  rsi, r12
    mov  edi, 2
    call asm64_write_all
.newline:
    mov  edi, 2
    lea  rsi, [newline]
    mov  edx, 1
    call asm64_write_all
    mov  edi, ASM64_EXIT_INPUT
    call asm64_exit

; close_input: closes the file if it is still open. Errors are ignored:
; only used on paths that already report an error.
close_input:
    sub  rsp, 8
    cmp  qword [owned], 0
    je   .done
    mov  qword [owned], 0
    mov  rdi, [fd]
    call asm64_sys_close
.done:
    add  rsp, 8
    ret

; io_error(msg, len, -errno): closes the input and exits with status 3
; after "msg: <reason>". Output still buffered is discarded.
io_error:
    and  rsp, -16
    mov  rbx, rdi
    mov  r12, rsi
    mov  r13, rdx
    call close_input
    mov  rdi, rbx
    mov  rsi, r12
    mov  rdx, r13
    mov  ecx, ASM64_EXIT_IO
    call asm64_die_errno

write_failed:
    lea  rdi, [m_write]
    mov  esi, m_write_len
    mov  rdx, rax
    jmp  io_error

; fail(msg, value, has_value, status): writes "error: msg" and, if
; has_value, the value in decimal; closes the input and exits with status.
; Output still buffered is discarded. Never returns.
fail:
    and  rsp, -16
    mov  rbx, rdi
    mov  r12, rsi
    mov  r13d, edx
    mov  r14d, ecx
    mov  qword [line_len], 0
    lea  rdi, [s_error]
    call lb_z
    mov  rdi, rbx
    call lb_z
    test r13d, r13d
    jz   .write
    mov  rdi, r12
    call lb_dec
.write:
    call lb_take_line
    mov  edi, 2
    call asm64_write_all
    call close_input
    mov  edi, r14d
    call asm64_exit

; warn(prefix, index, msg): writes "warning: <prefix><index><msg>" to
; stderr and counts it. Output printed so far is flushed first, so the
; warning follows the line it is about on a terminal.
warn:
    push rbx
    push r12
    push r13
    mov  rbx, rdi
    mov  r12, rsi
    mov  r13, rdx
    lea  rdi, [writer]
    call asm64_writer_flush
    test rax, rax
    jnz  write_failed
    lea  rdi, [s_warning]
    call lb_z
    mov  rdi, rbx
    call lb_z
    mov  rdi, r12
    call lb_dec
    mov  rdi, r13
    call lb_z
    call lb_take_line
    mov  edi, 2
    call asm64_write_all        ; a failure to warn cannot be reported
    inc  qword [warnings]
    pop  r13
    pop  r12
    pop  rbx
    ret

; ---------------------------------------------------------------- input

; open_input: opens the file read-only and without blocking (a FIFO must
; not wait for a writer), and requires a regular file.
open_input:
    sub  rsp, 8
    mov  rdi, [path]
    mov  esi, ASM64_O_RDONLY | ASM64_O_CLOEXEC | O_NOCTTY | O_NONBLOCK
    xor  edx, edx
    call asm64_sys_open
    test rax, rax
    js   .open_failed
    mov  [fd], rax
    mov  qword [owned], 1
    mov  rdi, rax
    lea  rsi, [st]
    call asm64_sys_fstat
    test rax, rax
    js   .stat_failed
    mov  eax, [st + ASM64_STAT_MODE]
    and  eax, ASM64_S_IFMT
    cmp  eax, ASM64_S_IFREG
    jne  .not_regular
    mov  rax, [st + ASM64_STAT_ST_SIZE]
    mov  [fsize], rax
    add  rsp, 8
    ret
.open_failed:
    lea  rdi, [m_open]
    mov  esi, m_open_len
    mov  rdx, rax
    jmp  io_error
.stat_failed:
    lea  rdi, [m_stat]
    mov  esi, m_stat_len
    mov  rdx, rax
    jmp  io_error
.not_regular:
    BAD  f_not_regular

; read_at(buf, n, offset): reads exactly n bytes at offset or exits. The
; caller has checked that the range lies inside the file, so a short read
; means the file was truncated meanwhile.
read_at:
    push rbx
    mov  rbx, rsi
    mov  rcx, rdx
    mov  rdx, rsi
    mov  rsi, rdi
    mov  rdi, [fd]
    call asm64_pread_full
    test rax, rax
    js   .error
    cmp  rax, rbx
    jb   .short
    pop  rbx
    ret
.error:
    lea  rdi, [m_read]
    mov  esi, m_read_len
    mov  rdx, rax
    jmp  io_error
.short:
    lea  rdi, [f_changed]
    xor  edx, edx
    mov  ecx, ASM64_EXIT_IO
    jmp  fail

; in_file(offset, len) -> EAX = 1 if offset + len does not overflow and is
; at most the file size.
in_file:
    xor  eax, eax
    add  rdi, rsi
    jc   .no
    cmp  rdi, [fsize]
    ja   .no
    inc  eax
.no:
    ret

; table_in_file(offset, count, entsize) -> EAX = 1 if the whole table lies
; inside the file, with count * entsize and the sum checked for overflow.
table_in_file:
    mov  rax, rsi
    mul  rdx
    jc   .no
    mov  rsi, rax
    jmp  in_file
.no:
    xor  eax, eax
    ret

; decode(src, layout, count, dst): loads count little-endian fields
; described by (offset, width) pairs into zero-extended qwords.
decode:
    test edx, edx
    jz   .done
    movzx eax, byte [rsi]
    movzx r8d, byte [rsi + 1]
    cmp  r8d, 2
    jne  .not2
    movzx r9d, word [rdi + rax]
    jmp  .store
.not2:
    cmp  r8d, 4
    jne  .is8
    mov  r9d, [rdi + rax]
    jmp  .store
.is8:
    mov  r9, [rdi + rax]
.store:
    mov  [rcx], r9
    add  rcx, 8
    add  rsi, 2
    dec  edx
    jmp  decode
.done:
    ret

; read_program(i) / read_section(i): read and decode one table entry into
; ph or sh. Only called after the table was checked to lie in the file.
read_program:
    sub  rsp, 8
    mov  rax, rdi
    mul  qword [eh + 8*E_PHENTSIZE]
    mov  rdx, rax
    add  rdx, [eh + 8*E_PHOFF]
    lea  rdi, [rawbuf]
    mov  rsi, [eh + 8*E_PHENTSIZE]
    call read_at
    lea  rdi, [rawbuf]
    mov  rsi, [ph_layout]
    mov  edx, PH_FIELDS
    lea  rcx, [ph]
    call decode
    add  rsp, 8
    ret

read_section:
    sub  rsp, 8
    mov  rax, rdi
    mul  qword [eh + 8*E_SHENTSIZE]
    mov  rdx, rax
    add  rdx, [eh + 8*E_SHOFF]
    lea  rdi, [rawbuf]
    mov  rsi, [eh + 8*E_SHENTSIZE]
    call read_at
    lea  rdi, [rawbuf]
    mov  rsi, [sh_layout]
    mov  edx, SH_FIELDS
    lea  rcx, [sh]
    call decode
    add  rsp, 8
    ret

; ----------------------------------------------------------- validation

; load_header: reads up to 64 bytes and validates, in order: magic, size of
; e_ident, class, byte order, identification version, header size,
; machine, e_version and e_ehsize.
load_header:
    push rbx
    mov  rbx, [fsize]
    mov  rsi, rbx
    cmp  rsi, 64
    jbe  .read
    mov  esi, 64
.read:
    lea  rdi, [ehdr]
    xor  edx, edx
    call read_at
    cmp  rbx, 4
    jb   .not_elf
    cmp  dword [ehdr], 0x464c457f   ; 0x7f "ELF"
    jne  .not_elf
    cmp  rbx, EI_NIDENT
    jb   .truncated
    movzx eax, byte [ehdr + 4]      ; EI_CLASS
    cmp  eax, 1
    je   .class32
    cmp  eax, 2
    je   .class64
    BAD_NUM f_class, rax
.class32:
    mov  qword [is64], 0
    mov  qword [hexw], 8
    mov  qword [ehsize_req], 52
    mov  qword [phent_req], 32
    mov  qword [shent_req], 40
    mov  qword [machine_req], 3     ; EM_386
    lea  rax, [f_arch32]
    mov  [arch_msg], rax
    lea  rax, [eh32_layout]
    mov  [eh_layout], rax
    lea  rax, [ph32_layout]
    mov  [ph_layout], rax
    lea  rax, [sh32_layout]
    mov  [sh_layout], rax
    jmp  .data
.class64:
    mov  qword [is64], 1
    mov  qword [hexw], 16
    mov  qword [ehsize_req], 64
    mov  qword [phent_req], 56
    mov  qword [shent_req], 64
    mov  qword [machine_req], 62    ; EM_X86_64
    lea  rax, [f_arch64]
    mov  [arch_msg], rax
    lea  rax, [eh64_layout]
    mov  [eh_layout], rax
    lea  rax, [ph64_layout]
    mov  [ph_layout], rax
    lea  rax, [sh64_layout]
    mov  [sh_layout], rax
.data:
    movzx eax, byte [ehdr + 5]      ; EI_DATA
    cmp  eax, 1
    je   .ident_version
    cmp  eax, 2
    jne  .bad_data
    BAD  f_big_endian
.bad_data:
    BAD_NUM f_data, rax
.ident_version:
    movzx eax, byte [ehdr + 6]      ; EI_VERSION
    cmp  eax, 1
    je   .size
    BAD_NUM f_ident_version, rax
.size:
    cmp  rbx, [ehsize_req]
    jb   .truncated
    lea  rdi, [ehdr]
    mov  rsi, [eh_layout]
    mov  edx, EH_FIELDS
    lea  rcx, [eh]
    call decode
    mov  rax, [eh + 8*E_MACHINE]
    cmp  rax, [machine_req]
    je   .version
    mov  rsi, rax
    mov  rdi, [arch_msg]
    mov  edx, 1
    mov  ecx, EXIT_BAD
    jmp  fail
.version:
    mov  rax, [eh + 8*E_VERSION]
    cmp  rax, 1
    je   .ehsize
    BAD_NUM f_version, rax
.ehsize:
    mov  rax, [eh + 8*E_EHSIZE]
    cmp  rax, [ehsize_req]
    je   .done
    BAD_NUM f_ehsize, rax
.done:
    pop  rbx
    ret
.not_elf:
    BAD  f_not_elf
.truncated:
    BAD  f_trunc

; load_tables: resolves the counts, applying extended numbering from
; section 0 (e_shnum 0, e_shstrndx SHN_XINDEX, e_phnum PN_XNUM), and checks
; that both tables and the section name table lie inside the file.
load_tables:
    sub  rsp, 8
    mov  rax, [eh + 8*E_PHNUM]
    mov  [phnum], rax
    mov  rax, [eh + 8*E_SHNUM]
    mov  [shnum], rax
    mov  rax, [eh + 8*E_SHSTRNDX]
    mov  [shstrndx], rax
    cmp  qword [eh + 8*E_SHOFF], 0
    je   .no_sht
    mov  rax, [eh + 8*E_SHENTSIZE]
    cmp  rax, [shent_req]
    je   .s0
    BAD_NUM f_shentsize, rax
.s0:
    mov  rdi, [eh + 8*E_SHOFF]
    mov  rsi, [shent_req]
    call in_file
    test eax, eax
    jnz  .read_s0
    BAD  f_sht_bounds
.read_s0:
    lea  rdi, [rawbuf]
    mov  rsi, [shent_req]
    mov  rdx, [eh + 8*E_SHOFF]
    call read_at
    lea  rdi, [rawbuf]
    mov  rsi, [sh_layout]
    mov  edx, SH_FIELDS
    lea  rcx, [s0]
    call decode
    cmp  qword [shnum], 0
    jne  .x_shstrndx
    mov  rax, [s0 + 8*S_SIZE]
    mov  [shnum], rax
    mov  qword [x_shnum], 1
.x_shstrndx:
    cmp  qword [shstrndx], SHN_XINDEX
    jne  .x_phnum
    mov  rax, [s0 + 8*S_LINK]
    mov  [shstrndx], rax
    mov  qword [x_shstrndx], 1
.x_phnum:
    cmp  qword [phnum], PN_XNUM
    jne  .programs
    mov  rax, [s0 + 8*S_INFO]
    mov  [phnum], rax
    mov  qword [x_phnum], 1
    jmp  .programs
.no_sht:
    cmp  qword [shnum], 0
    je   .no_sht_phnum
    BAD  f_shnum_no_sht
.no_sht_phnum:
    cmp  qword [phnum], PN_XNUM
    jne  .programs
    BAD  f_xnum_no_sht

.programs:
    cmp  qword [phnum], 0
    je   .sections
    cmp  qword [eh + 8*E_PHOFF], 0
    jne  .phentsize
    BAD  f_phnum_no_pht
.phentsize:
    mov  rax, [eh + 8*E_PHENTSIZE]
    cmp  rax, [phent_req]
    je   .pht_bounds
    BAD_NUM f_phentsize, rax
.pht_bounds:
    mov  rdi, [eh + 8*E_PHOFF]
    mov  rsi, [phnum]
    mov  rdx, [phent_req]
    call table_in_file
    test eax, eax
    jnz  .sections
    BAD  f_pht_bounds

.sections:
    cmp  qword [shnum], 0
    je   .done
    mov  rdi, [eh + 8*E_SHOFF]
    mov  rsi, [shnum]
    mov  rdx, [shent_req]
    call table_in_file
    test eax, eax
    jnz  .names
    BAD  f_sht_bounds
.names:
    mov  rax, [shstrndx]
    test rax, rax
    jz   .done                  ; SHN_UNDEF: sections have no names
    cmp  rax, [shnum]
    jb   .read_names
    BAD_NUM f_shstrndx, rax
.read_names:
    mov  rdi, rax
    call read_section
    cmp  qword [sh + 8*S_TYPE], SHT_STRTAB
    je   .names_bounds
    BAD  f_shstr_type
.names_bounds:
    mov  rdi, [sh + 8*S_OFFSET]
    mov  rsi, [sh + 8*S_SIZE]
    call in_file
    test eax, eax
    jnz  .names_ok
    BAD  f_shstr_bounds
.names_ok:
    mov  rax, [sh + 8*S_OFFSET]
    mov  [str_off], rax
    mov  rax, [sh + 8*S_SIZE]
    mov  [str_size], rax
    mov  qword [has_names], 1
.done:
    add  rsp, 8
    ret

; ------------------------------------------------------------ line text
; Output is built one line at a time in `line` (at most LINE_CAP - 1 bytes;
; longer text is cut, which the column widths never need).

; lb_put(ptr, len)
lb_put:
    mov  rcx, rsi
    mov  rax, LINE_CAP - 1
    sub  rax, [line_len]
    cmp  rcx, rax
    jbe  .fits
    mov  rcx, rax
.fits:
    mov  rsi, rdi
    lea  rdi, [line]
    add  rdi, [line_len]
    add  [line_len], rcx
    rep  movsb
    ret

; lb_char(c)
lb_char:
    mov  rax, [line_len]
    cmp  rax, LINE_CAP - 1
    jae  .full
    lea  rcx, [line]
    mov  [rcx + rax], dil
    inc  qword [line_len]
.full:
    ret

; lb_spaces(n)
lb_spaces:
    test rdi, rdi
    jz   .done
    mov  rax, [line_len]
    cmp  rax, LINE_CAP - 1
    jae  .done
    lea  rcx, [line]
    mov  byte [rcx + rax], ' '
    inc  qword [line_len]
    dec  rdi
    jmp  lb_spaces
.done:
    ret

; lb_z(str): a NUL-terminated string
lb_z:
    push rbx
    mov  rbx, rdi
    call asm64_strlen
    mov  rdi, rbx
    mov  rsi, rax
    call lb_put
    pop  rbx
    ret

; lb_field(ptr, len, width): the text, padded with spaces to width, then
; one space (the column separator)
lb_field:
    push rbx
    mov  rbx, rdx
    sub  rbx, rsi
    call lb_put
    mov  rdi, rbx
    test rdi, rdi
    jns  .pad
    xor  edi, edi
.pad:
    inc  rdi
    call lb_spaces
    pop  rbx
    ret

; fmt_dec(v) / fmt_hex(v, digits) -> RAX = text in numbuf, RDX = length.
; fmt_hex adds a 0x prefix.
fmt_dec:
    sub  rsp, 8
    lea  rsi, [numbuf]
    call asm64_format_u64
    mov  rdx, rax
    lea  rax, [numbuf]
    add  rsp, 8
    ret

fmt_hex:
    sub  rsp, 8
    mov  word [numbuf], '0x'
    lea  rdx, [numbuf + 2]
    call asm64_format_hex
    lea  rdx, [rax + 2]
    lea  rax, [numbuf]
    add  rsp, 8
    ret

; lb_dec(v), lb_hex(v, digits)
lb_dec:
    sub  rsp, 8
    call fmt_dec
    add  rsp, 8
    mov  rdi, rax
    mov  rsi, rdx
    jmp  lb_put

lb_hex:
    sub  rsp, 8
    call fmt_hex
    add  rsp, 8
    mov  rdi, rax
    mov  rsi, rdx
    jmp  lb_put

; lb_dec_field(v, width), lb_hex_field(v, digits, width)
lb_dec_field:
    push rbx
    mov  rbx, rsi
    call fmt_dec
    mov  rdi, rax
    mov  rsi, rdx
    mov  rdx, rbx
    call lb_field
    pop  rbx
    ret

lb_hex_field:
    push rbx
    mov  rbx, rdx
    call fmt_hex
    mov  rdi, rax
    mov  rsi, rdx
    mov  rdx, rbx
    call lb_field
    pop  rbx
    ret

; lb_addr_field(v): an address-sized hex column
lb_addr_field:
    mov  rsi, [hexw]
    lea  rdx, [rsi + 2]
    jmp  lb_hex_field

; lb_take_line -> RSI = line, RDX = length with a newline appended; the
; builder is reset.
lb_take_line:
    mov  rdx, [line_len]
    lea  rsi, [line]
    mov  byte [rsi + rdx], 10
    inc  rdx
    mov  qword [line_len], 0
    ret

; lb_out: removes trailing spaces and writes the line to stdout.
lb_out:
    sub  rsp, 8
    mov  rax, [line_len]
    lea  rcx, [line]
.trim:
    test rax, rax
    jz   .write
    cmp  byte [rcx + rax - 1], ' '
    jne  .write
    dec  rax
    jmp  .trim
.write:
    mov  [line_len], rax
    call lb_take_line
    lea  rdi, [writer]
    call asm64_writer_write
    test rax, rax
    jnz  write_failed
    add  rsp, 8
    ret

; lb_line(str): writes a whole line
lb_line:
    sub  rsp, 8
    call lb_z
    add  rsp, 8
    jmp  lb_out

; lookup(value, table) -> RAX = name, or 0 if the value is not listed
lookup:
    mov  rax, [rsi + 8]
    test rax, rax
    jz   .done
    cmp  rdi, [rsi]
    je   .done
    add  rsi, 16
    jmp  lookup
.done:
    ret

; name_field(value, table): the name of value, or 0x%08x, in a column of 14
name_field:
    push rbx
    mov  rbx, rdi
    call lookup
    test rax, rax
    jz   .hex
    mov  rbx, rax
    mov  rdi, rax
    call asm64_strlen
    mov  rdi, rbx
    mov  rsi, rax
    mov  edx, 14
    call lb_field
    pop  rbx
    ret
.hex:
    mov  rdi, rbx
    mov  esi, 8
    mov  edx, 14
    call lb_hex_field
    pop  rbx
    ret

; columns(table): the title row of a table
columns:
    push rbx
    push r12
    push r13
    mov  rbx, rdi
    lea  rdi, [s_indent]
    call lb_z
.next:
    mov  r12, [rbx]
    test r12, r12
    jz   .done
    mov  r13, [rbx + 8]
    test r13, r13
    jns  .width
    mov  r13, [hexw]
    add  r13, 2
.width:
    mov  rdi, r12
    call asm64_strlen
    mov  rdi, r12
    mov  rsi, rax
    mov  rdx, r13
    call lb_field
    add  rbx, 16
    jmp  .next
.done:
    call lb_out
    pop  r13
    pop  r12
    pop  rbx
    ret

; label(str): "  " and the label in a column of 26
label:
    push rbx
    mov  rbx, rdi
    lea  rdi, [s_indent]
    call lb_z
    mov  rdi, rbx
    call asm64_strlen
    mov  rdi, rbx
    mov  rsi, rax
    mov  edx, 25
    call lb_field
    pop  rbx
    ret

%macro ROW_Z 2                  ; label, value string
    lea  rdi, [%1]
    call label
    lea  rdi, [%2]
    call lb_z
    call lb_out
%endmacro
%macro ROW_DEC 2                ; label, value
    lea  rdi, [%1]
    call label
    mov  rdi, %2
    call lb_dec
    call lb_out
%endmacro
%macro ROW_HEX 2                ; label, value
    lea  rdi, [%1]
    call label
    mov  rdi, %2
    mov  esi, 1
    call lb_hex
    call lb_out
%endmacro
%macro ROW_COUNT 3              ; label, value, "from section 0" flag
    lea  rdi, [%1]
    call label
    mov  rdi, [%2]
    call lb_dec
    cmp  qword [%3], 0
    je   %%plain
    lea  rdi, [s_from_s0]
    call lb_z
%%plain:
    call lb_out
%endmacro

; ----------------------------------------------------------- ELF header
print_header:
    push rbx
    lea  rdi, [h_elf]
    call lb_line
    lea  rdi, [l_class]
    call label
    lea  rdi, [v_elf32]
    cmp  qword [is64], 0
    je   .class
    lea  rdi, [v_elf64]
.class:
    call lb_z
    call lb_out
    ROW_Z l_data, v_little
    ROW_Z l_version, v_current

    lea  rdi, [l_osabi]
    call label
    movzx ebx, byte [ehdr + 7]      ; EI_OSABI
    lea  rdi, [v_sysv]
    test ebx, ebx
    jz   .osabi
    lea  rdi, [v_gnu]
    cmp  ebx, 3
    je   .osabi
    lea  rdi, [v_unknown]
.osabi:
    call lb_z
    lea  rdi, [s_lparen]
    call lb_z
    mov  rdi, rbx
    call lb_dec
    lea  rdi, [s_rparen]
    call lb_z
    call lb_out

    movzx ebx, byte [ehdr + 8]      ; EI_ABIVERSION
    ROW_DEC l_abiversion, rbx

    lea  rdi, [l_type]
    call label
    mov  rdi, [eh + 8*E_TYPE]
    lea  rsi, [et_names]
    call lookup
    test rax, rax
    jz   .type_unknown
    mov  rdi, rax
    call lb_z
    jmp  .type_done
.type_unknown:
    lea  rdi, [v_unknown]
    call lb_z
    lea  rdi, [s_lparen]
    call lb_z
    mov  rdi, [eh + 8*E_TYPE]
    mov  esi, 4
    call lb_hex
    lea  rdi, [s_rparen]
    call lb_z
.type_done:
    call lb_out

    lea  rdi, [l_machine]
    call label
    lea  rdi, [v_i386]
    cmp  qword [is64], 0
    je   .machine
    lea  rdi, [v_x86_64]
.machine:
    call lb_z
    call lb_out

    ROW_HEX l_entry, [eh + 8*E_ENTRY]
    ROW_DEC l_phoff, [eh + 8*E_PHOFF]
    ROW_DEC l_shoff, [eh + 8*E_SHOFF]
    ROW_HEX l_flags, [eh + 8*E_FLAGS]
    ROW_DEC l_ehsize, [eh + 8*E_EHSIZE]
    ROW_DEC l_phentsize, [eh + 8*E_PHENTSIZE]
    ROW_COUNT l_phnum, phnum, x_phnum
    ROW_DEC l_shentsize, [eh + 8*E_SHENTSIZE]
    ROW_COUNT l_shnum, shnum, x_shnum
    ROW_COUNT l_shstrndx, shstrndx, x_shstrndx
    pop  rbx
    ret

; ------------------------------------------------------ program headers
; RBX = index, R12 = stack state (0 no PT_GNU_STACK, 1 not executable,
; 2 executable; the last PT_GNU_STACK counts), R13 = W+X LOAD segments
print_programs:
    push rbx
    push r12
    push r13
    lea  rdi, [h_programs]
    call lb_z
    mov  rdi, [phnum]
    call lb_dec
    lea  rdi, [s_rparen]
    call lb_z
    call lb_out
    cmp  qword [phnum], 0
    jne  .table
    lea  rdi, [s_none]
    call lb_line
    jmp  .return
.table:
    lea  rdi, [ph_columns]
    call columns
    xor  ebx, ebx
    xor  r12d, r12d
    xor  r13d, r13d
.next:
    cmp  rbx, [phnum]
    jae  .summary
    mov  rdi, rbx
    call read_program
    lea  rdi, [s_indent]
    call lb_z
    mov  rdi, rbx
    mov  esi, 6
    call lb_dec_field
    mov  rdi, [ph + 8*P_TYPE]
    lea  rsi, [pt_names]
    call name_field
    mov  rdi, [ph + 8*P_OFFSET]
    call lb_addr_field
    mov  rdi, [ph + 8*P_VADDR]
    call lb_addr_field
    mov  rdi, [ph + 8*P_FILESZ]
    call lb_addr_field
    mov  rdi, [ph + 8*P_MEMSZ]
    call lb_addr_field
    mov  rdi, [ph + 8*P_ALIGN]
    mov  esi, 1
    mov  edx, 11
    call lb_hex_field
    call program_flags
    add  r13, rax
    call lb_out

    cmp  qword [ph + 8*P_TYPE], PT_GNU_STACK
    jne  .check_eof
    mov  r12d, 1
    test qword [ph + 8*P_FLAGS], PF_X
    jz   .check_eof
    mov  r12d, 2
.check_eof:
    mov  rsi, [ph + 8*P_FILESZ]
    test rsi, rsi
    jz   .check_sizes
    mov  rdi, [ph + 8*P_OFFSET]
    call in_file
    test eax, eax
    jnz  .check_sizes
    lea  rdi, [s_program]
    mov  rsi, rbx
    lea  rdx, [w_seg_eof]
    call warn
.check_sizes:
    cmp  qword [ph + 8*P_TYPE], PT_LOAD
    jne  .advance
    mov  rax, [ph + 8*P_FILESZ]
    cmp  rax, [ph + 8*P_MEMSZ]
    jbe  .advance
    lea  rdi, [s_program]
    mov  rsi, rbx
    lea  rdx, [w_filesz]
    call warn
.advance:
    inc  rbx
    jmp  .next

.summary:
    lea  rdi, [s_stack_none]
    test r12d, r12d
    jz   .stack
    lea  rdi, [s_stack_noexec]
    cmp  r12d, 1
    je   .stack
    lea  rdi, [s_stack_exec]
.stack:
    call lb_line
    lea  rdi, [s_wx_count]
    call lb_z
    mov  rdi, r13
    call lb_dec
    call lb_out
.return:
    pop  r13
    pop  r12
    pop  rbx
    ret

; program_flags: appends the R, W, E letters of ph's flags, any other bits
; as +0x..., and " W+X" for a writable and executable LOAD segment.
; Returns EAX = 1 for such a segment, else 0.
program_flags:
    push rbx
    mov  rbx, [ph + 8*P_FLAGS]
    mov  edi, '-'
    test ebx, PF_R
    jz   .r
    mov  edi, 'R'
.r: call lb_char
    mov  edi, '-'
    test ebx, PF_W
    jz   .w
    mov  edi, 'W'
.w: call lb_char
    mov  edi, '-'
    test ebx, PF_X
    jz   .x
    mov  edi, 'E'
.x: call lb_char
    test rbx, -8
    jz   .wx
    lea  rdi, [s_plus]
    call lb_z
    mov  rdi, rbx
    and  rdi, -8
    mov  esi, 1
    call lb_hex
.wx:
    xor  eax, eax
    cmp  qword [ph + 8*P_TYPE], PT_LOAD
    jne  .done
    and  ebx, PF_W | PF_X
    cmp  ebx, PF_W | PF_X
    jne  .done
    lea  rdi, [s_wx]
    call lb_z
    mov  eax, 1
.done:
    pop  rbx
    ret

; ------------------------------------------------------ section headers
print_sections:
    push rbx
    push r12
    push r13
    lea  rdi, [h_sections]
    call lb_z
    mov  rdi, [shnum]
    call lb_dec
    lea  rdi, [s_rparen]
    call lb_z
    call lb_out
    cmp  qword [shnum], 0
    jne  .table
    lea  rdi, [s_none]
    call lb_line
    jmp  .return
.table:
    lea  rdi, [sh_columns]
    call columns
    xor  ebx, ebx
.next:
    cmp  rbx, [shnum]
    jae  .return
    mov  rdi, rbx
    call read_section
    lea  rdi, [s_indent]
    call lb_z
    mov  rdi, rbx
    mov  esi, 6
    call lb_dec_field
    call section_name           ; RAX = text, RDX = length
    mov  rdi, rax
    mov  rsi, rdx
    mov  edx, 20
    call lb_field
    mov  rdi, [sh + 8*S_TYPE]
    lea  rsi, [sht_names]
    cmp  qword [is64], 0
    je   .type
    lea  rsi, [sht_names_x86_64]
.type:
    call name_field
    mov  rdi, [sh + 8*S_ADDR]
    call lb_addr_field
    mov  rdi, [sh + 8*S_OFFSET]
    call lb_addr_field
    mov  rdi, [sh + 8*S_SIZE]
    call lb_addr_field
    mov  rdi, [sh + 8*S_ALIGN]
    mov  esi, 1
    mov  edx, 11
    call lb_hex_field
    mov  rdi, [sh + 8*S_FLAGS]
    call section_flags
    call lb_out

    mov  rdx, [name_warn]
    test rdx, rdx
    jz   .check_eof
    lea  rdi, [s_section]
    mov  rsi, rbx
    call warn
.check_eof:                     ; SHT_NULL and SHT_NOBITS have no file data
    mov  rax, [sh + 8*S_TYPE]
    cmp  rax, SHT_NULL
    je   .advance
    cmp  rax, SHT_NOBITS
    je   .advance
    mov  rsi, [sh + 8*S_SIZE]
    test rsi, rsi
    jz   .advance
    mov  rdi, [sh + 8*S_OFFSET]
    call in_file
    test eax, eax
    jnz  .advance
    lea  rdi, [s_section]
    mov  rsi, rbx
    lea  rdx, [w_data_eof]
    call warn
.advance:
    inc  rbx
    jmp  .next
.return:
    pop  r13
    pop  r12
    pop  rbx
    ret

; section_name -> RAX = text, RDX = length of sh's name, read from the
; validated name table: at most NAME_MAX bytes, which must hold the NUL.
; Bytes outside 0x20-0x7e are shown as '?'. A bad reference gives
; "<invalid>" and sets name_warn.
section_name:
    push rbx
    push r12
    push r13
    mov  qword [name_warn], 0
    lea  rax, [name_buf]
    xor  edx, edx
    cmp  qword [has_names], 0
    je   .return
    mov  rbx, [sh + 8*S_NAME]
    mov  r12, [str_size]
    cmp  rbx, r12
    jae  .out_of_range
    sub  r12, rbx               ; bytes from the name to the table's end
    mov  r13, r12
    cmp  r13, NAME_MAX
    jbe  .read
    mov  r13d, NAME_MAX
.read:
    lea  rdi, [name_raw]
    mov  rsi, r13
    mov  rdx, [str_off]
    add  rdx, rbx
    call read_at
    lea  rdi, [name_raw]
    xor  esi, esi
    mov  rdx, r13
    call asm64_memchr
    test rax, rax
    jz   .unterminated
    lea  rsi, [name_raw]
    sub  rax, rsi
    mov  rdx, rax               ; length
    lea  rdi, [name_buf]
    xor  ecx, ecx
.copy:
    cmp  rcx, rdx
    jae  .copied
    movzx r8d, byte [rsi + rcx]
    cmp  r8d, 0x20
    jb   .replace
    cmp  r8d, 0x7e
    jbe  .store
.replace:
    mov  r8d, '?'
.store:
    mov  [rdi + rcx], r8b
    inc  rcx
    jmp  .copy
.copied:
    lea  rax, [name_buf]
    jmp  .return
.out_of_range:
    lea  rcx, [w_name_range]
    jmp  .invalid
.unterminated:
    lea  rcx, [w_name_unterm]
    cmp  r12, NAME_MAX
    jbe  .invalid
    lea  rcx, [w_name_long]
.invalid:
    mov  [name_warn], rcx
    lea  rax, [s_invalid]
    mov  edx, s_invalid_len
.return:
    pop  r13
    pop  r12
    pop  rbx
    ret

; section_flags(flags): the letters of the known flags, then any other
; bits as +0x...
section_flags:
    push rbx
    push r12
    push r13
    mov  rbx, rdi               ; bits not yet shown
    lea  r12, [shf_letters]
.next:
    mov  r13, [r12]
    test r13, r13
    jz   .rest
    test rbx, r13
    jz   .skip
    not  r13
    and  rbx, r13
    movzx edi, byte [r12 + 8]
    call lb_char
.skip:
    add  r12, 16
    jmp  .next
.rest:
    test rbx, rbx
    jz   .done
    lea  rdi, [s_plus]
    call lb_z
    mov  rdi, rbx
    mov  esi, 1
    call lb_hex
.done:
    pop  r13
    pop  r12
    pop  rbx
    ret

section .note.GNU-stack noalloc noexec nowrite progbits
