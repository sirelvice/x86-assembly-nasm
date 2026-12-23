# Both interactive calculators share one interface and one set of cases.
P1='Enter first number: '
P2='Enter second number: '
PO='Enter operator (+ - * /): '
ALL="$P1$P2$PO"

calculator_cases() {
    t add           --in '7\n3\n+\n'   --out "${ALL}Result = 10\n"
    t sub           --in '7\n3\n-\n'   --out "${ALL}Result = 4\n"
    t sub-negative  --in '3\n7\n-\n'   --out "${ALL}Result = -4\n"
    t mul           --in '7\n3\n*\n'   --out "${ALL}Result = 21\n"
    t div           --in '20\n4\n/\n'  --out "${ALL}Result = 5\n"
    t div-truncates --in '-7\n2\n/\n'  --out "${ALL}Result = -3\n"
    t negative-operands --in '-5\n3\n+\n' --out "${ALL}Result = -2\n"
    t plus-sign     --in '+5\n3\n+\n'  --out "${ALL}Result = 8\n"
    t add-to-int-max --in '2147483646\n1\n+\n' --out "${ALL}Result = 2147483647\n"
    t sub-to-int-min --in '-2147483647\n1\n-\n' --out "${ALL}Result = -2147483648\n"
    t mul-to-int-min --in '-1073741824\n2\n*\n' --out "${ALL}Result = -2147483648\n"
    t mul-large-ok  --in '-46341\n46340\n*\n' --out "${ALL}Result = -2147441940\n"
    t int-min-div-1 --in '-2147483648\n1\n/\n' --out "${ALL}Result = -2147483648\n"

    t add-overflow  --in '2147483647\n1\n+\n'  --out "$ALL" --err "$E_OVF" --rc 2
    t sub-overflow  --in '-2147483648\n1\n-\n' --out "$ALL" --err "$E_OVF" --rc 2
    t mul-overflow  --in '65536\n65536\n*\n'   --out "$ALL" --err "$E_OVF" --rc 2
    t div-int-min-by-minus-one --in '-2147483648\n-1\n/\n' --out "$ALL" --err "$E_OVF" --rc 2
    t div-by-zero   --in '5\n0\n/\n'   --out "$ALL" --err "$E_DIV0" --rc 2
    t zero-by-zero  --in '0\n0\n/\n'   --out "$ALL" --err "$E_DIV0" --rc 2

    t invalid-operator --in '7\n3\n%\n'  --out "$ALL" --err "$E_OP" --rc 1
    t operator-extra-chars --in '7\n3\n++\n' --out "$ALL" --err "$E_OP" --rc 1
    t empty-operator --in '7\n3\n\n'    --out "$ALL" --err "$E_OP" --rc 1
    t invalid-first --in '1x\n2\n+\n'   --out "$P1" --err "$E_NUM" --rc 1
    t invalid-second --in '1\n2y\n+\n'  --out "$P1$P2" --err "$E_NUM" --rc 1
    t empty-first   --in '\n2\n+\n'     --out "$P1" --err "$E_NUM" --rc 1
    t first-out-of-range --in '2147483648\n1\n+\n' --out "$P1" --err "$E_RANGE" --rc 1
    t wraparound-rejected --in '4294967295\n1\n+\n' --out "$P1" --err "$E_RANGE" --rc 1
    t eighteen-digits --in '123456789012345678\n1\n+\n' --out "$P1" --err "$E_RANGE" --rc 1
    t too-long-first --in-gen 'printf "%040d\n1\n+\n" 1' --out "$P1" --err "$E_LONG" --rc 1
    t too-long-5000 --in-gen 'printf "%05000d\n1\n+\n" 1' --out "$P1" --err "$E_LONG" --rc 1
    t embedded-nul  --in '1\0002\n1\n+\n' --out "$P1" --err "$E_NUM" --rc 1 --modes 'file pipe'

    t empty-input   --in ''             --out "$P1" --err "$E_EOF" --rc 1
    t eof-after-first --in '7\n'        --out "$P1$P2" --err "$E_EOF" --rc 1
    t eof-before-operator --in '7\n3\n' --out "$ALL" --err "$E_EOF" --rc 1
    t no-final-newline --in '7\n3\n+'   --out "${ALL}Result = 10\n"
    t crlf          --in '7\r\n3\r\n+\r\n' --out "${ALL}Result = 10\n"
}

prog programs/calculator/main
calculator_cases
prog programs/calculator/interactive/main
calculator_cases

# ---- fixed-operands: operands and operator assembled in (H3, H5) ----
FX=programs/calculator/fixed-operands/main.asm
prog programs/calculator/fixed-operands/main
t default-20-plus-4 --out 'Result = 24\n'

variant fixed-sub-negative $FX A_VALUE=4 B_VALUE=20 "OP_VALUE='-'"
t sub-negative --out 'Result = -16\n'
variant fixed-div $FX A_VALUE=-20 B_VALUE=4 "OP_VALUE='/'"
t div-negative --out 'Result = -5\n'
variant fixed-mul-overflow $FX A_VALUE=65536 B_VALUE=65536 "OP_VALUE='*'"
t mul-overflow --err "$E_OVF" --rc 2
variant fixed-div-zero $FX A_VALUE=20 B_VALUE=0 "OP_VALUE='/'"
t div-by-zero --err "$E_DIV0" --rc 2
variant fixed-min-neg1 $FX A_VALUE=-2147483648 B_VALUE=-1 "OP_VALUE='/'"
t int-min-by-minus-one --err "$E_OVF" --rc 2
variant fixed-bad-op $FX A_VALUE=1 B_VALUE=2 "OP_VALUE='%'"
t invalid-operator --err "$E_OP" --rc 1
