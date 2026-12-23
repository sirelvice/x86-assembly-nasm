# elfinspect

`tools/elfinspect` displays the ELF header, program headers and section
headers of a little-endian ELF32 (i386) or ELF64 (x86-64) file. It is a
static x86-64 program written in NASM on top of `libasm64`, with no C
library. It treats every input as untrusted and is designed to validate
each offset, size, count and index before using it, and the file is only read, never
mapped, loaded or executed.

It is a reading aid, not a security assessment. The stack and W+X lines
report what the program headers say; they do not account for the kernel's
defaults, personality flags, the dynamic linker or anything that happens at
run time.

## Usage

```
elfinspect [-hlSa] [--] FILE
elfinspect --help
```

| Option | Effect |
| --- | --- |
| `-h` | the ELF header |
| `-l` | the program headers, the stack summary and the count of W+X `LOAD` segments |
| `-S` | the section headers |
| `-a` | all three (the default when no part is chosen) |
| `--` | end of options; the next argument is the file |
| `--help` | display the help text and exit with status 0 |

Options can be bundled (`-hl`) or given separately, before or after the
file. The parts always appear in the order header, program headers, section
headers, separated by a blank line. Exactly one file is required; `-` is an
ordinary file name.

## Output

The example is the complete output for `tiny64`, a 464-byte executable that
the tests build byte by byte (`tests/tools/elfinspect/tiny64.expected`):

```
ELF header
  Class                     ELF64
  Byte order                little-endian
  ELF version               1 (current)
  OS/ABI                    System V (0)
  ABI version               0
  Type                      EXEC (executable file)
  Machine                   x86-64 (62)
  Entry point               0x4010b0
  Program header offset     64
  Section header offset     208
  Flags                     0x0
  Header size               64
  Program header size       56
  Program header count      2
  Section header size       64
  Section header count      4
  Section name table index  3

Program headers (2)
  Index  Type           Offset             VirtAddr           FileSize           MemSize            Align       Flags
  0      LOAD           0x0000000000000000 0x0000000000401000 0x00000000000000b9 0x00000000000000b9 0x1000      R-E
  1      GNU_STACK      0x0000000000000000 0x0000000000000000 0x0000000000000000 0x0000000000000000 0x10        RW-
  Stack: not executable (PT_GNU_STACK without the E flag)
  Writable and executable LOAD segments: 0

Section headers (4)
  Index  Name                 Type           Address            Offset             Size               Align       Flags
  0                           NULL           0x0000000000000000 0x0000000000000000 0x0000000000000000 0x0
  1      .text                PROGBITS       0x00000000004010b0 0x00000000000000b0 0x0000000000000009 0x1         AX
  2      .bss                 NOBITS         0x0000000000402000 0x00000000000000b9 0x0000000000000100 0x8         WA
  3      .shstrtab            STRTAB         0x0000000000000000 0x00000000000000b9 0x0000000000000016 0x1
```

Offsets, counts and sizes in the header are decimal; addresses and flags
are hexadecimal. Table columns are padded to fixed widths (wider for long
names); addresses, offsets and sizes use 16 hex digits for ELF64 and 8 for
ELF32. Trailing spaces are removed.

### ELF header

- **OS/ABI**: `System V`, `GNU/Linux` or `unknown`, followed by the number.
- **Type**: `NONE`, `REL`, `EXEC`, `DYN` or `CORE` with a short
  description; any other value is shown as `unknown (0x....)`.
- **Program header count**, **Section header count** and **Section name
  table index** show the values in use. When one comes from section 0
  (extended numbering, below), it is followed by `(from section 0)`.

### Program headers

- **Type**: `NULL`, `LOAD`, `DYNAMIC`, `INTERP`, `NOTE`, `SHLIB`, `PHDR`,
  `TLS`, `GNU_EH_FRAME`, `GNU_STACK`, `GNU_RELRO` or `GNU_PROPERTY`; other
  values as `0x` and 8 hex digits.
- **Flags**: `R`, `W` and `E`, or `-` for each one that is clear. Other bits
  follow as `+0x...`. A `LOAD` segment that is both writable and executable
  is marked ` W+X`.
- **Stack**: from the last `PT_GNU_STACK` header: `executable` (it has the
  E flag), `not executable`, or `not specified` when there is none (the
  system default then applies; it depends on the kernel, the architecture
  and the personality). Shown only when the file has program headers.
- **Writable and executable LOAD segments**: the number marked ` W+X`.
- A file without program headers, such as a relocatable object, shows
  `Program headers (0)` and `none`.

### Section headers

- **Name**: read from the section name table (`e_shstrndx`). The name must
  end with a NUL within the table and within 256 bytes. Bytes outside
  printable ASCII (0x20 to 0x7e) are shown as `?`. A bad reference is shown
  as `<invalid>` with a warning. When `e_shstrndx` is 0 (no name table),
  names are empty.
