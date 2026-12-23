# Getting started

This guide walks you through the repository from a fresh clone to running
the tools, the example programs, your own small assembly program and the
test suites. It assumes you can use a Linux terminal; it does not assume
you know assembly language.

The outputs shown below were produced by the commands as written. Output
that depends on your system, such as the bytes of `/bin/ls`, will differ
on your machine.

## 1. Install the prerequisites

You need Linux on an x86-64 machine (WSL2 on Windows works), with support
for running 32-bit (i386) programs, which most desktop distributions and
WSL2 have. You also need:

- **NASM**, the assembler;
- **GNU binutils** (`ld`, `ar`, `readelf`, `strip`) and **GNU Make**;
- **bash**, **coreutils** and **Python 3**, only for running the tests.

On Ubuntu or Debian:

```bash
sudo apt-get update
sudo apt-get install nasm binutils make python3 git
```

On other distributions, install the packages with the same names using your
package manager (for example `dnf` or `pacman`). Check the installation:

```bash
nasm -v
ld --version | head -1
```

## 2. Clone and build

```bash
git clone https://github.com/sirelvice/x86-assembly-nasm.git
cd x86-assembly-nasm
make -j"$(nproc)"
```

`make` assembles every source file, builds the two libraries and links
every program. All output goes into `build/`; the source tree is never
modified. Run every command in this guide from the repository's root
directory.

## 3. Find the executables

The build produces 20 executables: 18 example programs and 2 tools.

| Location | What it contains |
| --- | --- |
| `build/programs/`, `build/workbench/` | 13 i386 (32-bit) example programs |
| `build/programs64/` | 5 x86-64 (64-bit) example programs |
| `build/tools/hexdump`, `build/tools/elfinspect` | the two tools |
| `build/lib/libasm32.a`, `build/lib/libasm64.a` | the two libraries |

Each program is at the same path as its source, without `.asm`; for
example, `programs/calculator/main.asm` becomes `build/programs/calculator/main`.
Each is a static executable that needs no C library:

```console
$ file build/programs/calculator/main
build/programs/calculator/main: ELF 32-bit LSB executable, Intel 80386, version 1 (SYSV), statically linked, with debug_info, not stripped
```

Many systems already have a `hexdump` command, so always run this
repository's tool by its path, `build/tools/hexdump`.

## 4. Make some files to look at

Create a temporary directory with a text file, a small PDF and a one-pixel
PNG image. Nothing outside this directory is changed.

```bash
DEMO=$(mktemp -d)
printf 'Hello, assembly!\nLine 2\n' > "$DEMO/hello.txt"
printf '%%PDF-1.4\n%%\342\343\317\323\n1 0 obj\n<< /Type /Catalog >>\nendobj\n' > "$DEMO/tiny.pdf"
python3 - "$DEMO/pixel.png" <<'EOF'
import struct, sys, zlib
def chunk(kind, data):
    return (struct.pack(">I", len(data)) + kind + data
            + struct.pack(">I", zlib.crc32(kind + data)))
png = (b"\x89PNG\r\n\x1a\n"
       + chunk(b"IHDR", struct.pack(">IIBBBBB", 1, 1, 8, 2, 0, 0, 0))
       + chunk(b"IDAT", zlib.compress(b"\x00\xff\x00\x00"))
       + chunk(b"IEND", b""))
open(sys.argv[1], "wb").write(png)
EOF
```

When you are done with the guide, remove it with `rm -r "$DEMO"`.

## 5. Look inside files with hexdump

Every file is a sequence of bytes, and each byte is a number from 0 to 255.
`hexdump` shows those numbers.

```console
$ build/tools/hexdump "$DEMO/hello.txt"
00000000  48 65 6c 6c 6f 2c 20 61 73 73 65 6d 62 6c 79 21  |Hello, assembly!|
00000010  0a 4c 69 6e 65 20 32 0a                          |.Line 2.|
00000018
```

How to read a row:

- **Offset** (`00000000`, `00000010`): the position of the row's first byte
  in the file, counted from 0, in hexadecimal. Hexadecimal (base 16) uses
  the digits `0` to `9` and `a` to `f`, so `10` means 16 and `18` means 24.
  The last line is the total: this file is 0x18 = 24 bytes long.
- **Bytes** (`48 65 6c ...`): each byte as two hexadecimal digits, from
  `00` (0) to `ff` (255). `48` is 72, the code for the letter `H`.
- **ASCII column** (`|Hello, assembly!|`): the same bytes as text. Bytes
  that are not printable characters appear as `.`; here `0a` is the
  newline at the end of each line.

