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
# Runtime check (/proc/PID/maps), where possible: the program is started with
# stdin connected to an open FIFO, so a program that reads stdin blocks and its
# live mappings can be sampled. No mapping may be both writable and executable,
# and [stack] must not be executable. A program that exits normally before
# sampling (it never reads stdin), or whose mappings cannot be read, is
# reported as "not sampled": no runtime check was made, and that is not a
# failure. A program that cannot be executed (status 126 or 127) or is killed
# by a signal before sampling fails.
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
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

# Print the flags column of matching program headers, e.g. "RW" or "RWE".
# readelf -lW prints flags as separate letters ("R E"), so join the fields
# between MemSiz (field 6) and Align (last field).
segment_flags() {
    awk -v type="$2" '$1 == type { f = ""; for (i = 7; i < NF; i++) f = f $i; print f }' "$1"
}

runtime_check() {
    local bin=$1 pid fifo=$WORK/stdin
    rm -f "$fifo"
    mkfifo "$fifo"
    exec 3<>"$fifo"              # read-write open: never blocks
    # The child must not inherit fd 3, or it would hold a write end itself
    # and never see EOF.
    "$bin" <"$fifo" >/dev/null 2>&1 3>&- &
    pid=$!
    sleep 0.3
    local maps= running=0 status
    if [ "$(readlink "/proc/$pid/exe" 2>/dev/null)" = "$(readlink -f "$bin")" ]; then
        running=1
        maps=$(cat "/proc/$pid/maps" 2>/dev/null)
    fi
    exec 3>&-                    # EOF for the program
    wait "$pid" 2>/dev/null
    status=$?
    if [ "$running" = 0 ]; then
        # It ended before it could be sampled. Tell a normal exit from a
        # failure to start or a crash; only the first is not a failure.
        case $status in
        126|127)
            echo "     runtime: FAIL could not be executed (status $status)"
            return 1 ;;
        esac
        if [ "$status" -gt 128 ]; then
            echo "     runtime: FAIL killed by signal $((status - 128)) before sampling"
            return 1
        fi
        echo "     runtime: not sampled (exited with status $status before sampling; mappings not checked)"
        unsampled=$((unsampled + 1))
        return 0
    fi
    if [ -z "$maps" ]; then
        echo "     runtime: not sampled (running, but /proc/$pid/maps was not readable; mappings not checked)"
        unsampled=$((unsampled + 1))
        return 0
    fi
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
