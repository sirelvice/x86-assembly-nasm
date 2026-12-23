#!/usr/bin/env python3
"""Writes the elfinspect test fixtures.

    make_fixtures.py OUTDIR EXEC32 EXEC64 OBJ32 OBJ64 SO32 SO64

Each fixture is a copy of one of the given files with specific fields
patched, or a file built here byte by byte (tiny32, tiny64), so the set is
deterministic for a given toolchain. Prints one fixture name per line.
"""

import os
import struct
import sys

# (offset, width) of ELF header fields, by class
EH = {
    32: dict(type=(16, 2), machine=(18, 2), version=(20, 4), entry=(24, 4),
             phoff=(28, 4), shoff=(32, 4), flags=(36, 4), ehsize=(40, 2),
             phentsize=(42, 2), phnum=(44, 2), shentsize=(46, 2),
             shnum=(48, 2), shstrndx=(50, 2)),
    64: dict(type=(16, 2), machine=(18, 2), version=(20, 4), entry=(24, 8),
             phoff=(32, 8), shoff=(40, 8), flags=(48, 4), ehsize=(52, 2),
             phentsize=(54, 2), phnum=(56, 2), shentsize=(58, 2),
             shnum=(60, 2), shstrndx=(62, 2)),
}
PH = {
    32: dict(type=(0, 4), offset=(4, 4), vaddr=(8, 4), paddr=(12, 4),
             filesz=(16, 4), memsz=(20, 4), flags=(24, 4), align=(28, 4)),
    64: dict(type=(0, 4), flags=(4, 4), offset=(8, 8), vaddr=(16, 8),
             paddr=(24, 8), filesz=(32, 8), memsz=(40, 8), align=(48, 8)),
}
SH = {
    32: dict(name=(0, 4), type=(4, 4), flags=(8, 4), addr=(12, 4),
             offset=(16, 4), size=(20, 4), link=(24, 4), info=(28, 4),
             addralign=(32, 4), entsize=(36, 4)),
    64: dict(name=(0, 4), type=(4, 4), flags=(8, 8), addr=(16, 8),
             offset=(24, 8), size=(32, 8), link=(40, 4), info=(44, 4),
             addralign=(48, 8), entsize=(56, 8)),
}
FMT = {1: "<B", 2: "<H", 4: "<I", 8: "<Q"}
PT_LOAD, PT_GNU_STACK = 1, 0x6474e551


class Image:
    def __init__(self, data):
        self.d = bytearray(data)
        self.bits = 64 if self.d[4] == 2 else 32

    def get(self, off, width):
        return struct.unpack_from(FMT[width], self.d, off)[0]

    def put(self, off, width, value):
        struct.pack_into(FMT[width], self.d, off, value & ((1 << 8 * width) - 1))

    def eh(self, name, value=None):
        off, w = EH[self.bits][name]
        if value is None:
            return self.get(off, w)
        self.put(off, w, value)
        return self

    def _entry(self, table, base, ent, i, name, value):
        off, w = table[self.bits][name]
        pos = base + i * ent + off
        if value is None:
            return self.get(pos, w)
        self.put(pos, w, value)
        return self

    def ph(self, i, name, value=None):
        return self._entry(PH, self.eh("phoff"), self.eh("phentsize"), i,
                           name, value)

    def sh(self, i, name, value=None):
        return self._entry(SH, self.eh("shoff"), self.eh("shentsize"), i,
                           name, value)

    def find_ph(self, ptype):
        return next(i for i in range(self.eh("phnum"))
                    if self.ph(i, "type") == ptype)

    def find_sh(self, stype):
        return next(i for i in range(self.eh("shnum"))
                    if self.sh(i, "type") == stype)


def tiny(bits):
    """A small hand-made executable: 2 program headers, 4 sections."""
    ehsize, phent, shent = (64, 56, 64) if bits == 64 else (52, 32, 40)
    shstr = b"\0.text\0.bss\0.shstrtab\0"
    text_off = ehsize + 2 * phent
    code = b"\x31\xff\xb8\x3c\x00\x00\x00\x0f\x05"      # 9 bytes
    shstr_off = text_off + len(code)
    shoff = (shstr_off + len(shstr) + 7) & ~7
    img = Image(bytes([0x7f, 0x45, 0x4c, 0x46, 2 if bits == 64 else 1, 1, 1])
                + bytes(9) + bytes(ehsize - 16 + 2 * phent))
    img.eh("type", 2).eh("machine", 62 if bits == 64 else 3).eh("version", 1)
    img.eh("entry", 0x401000 + text_off).eh("phoff", ehsize)
    img.eh("shoff", shoff).eh("ehsize", ehsize).eh("phentsize", phent)
    img.eh("phnum", 2).eh("shentsize", shent).eh("shnum", 4)
    img.eh("shstrndx", 3)
    img.ph(0, "type", PT_LOAD).ph(0, "flags", 5).ph(0, "offset", 0)
    img.ph(0, "vaddr", 0x401000).ph(0, "paddr", 0x401000)
    img.ph(0, "filesz", text_off + len(code))
    img.ph(0, "memsz", text_off + len(code)).ph(0, "align", 0x1000)
    img.ph(1, "type", PT_GNU_STACK).ph(1, "flags", 6).ph(1, "align", 16)
    img.d += code + shstr
    img.d += bytes(shoff - len(img.d)) + bytes(4 * shent)
    img.sh(1, "name", 1).sh(1, "type", 1).sh(1, "flags", 6)
    img.sh(1, "addr", 0x401000 + text_off).sh(1, "offset", text_off)
    img.sh(1, "size", len(code)).sh(1, "addralign", 1)
    img.sh(2, "name", 7).sh(2, "type", 8).sh(2, "flags", 3)
    img.sh(2, "addr", 0x402000).sh(2, "offset", shstr_off)
    img.sh(2, "size", 0x100).sh(2, "addralign", 8)
    img.sh(3, "name", 12).sh(3, "type", 3).sh(3, "offset", shstr_off)
    img.sh(3, "size", len(shstr)).sh(3, "addralign", 1)
    return bytes(img.d)


