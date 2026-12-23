# Pass / Fail (x86 NASM)

Checks a score and prints:

- PASS if score >= 40
- FAIL otherwise

## What it teaches
- `cmp` and conditional jumps (`jl`, a signed comparison)
- Basic output using `sys_write`
- Exiting with `sys_exit`

## Build (WSL / Linux)

From the repository root, together with every other program:

```bash
make
build/programs/control-flow/pass-fail/main
```

Or standalone, from this directory (the scripts `build.sh` and `clean.sh` do
the same):

```bash
nasm -f elf32 main.asm -o main.o
ld -m elf_i386 -o main main.o
./main
```

## Notes
Change the default score in `main.asm` (`%define SCORE 55`), or override it
when assembling:

```bash
nasm -f elf32 -DSCORE=39 main.asm -o main.o && ld -m elf_i386 -o main main.o && ./main
```
