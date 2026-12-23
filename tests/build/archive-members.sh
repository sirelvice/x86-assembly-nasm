#!/usr/bin/env bash
# Regression for stale archive members (P6-S01). Copies the tracked sources to
# a scratch tree, builds libasm64.a, adds a library source, then removes and
# renames sources, and checks after each build that `ar t` lists exactly the
# objects of the current sources.
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
(cd "$root" && git ls-files -z | xargs -0 cp --parents -t "$tmp")
cd "$tmp"
archive=build/lib/libasm64.a
fail=0
check() {
  local want got
  want=$(cd lib/x86_64 && ls *.asm | sed 's/\.asm$/.o/' | sort)
  got=$(ar t "$archive" | sort)
  if [ "$want" = "$got" ]; then
    echo "PASS $1"
  else
    echo "FAIL $1: archive members differ from sources"
    diff <(echo "$want") <(echo "$got") || true
    fail=1
  fi
}
probe='section .text
global zz_probe
zz_probe: ret
section .note.GNU-stack noalloc noexec nowrite progbits'
make -s "$archive" >/dev/null; check initial
printf '%s\n' "$probe" > lib/x86_64/zz_probe.asm
make -s "$archive" >/dev/null; check source-added
mv lib/x86_64/zz_probe.asm lib/x86_64/zz_renamed.asm
make -s "$archive" >/dev/null; check source-renamed
rm lib/x86_64/zz_renamed.asm
make -s "$archive" >/dev/null; check source-removed
exit $fail
