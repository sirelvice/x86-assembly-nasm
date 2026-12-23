#!/usr/bin/env bash
# Deterministic black-box regression runner.
#
# Usage: tests/run.sh BUILD_DIR [FILTER]
#
# Sources every tests/cases/*.sh file (or the files matching TEST_CASES).
# Those files call:
#
#   prog PATH                  select the program $BUILD/PATH for later cases
#   variant LABEL SRC DEF...   assemble SRC with -DDEF... into
#                              $BUILD/test-variants/LABEL and select it
#   t NAME [--in ESC | --in-gen CMD | --in-file FILE] [--out ESC] [--err ESC]
#          [--rc N]
#          [--modes "file pipe paced"] [--arg ARG]... [--out-file FILE]
#          [--err-file FILE]
#
# ESC strings are expanded with printf '%b' (\n, \r, \0NNN, ...) into files,
# so every comparison is a byte-exact cmp(1) of files; no output passes through
# shell command substitution. --out/--err default to empty, --rc to 0.
# Each --arg adds one command-line argument, passed to the program verbatim.
# --in-file FILE redirects stdin from FILE itself (file mode) or pipes it (pipe
# and paced modes) without copying it, for large or sparse fixtures. FILE must
# be an existing, readable regular file (it may be empty).
# A missing or unreadable --in-file, --out-file or --err-file, a failing
# --in-gen command, or an input producer that fails during a pipe or paced
# run is a harness failure: every mode of the case fails. A fixture that
# fails validation is never opened or copied. Pipe and paced input is written
# by tests/feed.py, which stops at once, without failing, when the program
# closes its stdin, and fails (status 3) when the input cannot be read.
# --out-file FILE takes the expected stdout bytes from FILE instead of --out,
# --err-file FILE the expected stderr bytes instead of --err.
# Case files may create fixture files under $WORK.
#
# Input modes (default: all three when the case has input, otherwise "file"):
#   file   stdin redirected from a regular file
#   pipe   whole input written into a pipe in 64 KiB blocks by tests/feed.py
#   paced  input written one line at a time with a delay, the way a terminal
#          delivers it; not suitable for inputs containing NUL bytes
#
# Each case/mode fails on: unexpected exit status, termination by a signal,
# timeout, unexpected NUL bytes in stdout/stderr, or any byte difference.
#
# Environment: TEST_CASES (glob of case files, default tests/cases/*.sh),
# TEST_TIMEOUT (seconds, default 5), TEST_PACE (seconds between
# paced lines, default 0.05), NASM, NASMFLAGS, LD, LDFLAGS, LIB_ARCHIVE
# (passed by the Makefile so variants are built exactly like programs),
# TEST_ARTIFACTS (default BUILD_DIR/test-artifacts).
#
# $WORK is deleted when the runner exits. Case files keep evidence of
# failures, such as failing fuzz inputs, under $ARTIFACTS instead, and create
# it only when something fails.

set -u

