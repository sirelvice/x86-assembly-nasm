# Tests for tools/elfinspect (run by `make tooltest`).
#
# Expected output comes from three sources:
# - golden files in tests/tools/elfinspect/*.expected, for two small ELF
#   files built byte by byte (make_fixtures.py) and the help text;
# - tests/tools/elfinspect/reference.py, a Python implementation of the
#   documented behaviour, for every fixture written by make_fixtures.py
#   (valid files, patched headers and tables, truncations) and for the
#   mutation suite (mutate.py);
# - GNU readelf, for the numbers and names shown for well-formed files
#   (readelf_check.py).

EI_DIR=tests/tools/elfinspect
EI_FIX=$WORK/elfinspect
F=$EI_FIX/files
X=$EI_FIX/expected
mkdir -p "$F" "$X"

# ---- fixtures
# Bases: programs from this repository, library objects, and shared objects
# linked here from a small position-independent source. The first four are
# prerequisites of `make tooltest` (ELF_FIXTURE_INPUTS in the Makefile).
for f in "$BUILD/programs/calculator/main" "$BUILD/programs64/args/main" \
         "$BUILD/lib/x86/io.o" "$BUILD/lib/x86_64/io.o"; do
    [ -f "$f" ] || { echo "missing fixture input $f (see ELF_FIXTURE_INPUTS in the Makefile)" >&2; exit 2; }
done
for bits in 32 64; do
    ${NASM:-nasm} -f elf$bits -o "$EI_FIX/shared$bits.o" "$EI_DIR/shared.asm" ||
        { echo "cannot assemble $EI_DIR/shared.asm" >&2; exit 2; }
done
${LD:-ld} -m elf_i386 -shared -o "$EI_FIX/so32" "$EI_FIX/shared32.o" &&
${LD:-ld} -m elf_x86_64 -shared -o "$EI_FIX/so64" "$EI_FIX/shared64.o" ||
    { echo "cannot link the shared object fixtures" >&2; exit 2; }
python3 "$EI_DIR/make_fixtures.py" "$F" \
    "$BUILD/programs/calculator/main" "$BUILD/programs64/args/main" \
    "$BUILD/lib/x86/io.o" "$BUILD/lib/x86_64/io.o" \
    "$EI_FIX/so32" "$EI_FIX/so64" >"$EI_FIX/list" ||
    { echo "make_fixtures.py failed" >&2; exit 2; }
strip -o "$F/stripped32" "$BUILD/programs/calculator/main" &&
strip -o "$F/stripped64" "$BUILD/programs64/args/main" ||
    { echo "strip failed" >&2; exit 2; }
echo stripped32 >>"$EI_FIX/list"
echo stripped64 >>"$EI_FIX/list"
: >"$F/empty"
printf 'hello, world\n' >"$F/text"
printf '\177ELF' >"$F/magic-only"
mkfifo "$F/fifo"

# shellcheck disable=SC2046
python3 "$EI_DIR/reference.py" --expect "$F" "$X" $(cat "$EI_FIX/list") ||
    { echo "reference.py failed" >&2; exit 2; }

# ei NAME OPTION FIXTURE: compare with the reference's expectations
ei() {
    t "$1" --arg "$2" --arg "$F/$3" --out-file "$X/$3.$2.out" \
      --err-file "$X/$3.$2.err" --rc "$(cat "$X/$3.$2.rc")"
}

prog tools/elfinspect

# ---- command line
t help --arg --help --out-file "$EI_DIR/help.expected"
t help-after-option --arg -h --arg --help --out-file "$EI_DIR/help.expected"
t no-arguments --err 'error: missing file operand\n' --rc 1
t only-options --arg -hl --err 'error: missing file operand\n' --rc 1
t two-files --arg "$F/tiny64" --arg x \
  --err 'error: too many file operands: x\n' --rc 1
t unknown-short --arg -x --arg "$F/tiny64" --err 'error: unknown option: -x\n' --rc 1
t unknown-bundled --arg -hSz --arg "$F/tiny64" \
  --err 'error: unknown option: -z\n' --rc 1
