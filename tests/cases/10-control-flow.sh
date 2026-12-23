# ---- pass-fail: PASS if score >= 40 (signed) ----
prog programs/control-flow/pass-fail/main
t default-55 --out 'PASS\n'

variant pass-fail-40 programs/control-flow/pass-fail/main.asm SCORE=40
t boundary-pass --out 'PASS\n'
variant pass-fail-39 programs/control-flow/pass-fail/main.asm SCORE=39
t boundary-fail --out 'FAIL\n'
variant pass-fail-neg programs/control-flow/pass-fail/main.asm SCORE=-5
t negative-is-signed --out 'FAIL\n'

# ---- compare-integers: EQUAL, or which is larger plus the difference (M1) ----
prog programs/control-flow/compare-integers/main
t default-12-20 --out 'B is larger\nDifference = 8\n'

variant compare-a-larger programs/control-flow/compare-integers/main.asm A_VALUE=20 B_VALUE=12
t a-larger --out 'A is larger\nDifference = 8\n'
variant compare-equal programs/control-flow/compare-integers/main.asm A_VALUE=7 B_VALUE=7
t equal --out 'EQUAL\n'
variant compare-negatives programs/control-flow/compare-integers/main.asm A_VALUE=-5 B_VALUE=-3
t negatives --out 'B is larger\nDifference = 2\n'
variant compare-extremes programs/control-flow/compare-integers/main.asm A_VALUE=2147483647 B_VALUE=-2147483648
t extremes-unsigned-difference --out 'A is larger\nDifference = 4294967295\n'

# ---- loop-1-10: output must come from a real loop (M1) ----
prog programs/control-flow/loop-1-10/main
t default --out '1\n2\n3\n4\n5\n6\n7\n8\n9\n10\n'

variant loop-last-3 programs/control-flow/loop-1-10/main.asm LAST=3
t last-3 --out '1\n2\n3\n'
variant loop-last-0 programs/control-flow/loop-1-10/main.asm LAST=0
t last-0-prints-nothing --out ''
variant loop-last-12 programs/control-flow/loop-1-10/main.asm LAST=12
t last-12 --out '1\n2\n3\n4\n5\n6\n7\n8\n9\n10\n11\n12\n'
