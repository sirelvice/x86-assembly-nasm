# Build, test and ELF verification for the NASM programs and libraries.
#
#   make              build every program, both architectures
#   make all32        build the i386 programs (programs/, workbench/)
#   make all64        build the x86-64 programs (programs64/)
#   make test         run every test suite (test32 and test64)
#   make test32       progtest and libtest
#   make test64       progtest64 and libtest64
#   make progtest     i386 program regression suite (tests/run.sh)
#   make libtest      libasm32 unit tests (tests/run-lib.sh)
#   make progtest64   x86-64 program regression suite (tests/cases64/)
#   make libtest64    libasm64 unit tests
#   make elfcheck     verify ELF properties of every program (tests/elfcheck.sh)
#   make clean        remove $(BUILD)/
#
# Every source <dir>/<name>.asm is built to $(BUILD)/<dir>/<name>, so the two
# architectures never share an object or binary: i386 code lives in
# programs/, workbench/, lib/x86/ and tests/lib/; x86-64 code in programs64/,
# lib/x86_64/ and tests/lib64/. lib/x86/ becomes libasm32.a and lib/x86_64/
# becomes libasm64.a; ld copies in only the members a program references.

NASM ?= nasm
LD   ?= ld
AR   ?= ar

BUILD ?= build

NASMFLAGS   := -f elf32 -g -F dwarf -w+all -w+error -I include/
LDFLAGS     := -m elf_i386
NASMFLAGS64 := -f elf64 -g -F dwarf -w+all -w+error -I include/
LDFLAGS64   := -m elf_x86_64