if [ $# -lt 1 ]; then
    echo "usage: $0 BUILD_DIR [FILTER]" >&2
    exit 2
fi

# A relative TEST_ARTIFACTS is relative to the directory the runner was
# started from, so resolve it before changing directory.
if [ -n "${TEST_ARTIFACTS:-}" ] && [ "${TEST_ARTIFACTS#/}" = "$TEST_ARTIFACTS" ]; then
    TEST_ARTIFACTS=$PWD/$TEST_ARTIFACTS
fi
ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT" || exit 2
BUILD=$(cd "$1" && pwd) || exit 2
FILTER=${2:-}

TIMEOUT=${TEST_TIMEOUT:-5}
PACE=${TEST_PACE:-0.05}
NASM=${NASM:-nasm}
NASMFLAGS=${NASMFLAGS:--f elf32 -g -F dwarf -w+all -w+error -I include/}
LD=${LD:-ld}
LDFLAGS=${LDFLAGS:--m elf_i386}
LIB_ARCHIVE=${LIB_ARCHIVE:-}
FEED=$ROOT/tests/feed.py

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
ARTIFACTS=${TEST_ARTIFACTS:-$BUILD/test-artifacts}
export WORK ARTIFACTS              # for wrapper scripts that cases run

passed=0
failed=0
failures=()
current_label=
current_bin=
current_build_error=

prog() {
    current_label=$1
    current_bin=$BUILD/$1
    current_build_error=
}

variant() {
    local label=$1 src=$2 def
    shift 2
    local out=$BUILD/test-variants/$label
    local defs=()
    for def in "$@"; do defs+=("-D$def"); done
    current_label=variant/$label
    current_bin=$out
    current_build_error=
    mkdir -p "$(dirname "$out")"
    rm -f "$out" "$out.o"
    # NASMFLAGS, LDFLAGS and LIB_ARCHIVE are intentionally word-split.
    # shellcheck disable=SC2086
    if ! $NASM $NASMFLAGS "${defs[@]}" -o "$out.o" "$src" >"$WORK/variant.log" 2>&1 ||
       ! $LD $LDFLAGS -o "$out" "$out.o" $LIB_ARCHIVE >>"$WORK/variant.log" 2>&1; then
        current_build_error=$(head -c 400 "$WORK/variant.log")
        rm -f "$out"
    fi
}

# True if the file contains a NUL byte: read -d '' succeeds only when it
# finds its NUL delimiter before end of file. A builtin, so no process spawns.
has_nul() {
    local _
    IFS= read -r -d '' _ <"$1"
}

show_bytes() {
    # Print at most 240 bytes of a file as od -c, indented.
    head -c 240 "$1" | od -An -c | sed 's/^/        /'
    [ "$(wc -c <"$1")" -gt 240 ] && echo "        ... ($(wc -c <"$1") bytes total)"
    return 0
}

record() {
    local id=$1 problems=$2 d=$3
    if [ -z "$problems" ]; then
        passed=$((passed + 1))
        echo "ok   $id"
        return
    fi
    failed=$((failed + 1))
    failures+=("$id")
    echo "FAIL $id"
    printf '%s' "$problems" | sed 's/^/     - /'
    if [ -n "$d" ] && [ -f "$d/out" ]; then
        if ! cmp -s "$d/exp_out" "$d/out"; then
            echo "     expected stdout:"; show_bytes "$d/exp_out"
            echo "     actual stdout:";   show_bytes "$d/out"
        fi
        if ! cmp -s "$d/exp_err" "$d/err"; then
            echo "     expected stderr:"; show_bytes "$d/exp_err"
            echo "     actual stderr:";   show_bytes "$d/err"
        fi
    fi
}

# Print why FILE cannot serve as a fixture (nothing if it can): it must be an
# existing regular file that this process can open for reading. Opening it is
# the test, so privileges that bypass permissions are taken into account.
fixture_error() {
    if [ ! -e "$1" ]; then
        echo "$2 missing: $1"
    elif [ ! -f "$1" ]; then
        echo "$2 is not a regular file: $1"
    elif ! { : <"$1"; } 2>/dev/null; then
        echo "$2 not readable: $1"
    fi
}

run_one() {
    local id=$1 mode=$2 d=$3 exp_rc=$4 rc problems=
    rm -f "$d/out" "$d/err" "$d/out.producer" "$d/out.perr"
    if [ -n "$current_build_error" ]; then
        record "$id" "variant failed to build: $current_build_error"$'\n' ""
        return
    fi
    if [ ! -x "$current_bin" ]; then
        record "$id" "program not built: $current_bin"$'\n' ""
        return
    fi
    # Each run is wrapped in a subshell with stderr discarded: GNU timeout
    # re-raises a child's fatal signal, and bash would otherwise print
    # "Segmentation fault" lines into the report. The status still shows it.
    case $mode in
    file)
        ( timeout -k 1 "$TIMEOUT" sh -c 'b=$1 i=$2 o=$3 e=$4; shift 4
            exec "$b" "$@" <"$i" >"$o" 2>"$e"' \
            sh "$current_bin" "$in_path" "$d/out" "$d/err" "${case_args[@]}" ) 2>/dev/null
        rc=$? ;;
    pipe|paced)
        # tests/feed.py exits 0 when all input was written or the program
        # closed its stdin first, and 3 if the input could not be read.
        ( timeout -k 1 "$TIMEOUT" sh -c 'b=$1 i=$2 o=$3 e=$4 f=$5 m=$6 p=$7; shift 7
            { python3 "$f" "$m" "$i" "$p" 2>"$o.perr"; s=$?
              [ "$s" -eq 0 ] || echo "$s" >"$o.producer"; } |
            "$b" "$@" >"$o" 2>"$e"' \
            sh "$current_bin" "$in_path" "$d/out" "$d/err" "$FEED" "$mode" "$PACE" \
            "${case_args[@]}" ) 2>/dev/null
        rc=$? ;;
    *)
        echo "unknown mode '$mode' in $id" >&2
        exit 2 ;;
    esac
    if [ -s "$d/out.producer" ]; then
        problems+="harness: input producer failed (status $(<"$d/out.producer")): $(head -c 200 "$d/out.perr")"$'\n'
    fi
    rm -f "$d/out.producer" "$d/out.perr"
    [ -f "$d/out" ] || : >"$d/out"
    [ -f "$d/err" ] || : >"$d/err"

    if [ "$rc" -eq 124 ] || { [ "$rc" -eq 137 ] && [ "$exp_rc" -ne 137 ]; }; then
        problems+="timed out after ${TIMEOUT}s"$'\n'
    elif [ "$rc" -gt 128 ] && [ "$rc" -ne "$exp_rc" ]; then
        problems+="terminated by signal SIG$(kill -l $((rc - 128)) 2>/dev/null) (status $rc)"$'\n'
    elif [ "$rc" -ne "$exp_rc" ]; then
        problems+="exit status $rc, expected $exp_rc"$'\n'
    fi
    if ! has_nul "$d/exp_out" && has_nul "$d/out"; then
        problems+="stdout contains unexpected NUL bytes"$'\n'
    fi
    if ! has_nul "$d/exp_err" && has_nul "$d/err"; then
        problems+="stderr contains unexpected NUL bytes"$'\n'
    fi
    cmp -s "$d/exp_out" "$d/out" || problems+="stdout differs"$'\n'
    cmp -s "$d/exp_err" "$d/err" || problems+="stderr differs"$'\n'
    record "$id" "$problems" "$d"
}

