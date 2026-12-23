# Checks of the test infrastructure itself (run by `make tooltest`): input
# fixture validation and input producers in tests/run.sh (P6C-001, P6C-F01
# to P6C-F03) and the runtime sampler of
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

# Expected-output fixtures (P6C-F02): an unusable --out-file or --err-file,
# a FIFO above all, fails at once and is never opened; valid and empty ones
# still work. The nested runner is bounded by `timeout 3`, so a harness that
# opens the FIFO and blocks reports status 124 instead of hanging.
mkfifo "$H_FIX/fifo"
printf 'x\n' >"$H_FIX/x"
cat >"$H_FIX/expected-cases.sh" <<CASES
current_label=e current_bin=/bin/cat current_build_error=
t out-fifo     --in 'x\\n' --modes file --out-file "$H_FIX/fifo"
t err-fifo     --in 'x\\n' --modes file --out 'x\\n' --err-file "$H_FIX/fifo"
t out-dir      --in 'x\\n' --modes file --out-file "$H_FIX/dir"
t out-missing  --in 'x\\n' --modes file --out-file "$H_FIX/does-not-exist"
t err-locked   --in 'x\\n' --modes file --out 'x\\n' --err-file "$H_FIX/locked"
t out-valid    --in 'x\\n' --modes file --out-file "$H_FIX/x"
t err-empty    --in 'x\\n' --modes file --out 'x\\n' --err-file "$H_FIX/empty"
CASES
cat >"$H_FIX/expected-check" <<WRAP
#!/bin/sh
TEST_CASES="$H_FIX/expected-cases.sh" timeout -k 1 3 "$PWD/tests/run.sh" "$BUILD" \
    >"$H_FIX/expected-log" 2>&1
echo "runner status \$?"
grep -E '^(ok|FAIL) ' "$H_FIX/expected-log"
WRAP
chmod +x "$H_FIX/expected-check"
current_label=harness/run current_bin=$H_FIX/expected-check current_build_error=
t unusable-expected-output-fails --out "runner status 1
FAIL e/out-fifo [file]
FAIL e/err-fifo [file]
FAIL e/out-dir [file]
FAIL e/out-missing [file]
$LOCKED_RESULT e/err-locked [file]
ok   e/out-valid [file]
ok   e/err-empty [file]\n"

# Input producers (P6C-F01, P6C-F03), with SIGPIPE both default and ignored
# in the runner (a Python shim sets it before exec). "vanish" consumes its
# input and deletes the fixture, so the file-mode run passes and the pipe and
# paced runs find the fixture gone after validation: a genuine producer
# failure, also when its message contains "Broken pipe" (here, the file name).
# A program that stops reading after one byte must pass, promptly, in pipe
# and paced modes, and no producer may outlive the runner.
mkdir -p "$H_FIX/feed"
cat >"$H_FIX/feed/vanish" <<'WRAP'
#!/bin/sh
cat >/dev/null
rm -f "$1"
WRAP
cat >"$H_FIX/feed/first-byte" <<'WRAP'
#!/bin/sh
exec head -c 1 >/dev/null
WRAP
chmod +x "$H_FIX/feed/vanish" "$H_FIX/feed/first-byte"
cat >"$H_FIX/feed-cases.sh" <<CASES
current_label=v current_bin=$H_FIX/feed/vanish current_build_error=
t broken-name --in-file "$H_FIX/feed/Broken pipe" --arg "$H_FIX/feed/Broken pipe"
t plain       --in-file "$H_FIX/feed/plain" --arg "$H_FIX/feed/plain"
current_label=v current_bin=/bin/cat current_build_error=
t normal      --in-file "$H_FIX/feed/normal" --out-file "$H_FIX/feed/normal"
current_label=v current_bin=$H_FIX/feed/first-byte current_build_error=
t early-pipe  --in-file "$H_FIX/feed/big" --modes pipe
t early-paced --in-file "$H_FIX/feed/lines" --modes paced
CASES
head -c 8388608 /dev/zero >"$H_FIX/feed/big"
yes line | head -n 300 >"$H_FIX/feed/lines"
printf 'one\ntwo\nlast without newline' >"$H_FIX/feed/normal"
cat >"$H_FIX/feed-check" <<WRAP
#!/bin/sh
for disposition in default ignored; do
    printf 'a\nb\n' >"$H_FIX/feed/Broken pipe"
    printf 'a\nb\n' >"$H_FIX/feed/plain"
    TEST_TIMEOUT=2 TEST_CASES="$H_FIX/feed-cases.sh" python3 -c '
import os, signal, sys
signal.signal(signal.SIGPIPE,
              signal.SIG_IGN if sys.argv[1] == "ignored" else signal.SIG_DFL)
os.execvp(sys.argv[2], sys.argv[2:])' \$disposition "$PWD/tests/run.sh" "$BUILD" \
        >"$H_FIX/feed-log" 2>&1
    echo "SIGPIPE \$disposition: runner status \$?"
    grep -E '^(ok|FAIL) ' "$H_FIX/feed-log"
    echo "producer failures reported: \$(grep -c 'input producer failed (status 3)' "$H_FIX/feed-log")"
    echo "surviving producers: \$(pgrep -fc "$H_FIX/feed/")"
done
WRAP
chmod +x "$H_FIX/feed-check"
H_EXP=
for disp in default ignored; do
    H_EXP+="SIGPIPE $disp: runner status 1\n"
    for c in broken-name plain; do
        H_EXP+="ok   v/$c [file]\nFAIL v/$c [pipe]\nFAIL v/$c [paced]\n"
    done
    H_EXP+="ok   v/normal [file]\nok   v/normal [pipe]\nok   v/normal [paced]\n"
    H_EXP+="ok   v/early-pipe [pipe]\nok   v/early-paced [paced]\n"
    H_EXP+="producer failures reported: 4\nsurviving producers: 0\n"
done
current_label=harness/run current_bin=$H_FIX/feed-check current_build_error=
TIMEOUT_SAVED=$TIMEOUT TIMEOUT=60
t input-producers --out "$H_EXP"
TIMEOUT=$TIMEOUT_SAVED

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
