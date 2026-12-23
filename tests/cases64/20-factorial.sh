# ---- functions/factorial: recursion, stack alignment, checked multiply ----
prog programs64/functions/factorial/main
t zero --arg 0 --out '0! = 1\n'
t one --arg 1 --out '1! = 1\n'
t five --arg 5 --out '5! = 120\n'
t twenty-is-largest --arg 20 --out '20! = 2432902008176640000\n'
t twenty-one-overflows --arg 21 --err "$E_OVF" --rc 2
t deepest-recursion --arg 1000 --err "$E_OVF" --rc 2
t above-limit --arg 1001 --err "$E_RANGE" --rc 1
t beyond-uint64 --arg 99999999999999999999999 --err "$E_RANGE" --rc 1
t negative --arg -1 --err "$E_NUM" --rc 1
t not-a-number --arg 12a --err "$E_NUM" --rc 1
t empty-argument --arg '' --err "$E_NUM" --rc 1
t no-argument --err 'usage: factorial N\n' --rc 1
t two-arguments --arg 1 --arg 2 --err 'usage: factorial N\n' --rc 1