Binary formats are recognisable by their first bytes, their "magic
number":

```console
$ build/tools/hexdump -n 32 "$DEMO/pixel.png"
00000000  89 50 4e 47 0d 0a 1a 0a 00 00 00 0d 49 48 44 52  |.PNG........IHDR|
00000010  00 00 00 01 00 00 00 01 08 02 00 00 00 90 77 53  |..............wS|
00000020
$ build/tools/hexdump "$DEMO/tiny.pdf"
00000000  25 50 44 46 2d 31 2e 34 0a 25 e2 e3 cf d3 0a 31  |%PDF-1.4.%.....1|
00000010  20 30 20 6f 62 6a 0a 3c 3c 20 2f 54 79 70 65 20  | 0 obj.<< /Type |
00000020  2f 43 61 74 61 6c 6f 67 20 3e 3e 0a 65 6e 64 6f  |/Catalog >>.endo|
00000030  62 6a 0a                                         |bj.|
00000033
$ build/tools/hexdump -n 32 /bin/ls
00000000  7f 45 4c 46 02 01 01 00 00 00 00 00 00 00 00 00  |.ELF............|
00000010  03 00 3e 00 01 00 00 00 30 6d 00 00 00 00 00 00  |..>.....0m......|
00000020
```

A PNG starts with `89 50 4e 47` (`.PNG`), a PDF with `%PDF`, and a Linux
program with `7f 45 4c 46` (`.ELF`). The next section looks at that ELF
structure in detail.

### Options

| Command | What it does |
| --- | --- |
| `build/tools/hexdump -w 8 FILE` | 8 bytes per row instead of 16 (1 to 64) |
| `build/tools/hexdump -s 7 FILE` | start at byte 7 |
| `build/tools/hexdump -n 8 FILE` | show at most 8 bytes |
| `COMMAND \| build/tools/hexdump -` | read standard input instead of a file |

```console
$ build/tools/hexdump -w 8 "$DEMO/hello.txt"
00000000  48 65 6c 6c 6f 2c 20 61  |Hello, a|
00000008  73 73 65 6d 62 6c 79 21  |ssembly!|
00000010  0a 4c 69 6e 65 20 32 0a  |.Line 2.|
00000018
$ build/tools/hexdump -s 7 -n 8 "$DEMO/hello.txt"
00000007  61 73 73 65 6d 62 6c 79                          |assembly|
0000000f
$ printf 'ABC' | build/tools/hexdump -
00000000  41 42 43                                         |ABC|
00000003
```

Offsets stay positions in the input, so with `-s 7` the first row is
labelled `00000007`. Without `-s`, input redirected from a file whose
position was already moved is read from that position, and offsets count
from there; `-s 0` always starts at the beginning of a file. The full
reference is in [hexdump.md](hexdump.md).

## 6. Inspect programs with elfinspect

Linux programs are stored in the ELF format. An ELF file has three parts
that `elfinspect` shows:

- **ELF header** (`-h`): what kind of file it is (32- or 64-bit,
  executable or shared object, which processor) and where the other two
  tables are.
- **Program headers** (`-l`): how the kernel loads the program into memory.
  Each `LOAD` segment is a range of the file mapped into memory with
  permissions: `R` read, `W` write, `E` execute. A segment that is both
  writable and executable (W+X) is a common hardening concern, as is an
  executable stack; `elfinspect` reports both.
- **Section headers** (`-S`): how the linker organized the file: `.text`
  is code, `.rodata` constant data, `.data` variables, and `.bss`
  zero-filled variables that take no space in the file (type `NOBITS`).

Without options, all three are shown. A system program:

```console
$ build/tools/elfinspect -h /bin/ls
ELF header
  Class                     ELF64
  Byte order                little-endian
  ELF version               1 (current)
  OS/ABI                    System V (0)
  ABI version               0
  Type                      DYN (shared object or position-independent executable)
  Machine                   x86-64 (62)
  Entry point               0x6d30
  Program header offset     64
  Section header offset     140328
  Flags                     0x0
  Header size               64
  Program header size       56
  Program header count      13
  Section header size       64
  Section header count      31
  Section name table index  30
```

One of this repository's programs:

