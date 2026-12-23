#!/usr/bin/env bash
# ELF property checks for built programs.
#
# Usage: tests/elfcheck.sh [--arch i386|x86_64] BINARY... [--arch ... BINARY...]
#
# --arch sets the expected architecture for the binaries after it (default
# i386).
#
# Static checks (readelf), for every binary:
#   - the class and machine of its architecture: ELF32 and Intel 80386, or
#     ELF64 and Advanced Micro Devices X86-64; and type EXEC
#   - statically linked: no PT_INTERP or PT_DYNAMIC header, so no C library
#     or dynamic loader is involved
#   - a PT_GNU_STACK header is present and is not executable
#   - no PT_LOAD segment is both writable and executable
#
# Runtime check (/proc/PID/maps), where possible: tests/runtime_sample.py
# starts the program with stdin connected to an open pipe, so a program that
# reads stdin blocks and its live mappings can be sampled. No mapping may be both writable and executable,
# and [stack] must not be executable. A program that exits normally before
# sampling (it never reads stdin), or whose mappings cannot be read, is
# reported as "not sampled", whatever its exit status: no runtime check was
# made, and that is not a failure. A program that cannot be executed (execve
# fails) or is terminated by a signal before sampling fails. The sampler uses
# the actual termination information, not shell exit statuses.
#
# These checks cover memory-permission hygiene only. They are not a
# comprehensive security assessment.

set -u

if [ $# -lt 1 ]; then
    echo "usage: $0 [--arch i386|x86_64] BINARY..." >&2
    exit 2
fi

export LC_ALL=C
failed=0
sampled=0
unsampled=0
HERE=$(cd "$(dirname "$0")" && pwd)
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

# Print the flags column of matching program headers, e.g. "RW" or "RWE".
# readelf -lW prints flags as separate letters ("R E"), so join the fields
# between MemSiz (field 6) and Align (last field).
segment_flags() {
    awk -v type="$2" '$1 == type { f = ""; for (i = 7; i < NF; i++) f = f $i; print f }' "$1"
}

runtime_check() {
    local bin=$1 state rest maps
    # The helper reports how the process actually ended (normal exit, signal,
    # failed execve) instead of a shell status, which cannot tell exit(141)
    # from SIGPIPE or exit(127) from a missing file.
    python3 "$HERE/runtime_sample.py" "$bin" >"$WORK/sample" 2>&1
    read -r state rest <"$WORK/sample"
    case $state in
    exec-failed)
        echo "     runtime: FAIL could not be executed ($rest)"
        return 1 ;;
    signal)
        echo "     runtime: FAIL terminated by signal $rest before sampling"
        return 1 ;;
    exited)
        echo "     runtime: not sampled (exited normally with status $rest before sampling; mappings not checked)"
        unsampled=$((unsampled + 1))
        return 0 ;;
    running-unreadable)
        echo "     runtime: not sampled (running, but its /proc maps were not readable; mappings not checked)"
        unsampled=$((unsampled + 1))
        return 0 ;;
    running) ;;
    *)
        echo "     runtime: FAIL sampler error: $(head -c 200 "$WORK/sample")"
        return 1 ;;
    esac
    maps=$(tail -n +2 "$WORK/sample")
    sampled=$((sampled + 1))
    local wx stack
    wx=$(printf '%s\n' "$maps" | awk '$2 ~ /w/ && $2 ~ /x/')
    stack=$(printf '%s\n' "$maps" | awk '$6 == "[stack]" { print $2 }')
    if [ -n "$wx" ]; then
        echo "     runtime: FAIL writable+executable mappings:"
        printf '%s\n' "$wx" | sed 's/^/       /'
        return 1
    fi
    case $stack in
    *x*) echo "     runtime: FAIL [stack] is executable ($stack)"; return 1 ;;
    esac
    echo "     runtime: ok ($(printf '%s\n' "$maps" | wc -l) mappings, none W+X, [stack] $stack)"
}

arch=i386
checked=0
for bin in "$@"; do
    case $bin in
    --arch) arch_next=1; continue ;;
    esac
    if [ "${arch_next:-0}" = 1 ]; then
        arch_next=0
        case $bin in
        i386)   arch=i386 ;;
        x86_64) arch=x86_64 ;;
        *) echo "unknown architecture '$bin'" >&2; exit 2 ;;
        esac
        continue
    fi
    case $arch in
    i386)   want_class=ELF32; want_machine='Intel 80386' ;;
    x86_64) want_class=ELF64; want_machine='Advanced Micro Devices X86-64' ;;
    esac
    checked=$((checked + 1))
    problems=()
    if ! readelf -hW "$bin" >"$WORK/h" 2>&1 || ! readelf -lW "$bin" >"$WORK/l" 2>&1; then
        echo "FAIL $bin: not a readable ELF file"
        failed=$((failed + 1))
        continue
    fi
    grep -Eq "^ *Class: +$want_class\$" "$WORK/h" || problems+=("class is not $want_class")
    grep -Eq "^ *Machine: +$want_machine\$" "$WORK/h" || problems+=("machine is not $want_machine")
    grep -Eq '^ *Type: +EXEC ' "$WORK/h" || problems+=("type is not EXEC")

    if grep -Eq '^ *(INTERP|DYNAMIC) ' "$WORK/l"; then
        problems+=("dynamically linked (PT_INTERP or PT_DYNAMIC present)")
    fi

    stack_flags=$(segment_flags "$WORK/l" GNU_STACK)
    if [ -z "$stack_flags" ]; then
        problems+=("no PT_GNU_STACK header (kernel may make stack and data executable)")
    elif [[ $stack_flags == *E* ]]; then
        problems+=("PT_GNU_STACK is executable ($stack_flags)")
    fi
    while read -r flags; do
        if [[ $flags == *W* && $flags == *E* ]]; then
            problems+=("PT_LOAD segment is writable and executable ($flags)")
        fi
    done < <(segment_flags "$WORK/l" LOAD)

    if [ ${#problems[@]} -eq 0 ]; then
        echo "ok   $bin ($want_class; GNU_STACK $stack_flags; LOAD $(segment_flags "$WORK/l" LOAD | tr '\n' ' '))"
    else
        echo "FAIL $bin"
        printf '     - %s\n' "${problems[@]}"
        failed=$((failed + 1))
    fi
    runtime_check "$bin" || failed=$((failed + 1))
done

echo
echo "$checked binaries checked, $sampled sampled at runtime, $unsampled not sampled, $failed failed"
[ "$failed" -eq 0 ]
