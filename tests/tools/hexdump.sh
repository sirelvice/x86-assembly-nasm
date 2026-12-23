# Tests for tools/hexdump (run by `make tooltest`).
#
# Expected output comes from two independent sources: hand-written fixtures
# in tests/tools/hexdump/*.expected, and tests/tools/hexdump/reference.py, a
# Python implementation of the documented format that is run on the same
# arguments as the tool.

HD_DIR=tests/tools/hexdump
HD_FIX=$WORK/hexdump
mkdir -p "$HD_FIX"

# hd NAME [ARG]...: run the tool and the reference with the same arguments
hd() {
    local name=$1 a args=()
    shift
    python3 "$HD_DIR/reference.py" "$@" >"$HD_FIX/expected" ||
        { echo "reference.py failed for $name" >&2; exit 2; }
    for a in "$@"; do args+=(--arg "$a"); done
    t "$name" "${args[@]}" --out-file "$HD_FIX/expected"
}

# hd_stdin NAME MODES INPUT [ARG]...: the same, reading INPUT on stdin ("-")
hd_stdin() {
    local name=$1 modes=$2 input=$3 a args=()
    shift 3
    python3 "$HD_DIR/reference.py" "$@" - <"$input" >"$HD_FIX/expected" ||
        { echo "reference.py failed for $name" >&2; exit 2; }
    for a in "$@"; do args+=(--arg "$a"); done
    t "$name" "${args[@]}" --arg - --in-gen "cat '$input'" --modes "$modes" \
      --out-file "$HD_FIX/expected"
}

# ---- fixtures
F=$HD_FIX
: >"$F/empty"
printf 'A' >"$F/one"
printf 'Hello, world!\n' >"$F/hello"
printf '0123456789abcdef' >"$F/row16"
printf '0123456789abcdefXYZ' >"$F/row19"
printf '\000\101\012\177\200\377\040' >"$F/binary"
python3 -c 'import sys; sys.stdout.buffer.write(bytes(range(256)))' >"$F/all-bytes"
python3 -c 'import sys; sys.stdout.buffer.write(bytes(range(256)) * 1024)' >"$F/big"    # 256 KiB
head -c 3000 /dev/zero >"$F/zeros"
mkdir -p "$F/dir"
printf 'secret' >"$F/unreadable"
chmod 000 "$F/unreadable"
# Sparse 5 GiB file: holes everywhere except 16 bytes just past 4 GiB
truncate -s 5G "$F/sparse"
printf 'beyond 4 GiB....' | dd of="$F/sparse" bs=1 seek=$((4 * 1024 ** 3 + 8)) \
    conv=notrunc status=none

prog tools/hexdump

# ---- hand-written expected output
t fixture-hello --arg "$F/hello" --out-file "$HD_DIR/hello.expected"
t fixture-binary-width-4 --arg -w --arg 4 --arg "$F/binary" \
  --out-file "$HD_DIR/binary-w4.expected"
t fixture-empty --arg "$F/empty" --out '00000000\n'
t fixture-one-byte --arg "$F/one" \
  --out '00000000  41                                               |A|\n00000001\n'

# ---- formatting, compared with the reference
hd empty-file "$F/empty"
hd single-byte "$F/one"
hd partial-row "$F/hello"
hd complete-row "$F/row16"
hd row-and-partial "$F/row19"
hd every-byte-value "$F/all-bytes"
hd nul-and-high-bytes "$F/binary"
hd large-file "$F/big"
hd repeated-rows-are-not-squeezed "$F/zeros"
for w in 1 2 3 7 8 15 17 32 63 64; do
    hd "width-$w" -w "$w" "$F/all-bytes"
done

