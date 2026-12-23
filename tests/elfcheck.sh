#!/usr/bin/env bash
# ELF property checks for built programs.
#
# Usage: tests/elfcheck.sh BINARY...
#
# Static checks (readelf), for every binary:
#   - ELF32, machine Intel 80386, type EXEC
#   - a PT_GNU_STACK header is present and is not executable
#   - no PT_LOAD segment is both writable and executable
#
# Runtime check (/proc/PID/maps), where possible: the program is started with
# stdin connected to an open FIFO, so a program that reads stdin blocks and its
# live mappings can be sampled. No mapping may be both writable and executable,
# and [stack] must not be executable. Programs that exit before sampling (they
# never read stdin) are reported as "not sampled"; that is not a failure.
#
# These checks cover memory-permission hygiene only. They are not a
# comprehensive security assessment.

set -u

if [ $# -lt 1 ]; then
    echo "usage: $0 BINARY..." >&2
    exit 2
fi

export LC_ALL=C
failed=0
sampled=0
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

# Print the flags column of matching program headers, e.g. "RW" or "RWE".
# readelf -lW prints flags as separate letters ("R E"), so join the fields
# between MemSiz (field 6) and Align (last field).
segment_flags() {
    awk -v type="$2" '$1 == type { f = ""; for (i = 7; i < NF; i++) f = f $i; print f }' "$1"
}

runtime_check() {
    local bin=$1 pid maps fifo=$WORK/stdin
    rm -f "$fifo"
    mkfifo "$fifo"
    exec 3<>"$fifo"              # read-write open: never blocks
    # The child must not inherit fd 3, or it would hold a write end itself
    # and never see EOF.
    "$bin" <"$fifo" >/dev/null 2>&1 3>&- &
    pid=$!
    sleep 0.3
    maps=
    if [ "$(readlink "/proc/$pid/exe" 2>/dev/null)" = "$(readlink -f "$bin")" ]; then
        maps=$(cat "/proc/$pid/maps" 2>/dev/null)
    fi
    exec 3>&-                    # EOF for the program
    wait "$pid" 2>/dev/null
    if [ -z "$maps" ]; then
        echo "     runtime: not sampled (exited before sampling)"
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

for bin in "$@"; do
    problems=()
    if ! readelf -hW "$bin" >"$WORK/h" 2>&1 || ! readelf -lW "$bin" >"$WORK/l" 2>&1; then
        echo "FAIL $bin: not a readable ELF file"
        failed=$((failed + 1))
        continue
    fi
    grep -Eq '^ *Class: +ELF32$' "$WORK/h" || problems+=("class is not ELF32")
    grep -Eq '^ *Machine: +Intel 80386$' "$WORK/h" || problems+=("machine is not Intel 80386")
    grep -Eq '^ *Type: +EXEC ' "$WORK/h" || problems+=("type is not EXEC")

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
        echo "ok   $bin (GNU_STACK $stack_flags; LOAD $(segment_flags "$WORK/l" LOAD | tr '\n' ' '))"
    else
        echo "FAIL $bin"
        printf '     - %s\n' "${problems[@]}"
        failed=$((failed + 1))
    fi
    runtime_check "$bin" || failed=$((failed + 1))
done

echo
echo "$# binaries checked, $sampled sampled at runtime, $failed failed"
[ "$failed" -eq 0 ]
