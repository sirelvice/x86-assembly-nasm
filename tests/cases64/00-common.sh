# Shared expectations and fixture files for the x86-64 program tests.
# Exit statuses: 0 success, 1 invalid input or usage, 2 arithmetic error,
# 3 I/O error.
E_NUM='error: invalid number\n'
E_RANGE='error: number out of range\n'
E_LONG='error: input line too long\n'
E_OVF='error: arithmetic overflow\n'

FIX=$WORK/fixtures
mkdir -p "$FIX"
: >"$FIX/empty"
printf 'a\nb\n' >"$FIX/two-lines"
printf 'no newline' >"$FIX/no-newline"
printf '\0\001\377\n\0' >"$FIX/binary"
seq 1 40000 >"$FIX/big"                 # 228894 bytes: several read blocks
mkdir -p "$FIX/dir"
printf 'secret\n' >"$FIX/unreadable"
chmod 000 "$FIX/unreadable"