# ---- offset and length
hd offset "$F/all-bytes" -s 100
hd offset-mid-row -s 5 -w 8 "$F/all-bytes"
hd length -n 20 "$F/all-bytes"
hd offset-and-length -s 250 -n 4 "$F/all-bytes"
hd length-zero -n 0 "$F/all-bytes"
hd length-past-eof -n 1000 "$F/hello"
hd offset-at-eof -s 14 "$F/hello"
hd offset-past-eof -s 1000 "$F/hello"
hd offset-past-eof-empty -s 7 "$F/empty"
hd options-repeated -w 4 -w 8 -n 3 -n 10 "$F/all-bytes"
hd all-options -w 5 -s 3 -n 12 "$F/all-bytes"
hd options-after-file "$F/hello" -n 5
hd double-dash -n 3 -- "$F/hello"
hd sparse-past-4-gib -s $((4 * 1024 ** 3)) -n 40 "$F/sparse"
hd sparse-row-labels -s $((4 * 1024 ** 3 + 3)) -n 24 -w 10 "$F/sparse"
hd sparse-past-eof -s $((6 * 1024 ** 3)) "$F/sparse"
hd sparse-last-bytes -s $((5 * 1024 ** 3 - 5)) "$F/sparse"
t largest-offset --arg -s --arg 9223372036854775807 --arg "$F/hello" --out '7fffffffffffffff\n'

# ---- standard input
hd_stdin stdin-text 'file pipe paced' "$F/hello"
hd_stdin stdin-binary 'file pipe' "$F/all-bytes"
hd_stdin stdin-empty 'file pipe' "$F/empty"
hd_stdin stdin-offset-skips-pipe 'file pipe' "$F/big" -s 70000 -n 50
hd_stdin stdin-offset-past-eof 'file pipe' "$F/hello" -s 100
hd_stdin stdin-length 'file pipe' "$F/big" -n 33 -w 11
hd_stdin stdin-large 'file pipe' "$F/big"
# Seekable stdin (a redirected file) is positioned with lseek, so skipping
# past 4 GiB of a sparse file is instant; a pipe would have to stream it.
hd_stdin stdin-sparse-seek file "$F/sparse" -s $((4 * 1024 ** 3 + 4)) -n 20

# ---- help
t help --arg --help --out-file "$HD_DIR/help.expected"
t help-first --arg --help --arg "$F/missing" --out-file "$HD_DIR/help.expected"

# ---- invalid command lines (status 1)
E_USE='error: missing file operand (use - for standard input)\n'
t no-arguments --err "$E_USE" --rc 1
t only-options --arg -n --arg 4 --err "$E_USE" --rc 1
t two-files --arg "$F/one" --arg "$F/hello" \
  --err "error: too many file operands: $F/hello\n" --rc 1
t unknown-option --arg -x --arg "$F/one" --err 'error: unknown option: -x\n' --rc 1
t unknown-long-option --arg --width --err 'error: unknown option: --width\n' --rc 1
t attached-value-not-supported --arg -w16 --arg "$F/one" \
  --err 'error: unknown option: -w16\n' --rc 1
t missing-width --arg -w --err 'error: option requires a value: -w\n' --rc 1
t missing-offset --arg "$F/one" --arg -s --err 'error: option requires a value: -s\n' --rc 1
t missing-length --arg "$F/one" --arg -n --err 'error: option requires a value: -n\n' --rc 1
t width-zero --arg -w --arg 0 --arg "$F/one" \
  --err 'error: width out of range (1 to 64): 0\n' --rc 1
t width-too-large --arg -w --arg 65 --arg "$F/one" \
  --err 'error: width out of range (1 to 64): 65\n' --rc 1
t width-overflow --arg -w --arg 18446744073709551616 --arg "$F/one" \
  --err 'error: width out of range (1 to 64): 18446744073709551616\n' --rc 1
t width-not-a-number --arg -w --arg abc --arg "$F/one" \
  --err 'error: invalid width: abc\n' --rc 1
t width-negative --arg -w --arg -4 --arg "$F/one" --err 'error: invalid width: -4\n' --rc 1
t width-empty --arg -w --arg '' --arg "$F/one" --err 'error: invalid width: \n' --rc 1
t offset-negative --arg -s --arg -1 --arg "$F/one" --err 'error: invalid offset: -1\n' --rc 1
t offset-with-space --arg -s --arg ' 5' --arg "$F/one" --err 'error: invalid offset:  5\n' --rc 1
t offset-hex-not-supported --arg -s --arg 0x10 --arg "$F/one" \
  --err 'error: invalid offset: 0x10\n' --rc 1