t unknown-long --arg --all --arg "$F/tiny64" \
  --err 'error: unknown option: --all\n' --rc 1
t help-is-exact --arg --hel --err 'error: unknown option: --hel\n' --rc 1
t dash-is-a-file --arg - \
  --err 'error: cannot open file: no such file or directory\n' --rc 3
t dashdash-then-option --arg -- --arg -h \
  --err 'error: cannot open file: no such file or directory\n' --rc 3
t default-is-all --arg "$F/tiny64" --out-file "$EI_DIR/tiny64.expected"
t all-32 --arg -a --arg "$F/tiny32" --out-file "$EI_DIR/tiny32.expected"
t bundled-all --arg -hlS --arg "$F/tiny64" --out-file "$EI_DIR/tiny64.expected"
t separate-all --arg -S --arg -l --arg -h --arg "$F/tiny64" \
  --out-file "$EI_DIR/tiny64.expected"
t dashdash --arg -a --arg -- --arg "$F/tiny64" --out-file "$EI_DIR/tiny64.expected"
t file-before-options --arg "$F/tiny64" --arg -a --out-file "$EI_DIR/tiny64.expected"

# ---- files that cannot be inspected
t missing-file --arg "$F/no-such-file" \
  --err 'error: cannot open file: no such file or directory\n' --rc 3
t directory --arg "$F" --err 'error: not a regular file\n' --rc 2
t fifo-does-not-block --arg "$F/fifo" --err 'error: not a regular file\n' --rc 2
t device --arg /dev/null --err 'error: not a regular file\n' --rc 2
t empty-file --arg "$F/empty" --err 'error: not an ELF file\n' --rc 2
t text-file --arg "$F/text" --err 'error: not an ELF file\n' --rc 2
t magic-only --arg "$F/magic-only" --err 'error: truncated ELF header\n' --rc 2
if [ "$(id -u)" != 0 ]; then      # root can read any file
    printf 'x' >"$F/unreadable"
    chmod 000 "$F/unreadable"
    t unreadable --arg "$F/unreadable" \
      --err 'error: cannot open file: permission denied\n' --rc 3
fi

# ---- literal anchors for diagnostics (the reference computes the rest)
t anchor-class --arg "$F/exec64-class-3" --err 'error: invalid ELF class: 3\n' --rc 2
t anchor-big-endian --arg "$F/exec32-data-2" \
  --err 'error: unsupported byte order: big-endian\n' --rc 2
t anchor-machine --arg "$F/exec32-machine-other" \
  --err 'error: unsupported architecture for ELF32: machine 62\n' --rc 2
t anchor-overflow --arg "$F/exec64-shoff-overflow" \
  --err 'error: section header table out of bounds\n' --rc 2
t anchor-xnum --arg "$F/exec64-ext-phnum-no-sections" \
  --err 'error: extended program header count needs section header 0\n' --rc 2

# ---- every fixture with -a; the valid ones with each option set
while read -r name; do
    ei "$name" -a "$name"
done <"$EI_FIX/list"
for name in exec32 exec64 obj32 obj64 so32 so64 stripped32 stripped64 \
            exec64-no-sections exec64-exec-stack exec32-wx exec64-ext-phnum; do
    for option in -h -l -S -lS; do
        ei "$name$option" "$option" "$name"
    done
done

# ---- I/O failures
cat >"$EI_FIX/full-output" <<WRAP
#!/bin/sh
exec "$BUILD/tools/elfinspect" "\$@" >/dev/full
WRAP
chmod +x "$EI_FIX/full-output"
current_label=tools/elfinspect-to-dev-full current_bin=$EI_FIX/full-output current_build_error=
t write-error --arg "$F/exec64" \
  --err 'error: write failed: no space left on device\n' --rc 3

# Test doubles for asm64_pread_full (tests/tools/elfinspect/pread_fault.asm):
# the header reads normally, every later read is short or fails.
current_label=tools/elfinspect-pread-short
current_bin=$BUILD/tests/tools/elfinspect-pread-short current_build_error=
t file-shrinks --arg "$F/tiny64" --err 'error: file changed while reading\n' --rc 3
t header-only-reads-once --arg "$F/exec64-no-sections" --arg -h \
  --out-file "$X/exec64-no-sections.-h.out"