- **Type**: `NULL`, `PROGBITS`, `SYMTAB`, `STRTAB`, `RELA`, `HASH`,
  `DYNAMIC`, `NOTE`, `NOBITS`, `REL`, `SHLIB`, `DYNSYM`, `INIT_ARRAY`,
  `FINI_ARRAY`, `PREINIT_ARRAY`, `GROUP`, `SYMTAB_SHNDX`, `GNU_HASH`,
  `VERDEF`, `VERNEED`, `VERSYM` and, in ELF64 files, `X86_64_UNWIND`;
  other values as `0x` and 8 hex digits.
- **Flags**: `W` write, `A` alloc, `X` execute, `M` merge, `S` strings,
  `I` info link, `L` link order, `O` OS processing, `G` group, `T` TLS,
  `C` compressed, `R` retain, `E` exclude; other bits as `+0x...`.
- `NOBITS` sections (such as `.bss`) occupy no file bytes, so their offset
  and size are never checked against the file.
- A file without section headers shows `Section headers (0)` and `none`.

## Validation

The file is opened read-only with `O_NONBLOCK` and `O_NOCTTY`, so a FIFO or
device cannot block or become the controlling terminal, and `fstat` must
report a regular file. Its size comes from `fstat`.

Everything below is checked before anything is printed; the first failure
ends the run with one `error:` line and status 2. In order:

1. At least 4 bytes and the magic `0x7f "ELF"`, else `not an ELF file`.
2. At least 16 bytes (`e_ident`), else `truncated ELF header`.
3. `EI_CLASS` is 1 or 2 (`invalid ELF class: N`). `EI_DATA` is 1;
   big-endian files are rejected as `unsupported byte order: big-endian`,
   other values as `invalid byte order: N`. `EI_VERSION` is 1
   (`invalid ELF identification version: N`).
4. The whole header is present (52 or 64 bytes), else
   `truncated ELF header`.
5. `e_machine` is 3 in ELF32 or 62 in ELF64, else
   `unsupported architecture for ELF32: machine N` (or ELF64).
   `e_version` is 1 (`invalid ELF version: N`). `e_ehsize` is 52 or 64
   (`invalid ELF header size: N`).
6. If `e_shoff` is not 0: `e_shentsize` must be 40 or 64
   (`invalid section header size: N`) and section 0 must lie in the file
   (`section header table out of bounds`). Extended numbering is then
   applied: if `e_shnum` is 0 the section count is section 0's `sh_size`;
   if `e_shstrndx` is `SHN_XINDEX` (0xffff) the name table index is its
   `sh_link`; if `e_phnum` is `PN_XNUM` (0xffff) the program header count
   is its `sh_info`.
7. If `e_shoff` is 0: `e_shnum` must be 0
   (`section header count is not 0 but the table offset is 0`), and
   `e_phnum` must not be `PN_XNUM`
   (`extended program header count needs section header 0`).
8. With program headers: `e_phoff` is not 0
   (`program header count is not 0 but the table offset is 0`),
   `e_phentsize` is 32 or 56 (`invalid program header size: N`), and the
   table lies in the file (`program header table out of bounds`).
9. With sections: the table lies in the file
   (`section header table out of bounds`). If the name table index is not
   0, it is below the section count
   (`section name table index out of range: N`), that section is a
   `STRTAB` (`section name table is not a string table`), and its data
   lies in the file (`section name table out of bounds`).

Every range check computes `offset + count * size` with overflow detection
(a 64-bit multiply that sets the carry, then an add with carry), so wrapped
values are reported as out of bounds rather than accepted.

Problems in individual entries do not stop the output. They are reported
on stderr as `warning:` lines after the entry's row, and the exit status
becomes 2:

| Warning | Condition |
| --- | --- |
| `program header N: segment extends past end of file` | `p_filesz` > 0 and `p_offset + p_filesz` past the end or overflowing |
| `program header N: file size larger than memory size` | a `LOAD` segment with `p_filesz` > `p_memsz` |
| `section N: data extends past end of file` | not `NULL` or `NOBITS`, `sh_size` > 0, and the data past the end or overflowing |
| `section N: name offset out of range` | `sh_name` at or past the end of the name table |
| `section N: name not terminated` | no NUL before the end of the name table |
| `section N: name longer than 255 bytes` | no NUL in the 256 bytes read |

### How the file is read

- Every read is a `pread` (`asm64_pread_full`) of a range already checked
  against the size from `fstat`: the header (at most 64 bytes), one table
  entry at a time (at most 64 bytes) and one name at a time (at most 256
  bytes). All buffers are fixed in `.bss`; nothing is allocated from the
  file's metadata, so memory use does not depend on the input.
- A read that returns fewer bytes than its checked range means the file
  shrank after `fstat`; the run stops with `file changed while reading`
  and status 3. Because nothing is mapped, a concurrent truncation cannot
  raise `SIGBUS`.
- The descriptor is closed on every path that exits after opening it.

## Exit status and errors

