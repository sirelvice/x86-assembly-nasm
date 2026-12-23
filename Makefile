# Build, test and ELF verification for the x86-32 NASM programs.
#
#   make            build every program into $(BUILD)/ (default: build/)
#   make test       run both test suites below
#   make progtest   build, then run the program regression suite (tests/run.sh)
#   make libtest    build and run the library unit tests (tests/run-lib.sh)
#   make elfcheck   build, then verify ELF properties (tests/elfcheck.sh)
#   make clean      remove $(BUILD)/
#
# Every program is built from <dir>/<name>.asm to $(BUILD)/<dir>/<name>, so
# programs that share a file name (main.asm) never collide. Shared routines in
# lib/x86/ are collected into the static archive libasm32.a; ld copies in only
# the members a program actually references.

NASM ?= nasm
LD   ?= ld
AR   ?= ar

BUILD ?= build

NASMFLAGS := -f elf32 -g -F dwarf -w+all -w+error -I include/
LDFLAGS   := -m elf_i386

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

DEPS := $(PROGRAM_OBJS:.o=.d) $(LIB_OBJS:.o=.d) $(LIBTEST_OBJS:.o=.d)

MAKEFLAGS += --no-builtin-rules
.SUFFIXES:
.DELETE_ON_ERROR:
.PHONY: all test progtest libtest elfcheck clean

all: $(PROGRAMS)

# Assemble, then record %include dependencies for incremental rebuilds.
# Dependencies come from a separate `nasm -M` pass because NASM 2.16.01's
# -MD (dependencies while assembling) omits included files.
$(PROGRAM_OBJS) $(LIB_OBJS) $(LIBTEST_OBJS): $(BUILD)/%.o: %.asm Makefile
	@mkdir -p $(@D)
	$(NASM) $(NASMFLAGS) -o $@ $<
	$(NASM) $(NASMFLAGS) -M -MF $(@:.o=.d) -MT $@ -MP $<

$(LIB_ARCHIVE): $(LIB_OBJS)
	@mkdir -p $(@D)
	rm -f $@
	$(AR) rcs $@ $^

# Link. The archive must follow the object so its references resolve.
$(PROGRAMS): $(BUILD)/%: $(BUILD)/%.o $(LIB_ARCHIVE)
	$(LD) $(LDFLAGS) -o $@ $< $(LIB_ARCHIVE)

$(LIBTEST_OBJS): NASMFLAGS += -I tests/lib/

$(LIBTESTS): $(BUILD)/%: $(BUILD)/%.o $(HARNESS_OBJ) $(LIB_ARCHIVE)
	$(LD) $(LDFLAGS) -o $@ $< $(HARNESS_OBJ) $(LIB_ARCHIVE)

test: progtest libtest

# The runner builds assemble-time test variants with the same toolchain flags.
progtest: all
	NASM='$(NASM)' NASMFLAGS='$(NASMFLAGS)' LD='$(LD)' LDFLAGS='$(LDFLAGS)' \
	LIB_ARCHIVE='$(LIB_ARCHIVE)' tests/run.sh $(BUILD)

libtest: $(LIBTESTS)
	tests/run-lib.sh $(LIBTESTS)

elfcheck: all
	tests/elfcheck.sh $(PROGRAMS)

clean:
	rm -rf $(BUILD)

-include $(DEPS)
