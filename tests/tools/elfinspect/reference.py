#!/usr/bin/env python3
"""Reference implementation of elfinspect's documented behaviour.

Written from docs/elfinspect.md, independently of the assembly source, and
used by the tests to compute expected stdout, stderr and exit status.

    reference.py [ARG]...          behave like the tool on the command line
    reference.py --expect FIXDIR EXPDIR NAME...
    import reference; reference.inspect(data, want)

inspect() works on the file's bytes. The command-line form reads the named
file itself and covers usage errors and "not a regular file"; open and read
errors are tested with literal expectations instead. --expect writes the
expected results for each fixture NAME in FIXDIR and each option set in
EXPECT_OPTIONS to EXPDIR/NAME.OPTION.{out,err,rc}.
"""

import os
import stat
import struct
import sys

HEADER, PROGRAMS, SECTIONS = 1, 2, 4
EXPECT_OPTIONS = [("-a", 7), ("-h", 1), ("-l", 2), ("-S", 4), ("-lS", 6)]

ET = {0: "NONE (no file type)", 1: "REL (relocatable file)",
      2: "EXEC (executable file)",
      3: "DYN (shared object or position-independent executable)",
      4: "CORE (core file)"}
PT = {0: "NULL", 1: "LOAD", 2: "DYNAMIC", 3: "INTERP", 4: "NOTE", 5: "SHLIB",
      6: "PHDR", 7: "TLS", 0x6474e550: "GNU_EH_FRAME",
      0x6474e551: "GNU_STACK", 0x6474e552: "GNU_RELRO",
      0x6474e553: "GNU_PROPERTY"}
SHT = {0: "NULL", 1: "PROGBITS", 2: "SYMTAB", 3: "STRTAB", 4: "RELA",
       5: "HASH", 6: "DYNAMIC", 7: "NOTE", 8: "NOBITS", 9: "REL",
       10: "SHLIB", 11: "DYNSYM", 14: "INIT_ARRAY", 15: "FINI_ARRAY",
       16: "PREINIT_ARRAY", 17: "GROUP", 18: "SYMTAB_SHNDX",
       0x6ffffff6: "GNU_HASH", 0x6ffffffd: "VERDEF", 0x6ffffffe: "VERNEED",
       0x6fffffff: "VERSYM"}
SHF = [(0x1, "W"), (0x2, "A"), (0x4, "X"), (0x10, "M"), (0x20, "S"),
       (0x40, "I"), (0x80, "L"), (0x100, "O"), (0x200, "G"), (0x400, "T"),
       (0x800, "C"), (0x200000, "R"), (0x80000000, "E")]

HELP = """\
Usage: elfinspect [-hlSa] [--] FILE
Display the headers of an ELF32 (i386) or ELF64 (x86-64) file.

  -h          the ELF header
  -l          the program headers, the stack and W+X segment summary
  -S          the section headers
  -a          all of the above (the default)
  --          end of options; the next argument is the file
  --help      display this help and exit

Options can be combined, as in -hl. The file is only read, never loaded
or executed. Exit status: 0 success, 1 invalid command line, 2 not a
supported or well-formed ELF file or warnings reported, 3 I/O error.
"""


class Fatal(Exception):
    pass


def col(text, width):
    return text.ljust(width) + " "


def hexw(value, digits):
    return "0x%0*x" % (digits, value)


class Elf:
    def __init__(self, data):
        self.data = data
        self.size = len(data)

    def in_file(self, off, length):
        return off + length < 2**64 and off + length <= self.size

    def u(self, off, width):
        fmt = {2: "<H", 4: "<I", 8: "<Q"}[width]
        return struct.unpack_from(fmt, self.data, off)[0]

    def fields(self, base, layout):
        return [self.u(base + o, w) for o, w in layout]


EH32 = [(16, 2), (18, 2), (20, 4), (24, 4), (28, 4), (32, 4), (36, 4),
        (40, 2), (42, 2), (44, 2), (46, 2), (48, 2), (50, 2)]
