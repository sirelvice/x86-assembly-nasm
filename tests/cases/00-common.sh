# Shared expectations. Exit statuses (documented in docs/build-and-test.md):
#   0 success, 1 invalid input or unrepresentable result,
#   2 arithmetic error (overflow, division by zero), 3 I/O error.
E_EOF='error: unexpected end of input\n'
E_LONG='error: input line too long\n'
E_NUM='error: invalid number\n'
E_RANGE='error: number out of range\n'
E_OP='error: invalid operator\n'
E_DIV0='error: division by zero\n'
E_OVF='error: arithmetic overflow\n'
E_DIGIT='error: result is not a single digit\n'
