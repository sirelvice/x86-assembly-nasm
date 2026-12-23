# Checks of the test infrastructure itself (run by `make tooltest`): input
# fixture validation in tests/run.sh (P6C-001) and the runtime sampler of
# tests/elfcheck.sh (P6C-003). Each case runs the real script on prepared
# inputs and compares what it reports.

H_FIX=$WORK/harness
mkdir -p "$H_FIX/dir"

# ---- tests/run.sh: unusable input fixtures are harness failures in every
# mode, an empty fixture is legitimate, and a failing generator fails.
: >"$H_FIX/empty"
: >"$H_FIX/locked"
chmod 000 "$H_FIX/locked"
# Privileged users (root, CAP_DAC_OVERRIDE) can open the file regardless of
# its mode; then it is readable and the case must run normally.
if { : <"$H_FIX/locked"; } 2>/dev/null; then
    LOCKED_RESULT=ok
else
    LOCKED_RESULT=FAIL
fi
cat >"$H_FIX/fixture-cases.sh" <<CASES
current_label=h current_bin=/bin/cat current_build_error=
t missing    --in-file "$H_FIX/does-not-exist"
t unreadable --in-file "$H_FIX/locked"
t directory  --in-file "$H_FIX/dir"
t generator  --in-gen 'exit 3'
t empty      --in-file "$H_FIX/empty"
t no-expected --in 'x\\n' --out-file "$H_FIX/does-not-exist"
CASES
cat >"$H_FIX/fixture-check" <<WRAP
#!/bin/sh
TEST_CASES="$H_FIX/fixture-cases.sh" "$PWD/tests/run.sh" "$BUILD" >"$H_FIX/fixture-log" 2>&1
echo "runner status \$?"
grep -E '^(ok|FAIL) ' "$H_FIX/fixture-log"
grep -c 'harness: input fixture missing' "$H_FIX/fixture-log"
WRAP
chmod +x "$H_FIX/fixture-check"
H_EXP="runner status 1\n"
for m in file pipe paced; do H_EXP+="FAIL h/missing [$m]\n"; done
for m in file pipe paced; do H_EXP+="$LOCKED_RESULT h/unreadable [$m]\n"; done
for m in file pipe paced; do H_EXP+="FAIL h/directory [$m]\n"; done
for m in file pipe paced; do H_EXP+="FAIL h/generator [$m]\n"; done
for m in file pipe paced; do H_EXP+="ok   h/empty [$m]\n"; done
for m in file pipe paced; do H_EXP+="FAIL h/no-expected [$m]\n"; done
H_EXP+="3\n"
current_label=harness/run current_bin=$H_FIX/fixture-check current_build_error=
t unusable-fixtures-fail --out "$H_EXP"

# A producer that fails during a pipe or paced run, after the fixture was
# validated, is also reported. A cat that exits with status 5 stands in for
# one that fails to read.
mkdir -p "$H_FIX/failing-cat"
printf '#!/bin/sh\nexit 5\n' >"$H_FIX/failing-cat/cat"
chmod +x "$H_FIX/failing-cat/cat"
cat >"$H_FIX/producer-cases.sh" <<CASES
current_label=p current_bin=/bin/true current_build_error=
t producer --in-file "$H_FIX/empty" --modes 'pipe paced'
CASES
cat >"$H_FIX/producer-check" <<WRAP
#!/bin/sh
PATH="$H_FIX/failing-cat:\$PATH" TEST_CASES="$H_FIX/producer-cases.sh" \
    "$PWD/tests/run.sh" "$BUILD" >"$H_FIX/producer-log" 2>&1
echo "runner status \$?"
grep -E '^(ok|FAIL) |producer failed' "$H_FIX/producer-log"
WRAP
chmod +x "$H_FIX/producer-check"
current_label=harness/run current_bin=$H_FIX/producer-check current_build_error=
t producer-failure-fails --out 'runner status 1\nFAIL p/producer [pipe]\n     - harness: input producer failed (status 5)\nFAIL p/producer [paced]\n     - harness: input producer failed (status 5)\n'

# ---- tests/elfcheck.sh: runtime sampling is classified from how the process
# actually ended. Static x86-64 programs that exit with a chosen status, kill
# themselves with SIGPIPE, block reading stdin, or cannot be executed.
mkdir -p "$H_FIX/elf"
cat >"$H_FIX/elf/prog.asm" <<'ASM'
bits 64
section .bss
buf resb 1
section .text
global _start
_start:
%ifdef READ
    xor eax, eax                ; read(0, buf, 1): blocks on an open pipe
    xor edi, edi
    lea rsi, [rel buf]
    mov edx, 1
    syscall
    xor edi, edi
%elifdef SIGPIPE
    mov eax, 39                 ; getpid
    syscall
    mov edi, eax
    mov eax, 62                 ; kill(pid, SIGPIPE)
    mov esi, 13
    syscall
    mov edi, 99                 ; not reached
%else
    mov edi, CODE
%endif
    mov eax, 60
    syscall
section .note.GNU-stack noalloc noexec nowrite progbits
ASM
h_build() {
    nasm -f elf64 -w+all -w+error "$2" -o "$H_FIX/elf/$1.o" "$H_FIX/elf/prog.asm" &&
        ld -m elf_x86_64 -o "$H_FIX/elf/$1" "$H_FIX/elf/$1.o"
}
for code in 0 126 127 141; do h_build "exit$code" "-DCODE=$code"; done
h_build sigpipe -DSIGPIPE
h_build reader -DREAD
cp "$H_FIX/elf/exit0" "$H_FIX/elf/noexec"
chmod -x "$H_FIX/elf/noexec"
cat >"$H_FIX/elfcheck-check" <<WRAP
#!/bin/sh
cd "$H_FIX/elf" || exit 2
"$PWD/tests/elfcheck.sh" --arch x86_64 exit0 exit126 exit127 exit141 sigpipe \
    noexec reader >"$H_FIX/elfcheck-log" 2>&1
echo "elfcheck status \$?"
sed -n 's/ ([0-9]* mappings,/ (N mappings,/; /runtime:\\|checked/p' "$H_FIX/elfcheck-log"
WRAP
chmod +x "$H_FIX/elfcheck-check"
E="     runtime: "
U="before sampling; mappings not checked)\n"
current_label=harness/elfcheck current_bin=$H_FIX/elfcheck-check current_build_error=
t termination-classified --out "elfcheck status 1
${E}not sampled (exited normally with status 0 $U\
${E}not sampled (exited normally with status 126 $U\
${E}not sampled (exited normally with status 127 $U\
${E}not sampled (exited normally with status 141 $U\
${E}FAIL terminated by signal 13 SIGPIPE before sampling
${E}FAIL could not be executed (Permission denied)
${E}ok (N mappings, none W+X, [stack] rw-p)
7 binaries checked, 1 sampled at runtime, 4 not sampled, 2 failed\n"