EH64 = [(16, 2), (18, 2), (20, 4), (24, 8), (32, 8), (40, 8), (48, 4),
        (52, 2), (54, 2), (56, 2), (58, 2), (60, 2), (62, 2)]
PH32 = [(0, 4), (24, 4), (4, 4), (8, 4), (16, 4), (20, 4), (28, 4)]
PH64 = [(0, 4), (4, 4), (8, 8), (16, 8), (32, 8), (40, 8), (48, 8)]
SH32 = [(0, 4), (4, 4), (8, 4), (12, 4), (16, 4), (20, 4), (24, 4), (28, 4),
        (32, 4)]
SH64 = [(0, 4), (4, 4), (8, 8), (16, 8), (24, 8), (32, 8), (40, 4), (44, 4),
        (48, 8)]


def validate(f):
    """Returns the parsed state or raises Fatal(message)."""
    d, size = f.data, f.size
    if size < 4 or d[:4] != b"\x7fELF":
        raise Fatal("not an ELF file")
    if size < 16:
        raise Fatal("truncated ELF header")
    cls = d[4]
    if cls not in (1, 2):
        raise Fatal("invalid ELF class: %d" % cls)
    is64 = cls == 2
    if d[5] == 2:
        raise Fatal("unsupported byte order: big-endian")
    if d[5] != 1:
        raise Fatal("invalid byte order: %d" % d[5])
    if d[6] != 1:
        raise Fatal("invalid ELF identification version: %d" % d[6])
    ehsize, phent, shent = (64, 56, 64) if is64 else (52, 32, 40)
    if size < ehsize:
        raise Fatal("truncated ELF header")
    (etype, machine, version, entry, phoff, shoff, flags, e_ehsize,
     e_phentsize, e_phnum, e_shentsize, e_shnum, e_shstrndx) = \
        f.fields(0, EH64 if is64 else EH32)
    if machine != (62 if is64 else 3):
        raise Fatal("unsupported architecture for ELF%d: machine %d"
                    % (64 if is64 else 32, machine))
    if version != 1:
        raise Fatal("invalid ELF version: %d" % version)
    if e_ehsize != ehsize:
        raise Fatal("invalid ELF header size: %d" % e_ehsize)
    shl = SH64 if is64 else SH32
    phnum, shnum, shstrndx = e_phnum, e_shnum, e_shstrndx
    x = {"phnum": False, "shnum": False, "shstrndx": False}
    if shoff != 0:
        if e_shentsize != shent:
            raise Fatal("invalid section header size: %d" % e_shentsize)
        if not f.in_file(shoff, shent):
            raise Fatal("section header table out of bounds")
        s0 = f.fields(shoff, shl)
        if shnum == 0:
            shnum, x["shnum"] = s0[5], True
        if shstrndx == 0xffff:
            shstrndx, x["shstrndx"] = s0[6], True
        if phnum == 0xffff:
            phnum, x["phnum"] = s0[7], True
    else:
        if shnum != 0:
            raise Fatal("section header count is not 0 but the table "
                        "offset is 0")
        if phnum == 0xffff:
            raise Fatal("extended program header count needs section "
                        "header 0")
    if phnum:
        if phoff == 0:
            raise Fatal("program header count is not 0 but the table "
                        "offset is 0")
        if e_phentsize != phent:
            raise Fatal("invalid program header size: %d" % e_phentsize)
        if not f.in_file(phoff, phnum * phent):
            raise Fatal("program header table out of bounds")
    names = None
    if shnum:
        if not f.in_file(shoff, shnum * shent):
            raise Fatal("section header table out of bounds")
        if shstrndx:
            if shstrndx >= shnum:
                raise Fatal("section name table index out of range: %d"
                            % shstrndx)
            s = f.fields(shoff + shstrndx * shent, shl)
            if s[1] != 3:
                raise Fatal("section name table is not a string table")
            if not f.in_file(s[4], s[5]):
                raise Fatal("section name table out of bounds")
            names = (s[4], s[5])
    return dict(is64=is64, etype=etype, entry=entry, phoff=phoff,
                shoff=shoff, flags=flags, ehsize=e_ehsize,
                phentsize=e_phentsize, shentsize=e_shentsize, phnum=phnum,
                shnum=shnum, shstrndx=shstrndx, x=x, names=names,
                osabi=d[7], abiversion=d[8])


