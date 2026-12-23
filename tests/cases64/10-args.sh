# ---- args: argc and argv from the initial stack ----
prog programs64/args/main
t no-arguments --out 'argc = 1\n'
t three-arguments --arg one --arg 'two words' --arg '' \
  --out 'argc = 4\nargv[1] = one\nargv[2] = two words\nargv[3] = \n'
t special-characters --arg '-x' --arg '*' --arg 'tab\there' \
  --out 'argc = 4\nargv[1] = -x\nargv[2] = *\nargv[3] = tab\\there\n'
