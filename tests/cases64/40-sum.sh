# ---- input/sum: buffered line input, 64-bit parsing and checked addition ----
prog programs64/input/sum/main
t three-numbers --in '5\n-7\n12\n' --out 'count = 3\nsum = 10\n'
t crlf-lines --in '1\r\n2\r\n' --out 'count = 2\nsum = 3\n'
t no-final-newline --in '40\n2' --out 'count = 2\nsum = 42\n'
t empty-input --in '' --out 'count = 0\nsum = 0\n'
t beyond-32-bits --in '4294967296\n4294967296\n' --out 'count = 2\nsum = 8589934592\n'
t int64-max --in '9223372036854775807\n' --out 'count = 1\nsum = 9223372036854775807\n'
t int64-min --in '-9223372036854775808\n' --out 'count = 1\nsum = -9223372036854775808\n'
t overflow --in '9223372036854775807\n1\n' --err "$E_OVF" --rc 2
t negative-overflow --in '-9223372036854775808\n-1\n' --err "$E_OVF" --rc 2
t out-of-range --in '9223372036854775808\n' --err "$E_RANGE" --rc 1
t invalid --in '1\nx\n' --err "$E_NUM" --rc 1
t empty-line --in '1\n\n2\n' --err "$E_NUM" --rc 1
t thirty-two-bytes --in '00000000000000000000000000000042\n' --out 'count = 1\nsum = 42\n'
t thirty-three-bytes --in '000000000000000000000000000000042\n' --err "$E_LONG" --rc 1
t many-lines --in-gen 'seq 1 5000' --modes 'file pipe' --out 'count = 5000\nsum = 12502500\n'