def inspect(data, want=HEADER | PROGRAMS | SECTIONS):
    """Returns (stdout, stderr, status) for a file with these bytes."""
    f = Elf(data)
    try:
        e = validate(f)
    except Fatal as err:
        return "", "error: %s\n" % err, 2
    out, err = [], []
    is64 = e["is64"]
    w = 16 if is64 else 8

    def warn(text):
        err.append("warning: %s\n" % text)

    def line(text=""):
        out.append(text.rstrip(" ") + "\n")

    parts = []
    if want & HEADER:
        parts.append("h")
    if want & PROGRAMS:
        parts.append("l")
    if want & SECTIONS:
        parts.append("S")
    for n, part in enumerate(parts):
        if n:
            line()
        if part == "h":
            def row(label, value):
                line("  " + label.ljust(26) + value)

            def count(key):
                return str(e[key]) + (" (from section 0)"
                                      if e["x"][key] else "")
            osabi = {0: "System V", 3: "GNU/Linux"}.get(e["osabi"],
                                                         "unknown")
            line("ELF header")
            row("Class", "ELF64" if is64 else "ELF32")
            row("Byte order", "little-endian")
            row("ELF version", "1 (current)")
            row("OS/ABI", "%s (%d)" % (osabi, e["osabi"]))
            row("ABI version", str(e["abiversion"]))
            row("Type", ET.get(e["etype"], "unknown (0x%04x)" % e["etype"]))
            row("Machine", "x86-64 (62)" if is64 else "i386 (3)")
            row("Entry point", "0x%x" % e["entry"])
            row("Program header offset", str(e["phoff"]))
            row("Section header offset", str(e["shoff"]))
            row("Flags", "0x%x" % e["flags"])
            row("Header size", str(e["ehsize"]))
            row("Program header size", str(e["phentsize"]))
            row("Program header count", count("phnum"))
            row("Section header size", str(e["shentsize"]))
            row("Section header count", count("shnum"))
            row("Section name table index", count("shstrndx"))
        elif part == "l":
            programs(f, e, w, line, warn)
        else:
            sections(f, e, w, line, warn)
    return "".join(out), "".join(err), 2 if err else 0


def programs(f, e, w, line, warn):
    line("Program headers (%d)" % e["phnum"])
    if not e["phnum"]:
        line("  none")
        return
    line("  " + col("Index", 6) + col("Type", 14) + col("Offset", w + 2)
         + col("VirtAddr", w + 2) + col("FileSize", w + 2)
         + col("MemSize", w + 2) + col("Align", 11) + "Flags")
    ent = 56 if e["is64"] else 32
    stack, wx = None, 0
    for i in range(e["phnum"]):
        ptype, flags, off, vaddr, filesz, memsz, align = f.fields(
            e["phoff"] + i * ent, PH64 if e["is64"] else PH32)
        text = (("R" if flags & 4 else "-") + ("W" if flags & 2 else "-")
                + ("E" if flags & 1 else "-"))
        if flags & ~7:
            text += "+0x%x" % (flags & ~7)
        if ptype == 1 and flags & 3 == 3:
            text += " W+X"
            wx += 1
        line("  " + col(str(i), 6) + col(PT.get(ptype, "0x%08x" % ptype), 14)
             + col(hexw(off, w), w + 2) + col(hexw(vaddr, w), w + 2)
             + col(hexw(filesz, w), w + 2) + col(hexw(memsz, w), w + 2)
             + col("0x%x" % align, 11) + text)
        if ptype == 0x6474e551:
            stack = bool(flags & 1)
        if filesz and not f.in_file(off, filesz):
            warn("program header %d: segment extends past end of file" % i)
        if ptype == 1 and filesz > memsz:
            warn("program header %d: file size larger than memory size" % i)
    if stack is None:
        line("  Stack: not specified (no PT_GNU_STACK; the system default "
             "applies)")
    elif stack:
        line("  Stack: executable (PT_GNU_STACK has the E flag)")
    else:
        line("  Stack: not executable (PT_GNU_STACK without the E flag)")
    line("  Writable and executable LOAD segments: %d" % wx)


