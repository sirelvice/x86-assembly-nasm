# ---- files/cat: open, read in blocks, write fully, close ----
prog programs64/files/cat/main
t two-lines --arg "$FIX/two-lines" --out 'a\nb\n'
t empty-file --arg "$FIX/empty"
t no-final-newline --arg "$FIX/no-newline" --out 'no newline'
t binary-bytes --arg "$FIX/binary" --out '\0\001\377\n\0'
t several-blocks --arg "$FIX/big" --out "$(cat "$FIX/big")\n"
t missing-file --arg "$FIX/missing" \
  --err 'error: cannot open file: no such file or directory\n' --rc 3
t directory --arg "$FIX/dir" --err 'error: read failed: is a directory\n' --rc 3
t not-a-directory --arg "$FIX/two-lines/x" \
  --err 'error: cannot open file: not a directory\n' --rc 3
if [ "$(id -u)" -ne 0 ]; then
    t permission-denied --arg "$FIX/unreadable" \
      --err 'error: cannot open file: permission denied\n' --rc 3
fi
t no-argument --err 'usage: cat PATH\n' --rc 1

# ---- files/mmap-count: lseek, mmap, close, memchr, munmap ----
prog programs64/files/mmap-count/main
t two-lines --arg "$FIX/two-lines" --out 'bytes = 4\nlines = 2\n'
t empty-file-is-not-mapped --arg "$FIX/empty" --out 'bytes = 0\nlines = 0\n'
t no-final-newline --arg "$FIX/no-newline" --out 'bytes = 10\nlines = 0\n'
t binary-bytes --arg "$FIX/binary" --out 'bytes = 5\nlines = 1\n'
t large-file --arg "$FIX/big" --out "bytes = $(wc -c <"$FIX/big")\nlines = 40000\n"
t missing-file --arg "$FIX/missing" \
  --err 'error: cannot open file: no such file or directory\n' --rc 3
t no-argument --err 'usage: mmap-count PATH\n' --rc 1
