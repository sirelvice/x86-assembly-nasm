# ---- echo: print back one line of input (C4, M2, M3, M4) ----
prog programs/input/echo/main
P='Enter text: '
t simple         --in 'hello\n'      --out "${P}hello\n"
t empty-line     --in '\n'           --out "${P}\n"
t no-newline-eof --in 'abc'          --out "${P}abc\n"
t crlf           --in 'hi\r\n'       --out "${P}hi\n"
t lone-cr-kept   --in 'a\rb\n'       --out "${P}a\rb\n"
t first-line-only --in 'one\ntwo\n'  --out "${P}one\n"
t empty-input    --in ''             --out "$P" --err "$E_EOF" --rc 1
t exactly-64     --in-gen 'printf "a%.0s" {1..64}; echo' \
                 --out "${P}$(printf 'a%.0s' {1..64})\n"
t exactly-64-crlf --in-gen 'printf "a%.0s" {1..64}; printf "\r\n"' \
                 --out "${P}$(printf 'a%.0s' {1..64})\n"
t too-long-65    --in-gen 'printf "a%.0s" {1..65}; echo' --out "$P" --err "$E_LONG" --rc 1
t too-long-5000  --in-gen 'printf "%05000d\n" 0' --out "$P" --err "$E_LONG" --rc 1
t embedded-nul   --in 'a\0000b\n'    --out "${P}a\0000b\n" --modes 'file pipe'

# ---- parse-int: checked signed 32-bit parsing (C3, C4, H1, H2) ----
prog programs/input/parse-int/main
P='Enter a number: '
t simple       --in '42\n'           --out "${P}Parsed = 42\n"
t zero         --in '0\n'            --out "${P}Parsed = 0\n"
t leading-zeros --in '007\n'         --out "${P}Parsed = 7\n"
t negative     --in '-5\n'           --out "${P}Parsed = -5\n"
t plus-sign    --in '+7\n'           --out "${P}Parsed = 7\n"
t int-max      --in '2147483647\n'   --out "${P}Parsed = 2147483647\n"
t int-min      --in '-2147483648\n'  --out "${P}Parsed = -2147483648\n"
t int-max-plus-1 --in '2147483648\n' --out "$P" --err "$E_RANGE" --rc 1
t int-min-minus-1 --in '-2147483649\n' --out "$P" --err "$E_RANGE" --rc 1
t uint-max     --in '4294967295\n'   --out "$P" --err "$E_RANGE" --rc 1
t uint-max-plus-1 --in '4294967296\n' --out "$P" --err "$E_RANGE" --rc 1
t eleven-digits --in '99999999999\n' --out "$P" --err "$E_RANGE" --rc 1
t trailing-letter --in '12a\n'       --out "$P" --err "$E_NUM" --rc 1
t leading-space --in ' 5\n'          --out "$P" --err "$E_NUM" --rc 1
t sign-only    --in '-\n'            --out "$P" --err "$E_NUM" --rc 1
t double-sign  --in '--5\n'          --out "$P" --err "$E_NUM" --rc 1
t empty-line   --in '\n'             --out "$P" --err "$E_NUM" --rc 1
t embedded-nul --in '1\0002\n'       --out "$P" --err "$E_NUM" --rc 1 --modes 'file pipe'
t empty-input  --in ''               --out "$P" --err "$E_EOF" --rc 1
t no-newline-eof --in '42'           --out "${P}Parsed = 42\n"
t crlf         --in '42\r\n'         --out "${P}Parsed = 42\n"
t too-long     --in-gen 'printf "%040d\n" 1' --out "$P" --err "$E_LONG" --rc 1
t too-long-5000 --in-gen 'printf "%05000d\n" 1' --out "$P" --err "$E_LONG" --rc 1