| Status | Meaning |
| --- | --- |
| 0 | success, no warnings |
| 1 | invalid command line: `unknown option: X`, `missing file operand`, `too many file operands: X` |
| 2 | not a regular file, not a supported or well-formed ELF file, or warnings were reported |
| 3 | I/O error: `cannot open file`, `cannot get file status`, `read failed`, `file changed while reading`, `write failed`, `close failed` |

I/O errors end with the reason, as in
`error: cannot open file: no such file or directory`. On a fatal error the
output not yet written is discarded; output is buffered in 64 KiB blocks
and flushed before each warning.

Status 3 covers failures that a system call reports. Signals keep their
default actions, so writing to a pipe whose reader has exited, as in
`elfinspect -a big.elf | head -1`, raises SIGPIPE and ends the process
without a message; shells report status 141 (128 + 13). If the process that
starts `elfinspect` ignores SIGPIPE, the write fails with EPIPE instead and
the tool reports `error: write failed: broken pipe` with status 3.

## Testing

`make tooltest` runs `tests/tools/elfinspect.sh` (234 cases), with
expectations from three independent sources:

- **Golden files** for two executables built byte by byte (`tiny32` and
  `tiny64`) and for the help text.
- **A reference implementation**, `tests/tools/elfinspect/reference.py`,
  written in Python from this document. `make_fixtures.py` writes 144
  fixtures from this repository's programs, objects and two shared objects
  linked during the test: valid and stripped files, files without program
  or section headers, executable and missing stacks, W+X segments, unknown
  enum values, extended numbering, bad names, `NOBITS` far beyond the end,
  every fatal check above, overflowing offsets and counts, and truncations
  at each structure. Each fixture is compared on stdout, stderr and exit
  status, and the valid ones with each option set.
- **GNU readelf**: `readelf_check.py` compares 18 well-formed files with
  `readelf -W` on these fields only:
  - header: class, type keyword, entry point, program and section header
    offsets, flags, header size, program and section header entry sizes
    and counts, and the section name table index (extended values are
    compared as numbers);
  - each program header: type, offset, virtual address, file size, memory
    size, the set of R, W and E flags, and alignment;
  - each section header: index, name, type, address, offset, size, the set
    of known flag letters, and alignment.

  It does not compare OS/ABI, ABI version, the machine text, the version
  line, physical addresses, `+0x` suffixes for unknown flags, W+X markers
  and their count, the stack summary, warnings, errors, the
  `(from section 0)` notes, or malformed files; those rest on the golden
  files and the reference implementation.

The mutation suite, `mutate.py`, derives 200 mutants from each of 8 base
files with a fixed seed (random bytes, boundary values in header and table
fields, truncations, identification bytes) and compares each with the
reference. A crash, any signal, a timeout or any difference fails the test;
each failing mutant is copied to
`build/test-artifacts/elfinspect-mutation/` (or `$TEST_ARTIFACTS`) as
`seed<S>-<base>-<n>.elf`, with a `.txt` file giving the seed, mutant
number, option, expected and actual results and the commands that
reproduce it. A passing run leaves nothing there, and CI uploads the
directory when a job fails. A further case runs the suite against a
deliberately wrong binary and checks that a mutant is retained after the
inner runner exits, with an absolute and with a relative `TEST_ARTIFACTS`.
Earlier evidence is removed only when the mutation case itself runs; a
further case checks that a filtered run that skips it keeps the evidence.

Other cases cover usage errors, missing and unreadable files, directories,
FIFOs and devices, empty and non-ELF files, writing to `/dev/full`, and two
builds linked with `ld --wrap` test doubles for `asm64_pread_full`
(`tests/tools/elfinspect/pread_fault.asm`): one returns a short read, as for
a file truncated while it is read, and one fails with EIO. Three more cases
write to a working pipe, a closed pipe and a closed pipe with SIGPIPE
ignored.

`make elfcheck` verifies the tool itself: static ELF64, no interpreter,
non-executable stack and no W+X segment.

## Limitations

- Only little-endian ELF32 for i386 and ELF64 for x86-64. Big-endian files,
  other machines and other classes are rejected, not displayed.
- Only the three header tables are decoded. Symbols, relocations, dynamic
  entries, notes, version information and segment-to-section mapping are
  not shown, and section contents are not examined.
- Checks cover what is needed to read the tables safely and a few obvious
  inconsistencies. Overlapping segments or sections, alignment rules,
  address ranges and `sh_link`/`sh_info` references other than the name
  table are not checked.
- The file is read with several `pread` calls, not as one snapshot. A
  concurrent change that keeps the file at least as large as the ranges
  read (for example, rewriting bytes in place) is not detected, and the
  output may then mix old and new contents. Only a file that shrinks
  below a range being read is reported.
- Names longer than 255 bytes are shown as `<invalid>`.
- OS/ABI names are given only for System V and GNU/Linux; OS- and
  processor-specific types and flags have no names.
- Only Linux on x86-64.
