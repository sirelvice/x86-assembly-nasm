#!/usr/bin/env bash
# Run the libasm32 unit test programs built from tests/lib/test_*.asm.
#
# usage: tests/run-lib.sh TEST_BINARY...
#
# Each binary prints "ok - ..." or "not ok - ..." per check and exits 0 only
# if every check passed. A binary that is killed by a signal (for example
# SIGSEGV from a guard page), times out or prints a "not ok" line fails.
# Stdin is /dev/null, which the I/O checks rely on.
set -u

TIMEOUT=${TEST_TIMEOUT:-10}

if [ "$#" -eq 0 ]; then
    echo "usage: $0 TEST_BINARY..." >&2
    exit 2
fi

out=$(mktemp)
trap 'rm -f "$out"' EXIT

failed=0
for bin in "$@"; do
    name=${bin##*/}
    # The subshell keeps bash's own "Segmentation fault" notice off stderr;
    # the trailing `exit` stops bash from exec'ing timeout in its place.
    ( timeout "$TIMEOUT" "$bin" </dev/null >"$out" 2>&1; exit $? ) 2>/dev/null
    rc=$?
    passed=$(grep -c '^ok - ' "$out")
    bad=$(grep -c '^not ok - ' "$out")
    if [ "$rc" -eq 0 ] && [ "$bad" -eq 0 ] && [ "$passed" -gt 0 ]; then
        echo "PASS $name ($passed checks)"
        continue
    fi
    failed=$((failed + 1))
    if [ "$rc" -eq 124 ]; then
        reason="timed out after ${TIMEOUT}s"
    elif [ "$rc" -gt 128 ]; then
        reason="killed by signal $((rc - 128))"
    else
        reason="exit status $rc"
    fi
    echo "FAIL $name ($reason; $passed passed, $bad failed)"
    grep -v '^ok - ' "$out" | sed 's/^/     /'
done

echo
if [ "$failed" -ne 0 ]; then
    echo "$failed of $# library test programs failed"
    exit 1
fi
echo "all $# library test programs passed"