current_label=tools/elfinspect-pread-eio
current_bin=$BUILD/tests/tools/elfinspect-pread-eio current_build_error=
t read-error --arg "$F/tiny64" \
  --err 'error: read failed: input/output error\n' --rc 3

# ---- readelf cross-check and mutation suite, each run as one case
cat >"$EI_FIX/readelf-check" <<WRAP
#!/bin/sh
cd "$F" && exec python3 "$PWD/$EI_DIR/readelf_check.py" "$BUILD/tools/elfinspect" \
    exec32 exec64 obj32 obj64 so32 so64 tiny32 tiny64 stripped32 stripped64 \
    exec32-exec-stack exec64-wx exec64-no-gnu-stack exec64-no-sections \
    exec32-ext-shnum exec64-ext-shstrndx exec64-ext-phnum "$BUILD/tools/elfinspect"
WRAP
# Failing mutants are kept under $ARTIFACTS/elfinspect-mutation, which
# outlives the runner's $WORK. Stale ones from an earlier run are removed when
# this case runs, not when the file is sourced, so a filtered run that skips
# the case keeps earlier evidence.
cat >"$EI_FIX/mutate" <<WRAP
#!/bin/sh
rm -rf "\$ARTIFACTS/elfinspect-mutation"
cd "$F" && exec python3 "$PWD/$EI_DIR/mutate.py" "$BUILD/tools/elfinspect" \
    "\$WORK/mutants" "\$ARTIFACTS/elfinspect-mutation" \
    20261223 200 exec32 exec64 obj32 obj64 so32 so64 tiny32 tiny64
WRAP
chmod +x "$EI_FIX/readelf-check" "$EI_FIX/mutate"
current_label=tools/elfinspect-readelf current_bin=$EI_FIX/readelf-check current_build_error=
t agrees --out '18 files agree with readelf\n'
current_label=tools/elfinspect-mutation current_bin=$EI_FIX/mutate current_build_error=
TIMEOUT_SAVED=$TIMEOUT TIMEOUT=300
t seeded-1600 --out '1600 mutants checked\n'
TIMEOUT=$TIMEOUT_SAVED

# Failure retention: a deliberately wrong elfinspect (it appends a line to its
# output) makes mutate.py fail inside a nested runner. After that runner has
# exited and deleted its own $WORK, the failing mutant and its description
# must remain, and the recorded commands must reproduce the difference.
cat >"$EI_FIX/wrong-elfinspect" <<WRAP
#!/bin/sh
"$BUILD/tools/elfinspect" "\$@"
status=\$?
echo "extra line"
exit \$status
WRAP
cat >"$EI_FIX/nested-mutate" <<WRAP
#!/bin/sh
cd "$F" && exec python3 "$PWD/$EI_DIR/mutate.py" "$EI_FIX/wrong-elfinspect" \
    "\$WORK/mutants" "\$ARTIFACTS/elfinspect-mutation" 7 1 tiny64
WRAP
cat >"$EI_FIX/nested-cases.sh" <<CASES
current_label=nested current_bin=$EI_FIX/nested-mutate current_build_error=
t fails --out '1 mutants checked\\n'
CASES
cat >"$EI_FIX/retention-check" <<WRAP
#!/bin/sh
A="$EI_FIX/nested-artifacts"
rm -rf "\$A"
if TEST_CASES="$EI_FIX/nested-cases.sh" TEST_ARTIFACTS="\$A" \
       "$PWD/tests/run.sh" "$BUILD" >/dev/null 2>&1; then
    echo "the nested run did not fail"; exit 1