def fixtures(bases):
    """Yields (name, bytes)."""
    for name, data in bases.items():
        yield name, data
    for bits in (32, 64):
        yield "tiny%d" % bits, tiny(bits)

    for bits in (32, 64):
        exe = bases["exec%d" % bits]
        n = "exec%d-" % bits
        size = len(exe)

        def v(*edits, base=exe):
            img = Image(base)
            for fn in edits:
                fn(img)
            return bytes(img.d)

        # structure variants
        yield n + "no-sections", v(lambda i: i.eh("shoff", 0).eh("shnum", 0)
                                   .eh("shstrndx", 0))
        yield n + "no-names", v(lambda i: i.eh("shstrndx", 0))
        yield n + "exec-stack", v(lambda i: i.ph(i.find_ph(PT_GNU_STACK),
                                                 "flags", 7))
        yield n + "no-gnu-stack", v(lambda i: i.ph(i.find_ph(PT_GNU_STACK),
                                                   "type", 0))
        yield n + "wx", v(lambda i: i.ph(i.find_ph(PT_LOAD), "flags", 7))
        yield n + "two-stacks", v(lambda i: i.ph(0, "type", PT_GNU_STACK)
                                  .ph(0, "flags", 7))
        yield n + "unknown-values", v(
            lambda i: i.eh("type", 0xfe00).eh("flags", 0x12345),
            lambda i: i.ph(0, "type", 0x60000000).ph(0, "flags", 0x100004),
            lambda i: i.sh(1, "type", 0x12345678).sh(1, "flags", 0x1000006),
            lambda i: i.sh(2, "type", 0x70000001),
            lambda i: i.put(7, 1, 97))
        yield n + "osabi-gnu", v(lambda i: i.put(7, 1, 3))
        yield n + "core", v(lambda i: i.eh("type", 4))

        # extended numbering, valid
        def ext_shnum(i):
            i.sh(0, "size", i.eh("shnum"))
            i.eh("shnum", 0)
        yield n + "ext-shnum", v(ext_shnum)

        def ext_shstrndx(i):
            i.sh(0, "link", i.eh("shstrndx"))
            i.eh("shstrndx", 0xffff)
        yield n + "ext-shstrndx", v(ext_shstrndx)

        def ext_phnum(i):
            i.sh(0, "info", i.eh("phnum"))
            i.eh("phnum", 0xffff)
        yield n + "ext-phnum", v(ext_phnum)
        yield n + "ext-shnum-huge", v(lambda i: i.sh(0, "size", 1 << 60)
                                      .eh("shnum", 0))
        yield n + "ext-shnum-overflow", v(
            lambda i: i.sh(0, "size", (1 << 64) - 1 if bits == 64
                           else 0xffffffff).eh("shnum", 0))
        yield n + "ext-phnum-no-sections", v(
            lambda i: i.eh("shoff", 0).eh("shnum", 0).eh("shstrndx", 0)
            .eh("phnum", 0xffff))

        # section names
        def names(i, f):
            k = i.eh("shstrndx")
            f(i, i.sh(k, "offset"), i.sh(k, "size"), k)
        yield n + "name-control", v(lambda i: names(i, lambda i, o, s, k: (
            i.put(o + i.sh(1, "name") + 1, 1, 1),
            i.put(o + i.sh(1, "name") + 2, 1, 0x80))))
        yield n + "name-range", v(lambda i: names(i, lambda i, o, s, k:
                                                  i.sh(1, "name", s + 5)))
        yield n + "name-at-end", v(lambda i: names(i, lambda i, o, s, k:
                                                   i.sh(1, "name", s - 1)))
        yield n + "name-unterminated", v(lambda i: names(
            i, lambda i, o, s, k: i.sh(k, "size", s - 1)))

        def long_names(i):
            table = (b"\0" + b"A" * 300 + b"\0" + b"B" * 255 + b"\0"
                     + b"C" * 256 + b"\0")
            k = i.eh("shstrndx")
            i.sh(k, "offset", len(i.d)).sh(k, "size", len(table))
            i.d += table
            i.sh(1, "name", 1)          # 300 bytes: longer than 255
            i.sh(2, "name", 302)        # 255 bytes: shown
            i.sh(3, "name", 558)        # 256 bytes: longer than 255
        yield n + "name-long", v(long_names)

        # data ranges
        def bss(i):
            return i.find_sh(8)
        yield n + "nobits-far", v(lambda i: i.sh(bss(i), "offset",
                                                 (1 << bits) - 16))
        yield n + "progbits-past-eof", v(lambda i: i.sh(1, "offset", size))
        yield n + "progbits-overflow", v(lambda i: i.sh(1, "offset", 1)
                                         .sh(1, "size", (1 << bits) - 1))
        yield n + "segment-past-eof", v(lambda i: i.ph(0, "offset", size)
                                        .ph(0, "filesz", 1))
        yield n + "segment-overflow", v(lambda i: i.ph(0, "offset",
                                                       (1 << bits) - 1)
                                        .ph(0, "filesz", 2))
        yield n + "filesz-gt-memsz", v(lambda i: i.ph(0, "memsz", 0))

        # fatal: identification
        for cls in (0, 3):
            yield n + "class-%d" % cls, v(lambda i, c=cls: i.put(4, 1, c))
        for data in (0, 2, 3):
            yield n + "data-%d" % data, v(lambda i, d=data: i.put(5, 1, d))
        for ver in (0, 2):
            yield n + "ident-version-%d" % ver, v(lambda i, x=ver:
                                                  i.put(6, 1, x))
        yield n + "magic", v(lambda i: i.put(3, 1, ord("G")))
        yield n + "machine-arm", v(lambda i: i.eh("machine", 40))
        yield n + "machine-other", v(lambda i: i.eh("machine",
                                                    3 if bits == 64 else 62))
        yield n + "machine-max", v(lambda i: i.eh("machine", 0xffff))
        for ver in (0, 2):
            yield n + "version-%d" % ver, v(lambda i, x=ver:
                                            i.eh("version", x))
        for value in (0, 65):
            yield n + "ehsize-%d" % value, v(lambda i, x=value:
                                             i.eh("ehsize", x))

        # fatal: tables
        for value in (0, 63, 0xffff):
            yield n + "shentsize-%d" % value, v(lambda i, x=value:
                                                i.eh("shentsize", x))
        for value in (0, 57):
            yield n + "phentsize-%d" % value, v(lambda i, x=value:
                                                i.eh("phentsize", x))
        yield n + "shoff-eof", v(lambda i: i.eh("shoff", size))
        yield n + "shoff-overflow", v(lambda i: i.eh("shoff", (1 << bits) - 8))
        yield n + "shnum-past-eof", v(lambda i: i.eh("shnum", 0xfeff))
        yield n + "phoff-overflow", v(lambda i: i.eh("phoff", (1 << bits) - 8))
        yield n + "phnum-past-eof", v(lambda i: i.eh("phnum", 0xfffe))
        yield n + "phoff-zero", v(lambda i: i.eh("phoff", 0))
        yield n + "shoff-zero", v(lambda i: i.eh("shoff", 0))
        yield n + "shstrndx-range", v(lambda i: i.eh("shstrndx",
                                                     i.eh("shnum")))
        yield n + "shstrndx-not-strtab", v(lambda i: i.eh("shstrndx", 1))
        yield n + "shstrndx-xindex-range", v(
            lambda i: i.sh(0, "link", 0xffffffff).eh("shstrndx", 0xffff))
        yield n + "shstrtab-past-eof", v(lambda i: names(
            i, lambda i, o, s, k: i.sh(k, "offset", size - 1)))
        yield n + "shstrtab-overflow", v(lambda i: names(
            i, lambda i, o, s, k: i.sh(k, "size", (1 << bits) - 1)))

        # truncation
        ehsize = 64 if bits == 64 else 52
        img = Image(exe)
        cuts = {"empty": 0, "3": 3, "magic": 4, "15": 15, "ident": 16,
                "header-1": ehsize - 1, "header": ehsize,
                "phdrs": img.eh("phoff") + img.eh("phentsize") + 3,
                "shdrs": size - 1}
        for label, length in cuts.items():
            yield n + "cut-" + label, exe[:length]
        bare = v(lambda i: i.eh("shoff", 0).eh("shnum", 0).eh("shstrndx", 0))
        yield n + "cut-phdrs-no-sections", bare[:cuts["phdrs"]]


def main():
    out = sys.argv[1]
    keys = ["exec32", "exec64", "obj32", "obj64", "so32", "so64"]
    bases = {}
    for key, path in zip(keys, sys.argv[2:]):
        with open(path, "rb") as fh:
            bases[key] = fh.read()
    os.makedirs(out, exist_ok=True)
    for name, data in fixtures(bases):
        with open(os.path.join(out, name), "wb") as fh:
            fh.write(data)
        print(name)


if __name__ == "__main__":
    main()