t() {
    local name=$1
    shift
    local in= gen= has_in=0 in_file= out= out_file= err= err_file= rc=0 modes= m
    case_args=()
    while [ $# -gt 0 ]; do
        case $1 in
        --in)     in=$2;    has_in=1; shift 2 ;;
        --in-gen) gen=$2;   has_in=1; shift 2 ;;
        --in-file) in_file=$2; has_in=1; shift 2 ;;
        --out)    out=$2;   shift 2 ;;
        --err)    err=$2;   shift 2 ;;
        --rc)     rc=$2;    shift 2 ;;
        --modes)  modes=$2; shift 2 ;;
        --arg)    case_args+=("$2"); shift 2 ;;
        --out-file) out_file=$2; shift 2 ;;
        --err-file) err_file=$2; shift 2 ;;
        *) echo "t $name: unknown argument '$1'" >&2; exit 2 ;;
        esac
    done
    local id=$current_label/$name
    if [ -n "$FILTER" ] && [[ $id != *"$FILTER"* ]]; then
        return
    fi
    local d=$WORK/case
    rm -rf "$d"
    mkdir -p "$d"
    in_path=$d/in
    local harness_error= st
    if [ -n "$in_file" ]; then
        in_path=$in_file
        harness_error=$(fixture_error "$in_file" "input fixture")
    elif [ -n "$gen" ]; then
        bash -c "$gen" >"$d/in"
        st=$?
        [ "$st" -eq 0 ] || harness_error="input generator failed (status $st): $gen"
    elif [ "$has_in" = 1 ]; then
        printf '%b' "$in" >"$d/in"
    else
        : >"$d/in"
    fi
    # Expected output: a file is copied only after it passed validation, so a
    # FIFO or other unusable fixture is never opened.
    local fx_err
    if [ -n "$out_file" ]; then
        fx_err=$(fixture_error "$out_file" "expected stdout file")
        if [ -z "$fx_err" ] && ! cp "$out_file" "$d/exp_out" 2>/dev/null; then
            fx_err="expected stdout file could not be copied: $out_file"
        fi
        [ -n "$harness_error" ] || harness_error=$fx_err
    else
        printf '%b' "$out" >"$d/exp_out"
    fi
    if [ -n "$err_file" ]; then
        fx_err=$(fixture_error "$err_file" "expected stderr file")
        if [ -z "$fx_err" ] && ! cp "$err_file" "$d/exp_err" 2>/dev/null; then
            fx_err="expected stderr file could not be copied: $err_file"
        fi
        [ -n "$harness_error" ] || harness_error=$fx_err
    else
        printf '%b' "$err" >"$d/exp_err"
    fi
    if [ -z "$modes" ]; then
        if [ "$has_in" = 1 ]; then modes="file pipe paced"; else modes=file; fi
    fi
    for m in $modes; do
        if [ -n "$harness_error" ]; then
            record "$id [$m]" "harness: $harness_error"$'\n' ""
        else
            run_one "$id [$m]" "$m" "$d" "$rc"
        fi
    done
}

case_args=()
for f in ${TEST_CASES:-tests/cases/*.sh}; do
    # shellcheck source=/dev/null
    . "$f"
done

echo
echo "$passed passed, $failed failed"
if [ "$failed" -gt 0 ]; then
    echo "failed:"
    printf '  %s\n' "${failures[@]}"
    exit 1
fi
exit 0