# ---- i386 ----
PROGRAM_SRCS := $(sort $(shell find programs workbench -type f -name '*.asm'))
LIB_SRCS     := $(sort $(wildcard lib/x86/*.asm))

PROGRAMS     := $(patsubst %.asm,$(BUILD)/%,$(PROGRAM_SRCS))
PROGRAM_OBJS := $(addsuffix .o,$(PROGRAMS))
LIB_OBJS     := $(patsubst %.asm,$(BUILD)/%.o,$(LIB_SRCS))
LIB_ARCHIVE  := $(if $(LIB_OBJS),$(BUILD)/lib/libasm32.a)

# Library unit tests: tests/lib/test_<name>.asm, each linked with the harness
# and the archive.
LIBTEST_SRCS := $(sort $(wildcard tests/lib/test_*.asm))
LIBTESTS     := $(patsubst %.asm,$(BUILD)/%,$(LIBTEST_SRCS))
HARNESS_OBJ  := $(BUILD)/tests/lib/harness.o
LIBTEST_OBJS := $(addsuffix .o,$(LIBTESTS)) $(HARNESS_OBJ)

# ---- x86-64 ----
PROGRAM64_SRCS := $(sort $(shell find programs64 -type f -name '*.asm'))
LIB64_SRCS     := $(sort $(wildcard lib/x86_64/*.asm))

PROGRAMS64     := $(patsubst %.asm,$(BUILD)/%,$(PROGRAM64_SRCS))
PROGRAM64_OBJS := $(addsuffix .o,$(PROGRAMS64))
LIB64_OBJS     := $(patsubst %.asm,$(BUILD)/%.o,$(LIB64_SRCS))
LIB64_ARCHIVE  := $(if $(LIB64_OBJS),$(BUILD)/lib/libasm64.a)

LIBTEST64_SRCS := $(sort $(wildcard tests/lib64/test_*.asm))
LIBTESTS64     := $(patsubst %.asm,$(BUILD)/%,$(LIBTEST64_SRCS))
HARNESS64_OBJ  := $(BUILD)/tests/lib64/harness.o
LIBTEST64_OBJS := $(addsuffix .o,$(LIBTESTS64)) $(HARNESS64_OBJ)

# test_io replaces the system call wrappers with test doubles (ld --wrap) to
# inject partial transfers, EINTR and errors, and to check stack alignment at
# every call the library makes between its own modules.
WRAP_IO := asm64_sys_read asm64_sys_write asm64_read asm64_write_all
$(BUILD)/tests/lib64/test_io: LDWRAP := $(addprefix --wrap=,$(WRAP_IO))

OBJS32 := $(PROGRAM_OBJS) $(LIB_OBJS) $(LIBTEST_OBJS)
OBJS64 := $(PROGRAM64_OBJS) $(LIB64_OBJS) $(LIBTEST64_OBJS)
DEPS   := $(OBJS32:.o=.d) $(OBJS64:.o=.d)

MAKEFLAGS += --no-builtin-rules
.SUFFIXES:
.DELETE_ON_ERROR:
.PHONY: all all32 all64 test test32 test64 progtest libtest progtest64 \
        libtest64 elfcheck clean

all: all32 all64
all32: $(PROGRAMS)
all64: $(PROGRAMS64)

# Per-architecture assembler flags.
$(LIBTEST_OBJS): NASMFLAGS += -I tests/lib/
$(PROGRAM64_OBJS) $(LIB64_OBJS): NASMFLAGS := $(NASMFLAGS64)
$(LIBTEST64_OBJS): NASMFLAGS := $(NASMFLAGS64) -I tests/lib64/

# Assemble, then record %include dependencies for incremental rebuilds.
# Dependencies come from a separate `nasm -M` pass because NASM 2.16.01's
# -MD (dependencies while assembling) omits included files.
$(OBJS32) $(OBJS64): $(BUILD)/%.o: %.asm Makefile
	@mkdir -p $(@D)
	$(NASM) $(NASMFLAGS) -o $@ $<
	$(NASM) $(NASMFLAGS) -M -MF $(@:.o=.d) -MT $@ -MP $<

$(LIB_ARCHIVE): $(LIB_OBJS)
$(LIB64_ARCHIVE): $(LIB64_OBJS)
$(LIB_ARCHIVE) $(LIB64_ARCHIVE):
	@mkdir -p $(@D)
	rm -f $@
	$(AR) rcs $@ $^

# Link. The archive must follow the objects so their references resolve.
$(PROGRAMS): $(BUILD)/%: $(BUILD)/%.o $(LIB_ARCHIVE)
	$(LD) $(LDFLAGS) -o $@ $< $(LIB_ARCHIVE)

$(LIBTESTS): $(BUILD)/%: $(BUILD)/%.o $(HARNESS_OBJ) $(LIB_ARCHIVE)
	$(LD) $(LDFLAGS) -o $@ $< $(HARNESS_OBJ) $(LIB_ARCHIVE)

$(PROGRAMS64): $(BUILD)/%: $(BUILD)/%.o $(LIB64_ARCHIVE)
	$(LD) $(LDFLAGS64) -o $@ $< $(LIB64_ARCHIVE)

$(LIBTESTS64): $(BUILD)/%: $(BUILD)/%.o $(HARNESS64_OBJ) $(LIB64_ARCHIVE)
	$(LD) $(LDFLAGS64) $(LDWRAP) -o $@ $< $(HARNESS64_OBJ) $(LIB64_ARCHIVE)

test: test32 test64
test32: progtest libtest
test64: progtest64 libtest64

# The runner builds assemble-time test variants with the same toolchain flags.
progtest: all32
	NASM='$(NASM)' NASMFLAGS='$(NASMFLAGS)' LD='$(LD)' LDFLAGS='$(LDFLAGS)' \
	LIB_ARCHIVE='$(LIB_ARCHIVE)' tests/run.sh $(BUILD)

libtest: $(LIBTESTS)
	tests/run-lib.sh $(LIBTESTS)

progtest64: all64
	TEST_CASES='tests/cases64/*.sh' tests/run.sh $(BUILD)

libtest64: $(LIBTESTS64)
	tests/run-lib.sh $(LIBTESTS64)

elfcheck: all
	tests/elfcheck.sh --arch i386 $(PROGRAMS) --arch x86_64 $(PROGRAMS64)

clean:
	rm -rf $(BUILD)

-include $(DEPS)
