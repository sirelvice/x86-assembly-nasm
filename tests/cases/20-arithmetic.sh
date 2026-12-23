# ---- expression: A = B + C - (E * D), printed from the computed value (M1) ----
EXPR=programs/arithmetic/expression/main.asm
prog programs/arithmetic/expression/main
t default --out 'Result = 0\n'

variant expr-positive $EXPR B_VALUE=10 C_VALUE=7 D_VALUE=2 E_VALUE=4
t computed-positive --out 'Result = 9\n'
variant expr-negative $EXPR B_VALUE=1 C_VALUE=1 D_VALUE=3 E_VALUE=3
t computed-negative --out 'Result = -7\n'
variant expr-add-overflow $EXPR B_VALUE=2147483647 C_VALUE=1 D_VALUE=0 E_VALUE=0
t add-overflow --err "$E_OVF" --rc 2
variant expr-mul-overflow $EXPR B_VALUE=0 C_VALUE=0 D_VALUE=65536 E_VALUE=65536
t mul-overflow --err "$E_OVF" --rc 2
variant expr-sub-overflow $EXPR B_VALUE=-2147483648 C_VALUE=0 D_VALUE=1 E_VALUE=1
t sub-overflow --err "$E_OVF" --rc 2
variant expr-int-min $EXPR B_VALUE=-2147483647 C_VALUE=0 D_VALUE=1 E_VALUE=1
t int-min-result --out 'Result = -2147483648\n'

# ---- division/main: single-digit quotient example (M5) ----
DIV=programs/functions/division/main.asm
prog programs/functions/division/main
t default-20-4 --out 'Result = 5\n'

variant div1-9 $DIV A_VALUE=9 B_VALUE=1
t nine --out 'Result = 9\n'
variant div1-zero-dividend $DIV A_VALUE=0 B_VALUE=5
t zero-dividend --out 'Result = 0\n'
variant div1-two-digits $DIV A_VALUE=100 B_VALUE=2
t two-digit-quotient-rejected --err "$E_DIGIT" --rc 1
variant div1-negative $DIV A_VALUE=-8 B_VALUE=2
t negative-quotient-rejected --err "$E_DIGIT" --rc 1
variant div1-by-zero $DIV A_VALUE=20 B_VALUE=0
t divide-by-zero --err "$E_DIV0" --rc 2
variant div1-min-neg1 $DIV A_VALUE=-2147483648 B_VALUE=-1
t int-min-by-minus-one --err "$E_OVF" --rc 2

# ---- division/multi_digit: signed multi-digit quotient (H5) ----
MD=programs/functions/division/multi_digit.asm
prog programs/functions/division/multi_digit
t default-123-1 --out 'Result = 123\n'

variant md-int-min $MD A_VALUE=-2147483648 B_VALUE=1
t int-min --out 'Result = -2147483648\n'
variant md-int-max $MD A_VALUE=2147483647 B_VALUE=1
t int-max --out 'Result = 2147483647\n'
variant md-neg-dividend $MD A_VALUE=-7 B_VALUE=2
t truncates-toward-zero-neg-dividend --out 'Result = -3\n'
variant md-neg-divisor $MD A_VALUE=7 B_VALUE=-2
t truncates-toward-zero-neg-divisor --out 'Result = -3\n'
variant md-zero $MD A_VALUE=0 B_VALUE=9
t zero --out 'Result = 0\n'
variant md-by-zero $MD A_VALUE=1 B_VALUE=0
t divide-by-zero --err "$E_DIV0" --rc 2
variant md-min-neg1 $MD A_VALUE=-2147483648 B_VALUE=-1
t int-min-by-minus-one --err "$E_OVF" --rc 2

# ---- functions/call-ret: cdecl calls into the library and a local function ----
CALLRET=programs/functions/call-ret/main.asm
prog programs/functions/call-ret/main
t default --out 'strlen("call and ret") = 12\nsum = 56\n'

variant callret-single $CALLRET 'VALUES=-2147483648'
t single-int-min --out 'strlen("call and ret") = 12\nsum = -2147483648\n'
variant callret-max $CALLRET 'VALUES=2147483646,1'
t reaches-int-max --out 'strlen("call and ret") = 12\nsum = 2147483647\n'
variant callret-overflow $CALLRET 'VALUES=2147483647,1'
t overflow --out 'strlen("call and ret") = 12\n' --err "$E_OVF" --rc 2
variant callret-underflow $CALLRET 'VALUES=-2147483648,5,-6'
t negative-overflow --out 'strlen("call and ret") = 12\n' --err "$E_OVF" --rc 2