fi
set -- "\$A"/elfinspect-mutation/*.elf
[ -f "\$1" ] || { echo "no mutant was retained"; exit 1; }
echo "retained mutants: \$#"
grep -q '^reproduce:' "\${1%.elf}.txt" && echo "description: present"
opt=\$(sed -n 's/^option: *//p' "\${1%.elf}.txt")
python3 "$PWD/$EI_DIR/reference.py" \$opt "\$1" >"\$A/reference" 2>&1
"$EI_FIX/wrong-elfinspect" \$opt "\$1" >"\$A/wrong" 2>&1
"$BUILD/tools/elfinspect" \$opt "\$1" >"\$A/real" 2>&1
cmp -s "\$A/reference" "\$A/wrong" || echo "wrong binary: differs from the reference"
cmp -s "\$A/reference" "\$A/real" && echo "real binary: matches the reference"
WRAP
chmod +x "$EI_FIX/wrong-elfinspect" "$EI_FIX/nested-mutate" "$EI_FIX/retention-check"
current_label=tools/elfinspect-mutation current_bin=$EI_FIX/retention-check current_build_error=
t failing-mutant-is-retained --out 'retained mutants: 1\ndescription: present\nwrong binary: differs from the reference\nreal binary: matches the reference\n'

# A relative TEST_ARTIFACTS is relative to the directory the runner was
# started from, not the repository root it changes to.
mkdir -p "$EI_FIX/caller"
cat >"$EI_FIX/retention-relative" <<WRAP
#!/bin/sh
cd "$EI_FIX/caller" || exit 2
rm -rf rel-artifacts
TEST_CASES="$EI_FIX/nested-cases.sh" TEST_ARTIFACTS=rel-artifacts \
    "$PWD/tests/run.sh" "$BUILD" >/dev/null 2>&1
set -- rel-artifacts/elfinspect-mutation/*.elf
[ -f "\$1" ] && echo "retained under the calling directory: \$#"
WRAP
# A filtered run that does not run the mutation case keeps earlier evidence.
cat >"$EI_FIX/retention-filtered" <<WRAP
#!/bin/sh
A="$EI_FIX/filtered-artifacts"
rm -rf "\$A"
mkdir -p "\$A/elfinspect-mutation"
echo evidence >"\$A/elfinspect-mutation/earlier.txt"
TEST_CASES="$PWD/tests/tools/elfinspect.sh" TEST_ARTIFACTS="\$A" \
    "$PWD/tests/run.sh" "$BUILD" tools/elfinspect/help >"$EI_FIX/filtered-log" 2>&1
echo "filtered run status \$?"
cat "\$A/elfinspect-mutation/earlier.txt"
WRAP
chmod +x "$EI_FIX/retention-relative" "$EI_FIX/retention-filtered"
current_label=tools/elfinspect-mutation current_bin=$EI_FIX/retention-relative current_build_error=
t relative-artifacts-path --out 'retained under the calling directory: 1\n'
current_label=tools/elfinspect-mutation current_bin=$EI_FIX/retention-filtered current_build_error=
t filtered-run-keeps-evidence --out 'filtered run status 0\nevidence\n'

# ---- SIGPIPE (tests/tools/pipe_status.py), as for hexdump
for mode in open closed ignored; do
    cat >"$EI_FIX/pipe-$mode" <<WRAP
#!/bin/sh
exec python3 "$PWD/tests/tools/pipe_status.py" $mode "$BUILD/tools/elfinspect" "\$@"
WRAP
    chmod +x "$EI_FIX/pipe-$mode"
done
{ cat "$X/exec64.-a.out"; echo 'exit 0'; } >"$EI_FIX/expected-pipe-open"
current_label=tools/elfinspect-pipe current_bin=$EI_FIX/pipe-open current_build_error=
t open-pipe --arg "$F/exec64" --out-file "$EI_FIX/expected-pipe-open"
current_label=tools/elfinspect-pipe current_bin=$EI_FIX/pipe-closed current_build_error=
t closed-pipe --arg "$F/exec64" --out 'signal SIGPIPE (shell status 141)\n'
current_label=tools/elfinspect-pipe current_bin=$EI_FIX/pipe-ignored current_build_error=
t closed-pipe-sigpipe-ignored --arg "$F/exec64" --out 'exit 3\n' \
  --err 'error: write failed: broken pipe\n'