t offset-above-int64 --arg -s --arg 9223372036854775808 --arg "$F/one" \
  --err 'error: offset out of range: 9223372036854775808\n' --rc 1
t offset-overflow --arg -s --arg 99999999999999999999 --arg "$F/one" \
  --err 'error: offset out of range: 99999999999999999999\n' --rc 1
t length-negative --arg -n --arg -5 --arg "$F/one" --err 'error: invalid length: -5\n' --rc 1
t length-overflow --arg -n --arg 18446744073709551616 --arg "$F/one" \
  --err 'error: length out of range: 18446744073709551616\n' --rc 1
t dash-dash-then-option-name --arg -- --arg -w \
  --err 'error: cannot open file: no such file or directory\n' --rc 3

# ---- file errors (status 3)
t missing-file --arg "$F/missing" --err 'error: cannot open file: no such file or directory\n' --rc 3
t directory --arg "$F/dir" --out '' --err 'error: read failed: is a directory\n' --rc 3
t not-a-directory --arg "$F/one/x" --err 'error: cannot open file: not a directory\n' --rc 3
if [ "$(id -u)" -ne 0 ]; then
    t permission-denied --arg "$F/unreadable" \
      --err 'error: cannot open file: permission denied\n' --rc 3
fi

# ---- output errors and memory bounds, through wrapper scripts
cat >"$F/full-output" <<WRAP
#!/bin/sh
exec "$BUILD/tools/hexdump" "\$@" >/dev/full
WRAP
# Address space limited to 4 MiB: the tool must stream any amount of input
# within its fixed buffers.
cat >"$F/limited-memory" <<WRAP
#!/bin/sh
ulimit -v 4096 || exit 99
exec "$BUILD/tools/hexdump" "\$@"
WRAP
chmod +x "$F/full-output" "$F/limited-memory"

current_label=tools/hexdump-to-dev-full current_bin=$F/full-output current_build_error=
t write-error --arg "$F/big" --err 'error: write failed: no space left on device\n' --rc 3

current_label=tools/hexdump-in-4-mib current_bin=$F/limited-memory current_build_error=
python3 "$HD_DIR/reference.py" "$F/big" >"$HD_FIX/expected"
t whole-file --arg "$F/big" --out-file "$HD_FIX/expected"
python3 "$HD_DIR/reference.py" -s 4000000 -n 40 - < <(head -c 4000100 /dev/zero) >"$HD_FIX/expected"
t pipe-skip-4-mb --arg -s --arg 4000000 --arg -n --arg 40 --arg - \
  --in-gen 'head -c 4000100 /dev/zero' --modes pipe --out-file "$HD_FIX/expected"

# ---- seek errors: hexdump linked with an lseek that fails every SEEK_SET
# with EINVAL (tests/tools/hexdump/lseek_einval.asm). EINVAL counts as "past
# the end" only when lseek(SEEK_END) reports a size below OFFSET.
current_label=tools/hexdump-lseek-einval
current_bin=$BUILD/tests/tools/hexdump-lseek-einval current_build_error=
t einval-inside-file-is-an-error --arg -s --arg 2 --arg "$F/hello" \
  --err 'error: cannot seek: invalid argument\n' --rc 3
t einval-at-file-size-is-an-error --arg -s --arg 14 --arg "$F/hello" \
  --err 'error: cannot seek: invalid argument\n' --rc 3
t einval-past-file-size-is-end --arg -s --arg 15 --arg "$F/hello" --out '0000000f\n'
t einval-without-size-is-an-error --arg -s --arg 1000 --arg - \
  --in-gen "cat '$F/hello'" --modes file \
  --err 'error: cannot seek: invalid argument\n' --rc 3
t no-offset-no-seek --arg "$F/one" \
  --out '00000000  41                                               |A|\n00000001\n'