```console
$ build/tools/elfinspect -l build/programs64/args/main
Program headers (5)
  Index  Type           Offset             VirtAddr           FileSize           MemSize            Align       Flags
  0      LOAD           0x0000000000000000 0x0000000000400000 0x0000000000000158 0x0000000000000158 0x1000      R--
  1      LOAD           0x0000000000001000 0x0000000000401000 0x0000000000000775 0x0000000000000775 0x1000      R-E
  2      LOAD           0x0000000000002000 0x0000000000402000 0x0000000000000418 0x0000000000000418 0x1000      R--
  3      LOAD           0x0000000000000418 0x0000000000403418 0x0000000000000000 0x0000000000001038 0x1000      RW-
  4      GNU_STACK      0x0000000000000000 0x0000000000000000 0x0000000000000000 0x0000000000000000 0x10        RW-
  Stack: not executable (PT_GNU_STACK without the E flag)
  Writable and executable LOAD segments: 0
```

Code (`R-E`) and data (`RW-`) are in separate segments and the stack is
not executable. Segment 3 has a file size of 0 but a memory size of 0x1038:
that is the `.bss` area, which the kernel fills with zeros. An i386
program shows 8-digit addresses:

```console
$ build/tools/elfinspect -S build/programs/calculator/main | head -6
Section headers (11)
  Index  Name                 Type           Address    Offset     Size       Align       Flags
  0                           NULL           0x00000000 0x00000000 0x00000000 0x0
  1      .text                PROGBITS       0x08049000 0x00001000 0x00000536 0x10        AX
  2      .rodata              PROGBITS       0x0804a000 0x00002000 0x00000129 0x4         A
  3      .bss                 NOBITS         0x0804b12c 0x0000212c 0x00001050 0x4         WA
```

Section flags: `A` occupies memory at run time, `X` executable, `W`
writable. The full reference, including what is validated and what is not,
is in [elfinspect.md](elfinspect.md).

## 7. Run the example programs

The i386 programs are 32-bit; the x86-64 programs are 64-bit. Each prints
errors as one `error: ...` line and reports a meaningful exit status (shown
here with `echo $?`): 0 success, 1 invalid input, 2 arithmetic error,
3 I/O error.

```console
$ build/programs/control-flow/loop-1-10/main | head -3
1
2
3
$ printf '7\n-10\n*\n' | build/programs/calculator/main
Enter first number: Enter second number: Enter operator (+ - * /): Result = -70
$ build/programs64/args/main hello 'two words'
argc = 3
argv[1] = hello
argv[2] = two words
$ printf '10\n-3\n5\n' | build/programs64/input/sum/main
count = 3
sum = 12
$ build/programs64/files/mmap-count/main "$DEMO/hello.txt"
bytes = 24
lines = 2
```

Every program and what it teaches is listed in [programs.md](programs.md).

## 8. Test by hand: valid, invalid and boundary inputs

Try inputs at and just past the limits. The largest signed 32-bit integer
is 2147483647, and 20! is the largest factorial that fits in 64 bits:

```console
$ echo 2147483647 | build/programs/input/parse-int/main
Enter a number: Parsed = 2147483647
$ echo 2147483648 | build/programs/input/parse-int/main; echo "exit $?"
Enter a number: error: number out of range
exit 1
$ echo 12x | build/programs/input/parse-int/main; echo "exit $?"
Enter a number: error: invalid number
exit 1
$ printf '7\n0\n/\n' | build/programs/calculator/main; echo "exit $?"
Enter first number: Enter second number: Enter operator (+ - * /): error: division by zero
exit 2
$ build/programs64/functions/factorial/main 20
20! = 2432902008176640000
$ build/programs64/functions/factorial/main 21; echo "exit $?"
error: arithmetic overflow
exit 2
```

The tools reject bad arguments and unusable files the same way:

```console
$ build/tools/hexdump -w 0 "$DEMO/hello.txt"; echo "exit $?"
error: width out of range (1 to 64): 0
exit 1
$ build/tools/hexdump -s 1000 "$DEMO/hello.txt"
000003e8
$ build/tools/hexdump "$DEMO/missing.bin"; echo "exit $?"
error: cannot open file: no such file or directory
exit 3
$ build/tools/elfinspect "$DEMO/hello.txt"; echo "exit $?"
error: not an ELF file
exit 2
$ cp build/programs64/args/main "$DEMO/broken" && truncate -s 100 "$DEMO/broken"
$ build/tools/elfinspect "$DEMO/broken"; echo "exit $?"
error: section header table out of bounds
exit 2
```

Starting past the end of a file is not an error for `hexdump`: it shows
nothing and prints the start offset (0x3e8 = 1000). The truncated copy has
lost the section header table that its ELF header points to, and
`elfinspect` refuses to read past the end of the file.

## 9. Compare with standard Linux utilities

The output formats are close to familiar tools, which makes them easy to
check:

```console
$ od -A x -t x1z -v "$DEMO/hello.txt"
000000 48 65 6c 6c 6f 2c 20 61 73 73 65 6d 62 6c 79 21  >Hello, assembly!<
000010 0a 4c 69 6e 65 20 32 0a                          >.Line 2.<
000018
$ readelf -lW build/programs64/args/main | grep -E 'LOAD|GNU_STACK'
  LOAD           0x000000 0x0000000000400000 0x0000000000400000 0x000158 0x000158 R   0x1000
  LOAD           0x001000 0x0000000000401000 0x0000000000401000 0x000775 0x000775 R E 0x1000
  LOAD           0x002000 0x0000000000402000 0x0000000000402000 0x000418 0x000418 R   0x1000
  LOAD           0x000418 0x0000000000403418 0x0000000000403418 0x000000 0x001038 RW  0x1000
  GNU_STACK      0x000000 0x0000000000000000 0x0000000000000000 0x000000 0x000000 RW  0x10
```

`od` shows the same bytes as `hexdump`. If your system has the util-linux
`hexdump`, `hexdump -C` gives nearly the same layout, with an extra space
after the eighth byte. `readelf` shows the same offsets, sizes and
permissions as `elfinspect -l`, with fewer leading zeros. The automated
tests compare `elfinspect` with `readelf` in the same way.

## 10. Write a program that uses the library

Save this as `$DEMO/square.asm`. It multiplies 12345 by itself with the
library's overflow-checked multiplication, converts the result to text and
writes it to standard output, using only library routines:

```nasm
; square.asm - prints the square of 12345 using libasm64
default rel
%include "asm64.inc"

section .bss
    buf resb ASM64_INT64_TEXT_MAX + 1

section .text
global _start
_start:
    mov  rdi, 12345
    mov  rsi, rdi
    lea  rdx, [buf]
    call asm64_mul_i64          ; RAX = status, result stored at [buf]
    mov  rdi, rax
    call asm64_check_arith_or_die
    mov  rdi, [buf]             ; the product
    lea  rsi, [buf]
    call asm64_format_i64       ; RAX = number of characters
    lea  rcx, [buf]
    mov  byte [rcx + rax], 10   ; add a newline
    lea  rdx, [rax + 1]
    lea  rsi, [buf]
    mov  edi, 1                 ; stdout
    call asm64_write_all
    xor  edi, edi
    call asm64_exit

section .note.GNU-stack noalloc noexec nowrite progbits
```

Assemble it with the include directory, link it with the library, and run
it:

```console
$ nasm -f elf64 -I include/ -o "$DEMO/square.o" "$DEMO/square.asm"
$ ld -m elf_x86_64 -o "$DEMO/square" "$DEMO/square.o" build/lib/libasm64.a
$ "$DEMO/square"
152399025
```

Arguments go in `RDI`, `RSI` and `RDX`, and results come back in `RAX`,
following the AMD64 System V calling convention. The last line gives the
file a non-executable stack. Every routine, its arguments and its error
values are described in [library64.md](library64.md) (and the 32-bit
library in [library.md](library.md)).

## 11. Run the automated tests

```bash
make test          # every test suite for both architectures
make elfcheck      # ELF properties of every built program
make tooltest      # only the hexdump and elfinspect tests
```

Each suite ends with a summary such as `324 passed, 0 failed` or
`all 6 library test programs passed`, and `make` stops with an error if
anything fails. Failing cases show the expected and actual output. What
each suite checks is explained in [testing.md](testing.md).

## 12. Troubleshooting

| Problem | Cause and fix |
| --- | --- |
| `nasm: command not found` (or `ld`, `make`) | Install the prerequisites from step 1. |
| `make: *** No targets specified and no makefile found` | Run `make` from the repository's root directory. |
| `cannot execute binary file: Exec format error` for an i386 program | The kernel cannot run 32-bit programs. Use a kernel with IA-32 emulation (the default on most distributions and on WSL2). The x86-64 programs and tools still work. |
| `hexdump` shows a different format or options | That is the system's `hexdump`. Run `build/tools/hexdump`. |
| `No such file or directory` for `build/...` | Build first with `make`, and run commands from the repository root. |
| `unable to open include file 'asm64.inc'` | Pass the include directory: `nasm -I include/ ...`. |
| Exit status 141 after `build/tools/hexdump FILE \| head` | Normal. `head` exited, and the next write raised SIGPIPE, which ends the tool (128 + 13). The output `head` printed is complete. |
| `undefined reference to 'asm64_...'` from `ld` | Add `build/lib/libasm64.a` (or `libasm32.a`) after your object file. |
| `python3: command not found` during `make test` | Install Python 3; the tool tests use it. |

For more on the build itself, see [build-and-test.md](build-and-test.md).