def section_name(f, e, nameoff):
    """Returns (text, warning or None)."""
    if e["names"] is None:
        return "", None
    off, size = e["names"]
    if nameoff >= size:
        return "<invalid>", "name offset out of range"
    avail = size - nameoff
    raw = f.data[off + nameoff:off + nameoff + min(avail, 256)]
    end = raw.find(b"\0")
    if end < 0:
        return "<invalid>", ("name longer than 255 bytes" if avail > 256
                             else "name not terminated")
    return "".join(chr(b) if 0x20 <= b <= 0x7e else "?"
                   for b in raw[:end]), None


def sections(f, e, w, line, warn):
    line("Section headers (%d)" % e["shnum"])
    if not e["shnum"]:
        line("  none")
        return
    line("  " + col("Index", 6) + col("Name", 20) + col("Type", 14)
         + col("Address", w + 2) + col("Offset", w + 2) + col("Size", w + 2)
         + col("Align", 11) + "Flags")
    ent = 64 if e["is64"] else 40
    for i in range(e["shnum"]):
        (name, stype, flags, addr, off, size, _link, _info,
         align) = f.fields(e["shoff"] + i * ent, SH64 if e["is64"] else SH32)
        text, problem = section_name(f, e, name)
        if e["is64"] and stype == 0x70000001:
            tname = "X86_64_UNWIND"
        else:
            tname = SHT.get(stype, "0x%08x" % stype)
        letters, rest = "", flags
        for mask, letter in SHF:
            if flags & mask:
                letters += letter
                rest &= ~mask
        if rest:
            letters += "+0x%x" % rest
        line("  " + col(str(i), 6) + col(text, 20) + col(tname, 14)
             + col(hexw(addr, w), w + 2) + col(hexw(off, w), w + 2)
             + col(hexw(size, w), w + 2) + col("0x%x" % align, 11)
             + letters)
        if problem:
            warn("section %d: %s" % (i, problem))
        if stype not in (0, 8) and size and not f.in_file(off, size):
            warn("section %d: data extends past end of file" % i)


def expect(fixdir, expdir, names):
    os.makedirs(expdir, exist_ok=True)
    for name in names:
        with open(os.path.join(fixdir, name), "rb") as fh:
            data = fh.read()
        for option, want in EXPECT_OPTIONS:
            out, err, status = inspect(data, want)
            base = os.path.join(expdir, name + "." + option)
            for suffix, text in (("out", out), ("err", err),
                                 ("rc", "%d\n" % status)):
                with open(base + "." + suffix, "w") as fh:
                    fh.write(text)
    return 0


def main(argv):
    if argv[:1] == ["--expect"]:
        return expect(argv[1], argv[2], argv[3:])
    want, path, dashdash = 0, None, False
    for arg in argv:
        if not dashdash and arg.startswith("-") and arg != "-":
            if arg == "--":
                dashdash = True
                continue
            if arg.startswith("--"):
                if arg == "--help":
                    sys.stdout.write(HELP)
                    return 0
                sys.stderr.write("error: unknown option: %s\n" % arg)
                return 1
            for letter in arg[1:]:
                bits = {"h": 1, "l": 2, "S": 4, "a": 7}.get(letter)
                if bits is None:
                    sys.stderr.write("error: unknown option: -%s\n" % letter)
                    return 1
                want |= bits
            continue
        if path is not None:
            sys.stderr.write("error: too many file operands: %s\n" % arg)
            return 1
        path = arg
    if path is None:
        sys.stderr.write("error: missing file operand\n")
        return 1
    if not stat.S_ISREG(os.stat(path).st_mode):
        sys.stderr.write("error: not a regular file\n")
        return 2
    with open(path, "rb") as fh:
        data = fh.read()
    out, err, status = inspect(data, want or 7)
    sys.stdout.write(out)
    sys.stderr.write(err)
    return status


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
