#!/usr/bin/env bash
# bt_where.sh <cmd> [args...]: run cmd under gdb (env is inherited; LD_PRELOAD is
# applied to the inferior only) and print where it crashed as
#   func (file:line) < caller (file:line)
# skipping libc/libstdc++/ralloc/util frames. Prints nothing if gdb is missing
# or the command did not crash.
command -v gdb > /dev/null || exit 0
pre=${LD_PRELOAD:-}
env -u LD_PRELOAD gdb -q -nx -batch ${pre:+-ex "set environment LD_PRELOAD $pre"} -ex run -ex "bt 30" \
    --args "$@" 2>/dev/null < /dev/null | env -u LD_PRELOAD awk '
   /^#[0-9]+ / {
      line = $0
      if (line ~ /\/usr\/include|libc\.so|libstdc|ralloc\.c|\/util\/|in raise|in abort|__GI_|in main \(/) next
      fn = line; sub(/^#[0-9]+ +(0x[0-9a-f]+ in )?/, "", fn); sub(/ \(.*/, "", fn)
      loc = ""
      if (match(line, / at [^ ]+:[0-9]+/)) { loc = substr(line, RSTART + 4, RLENGTH - 4); sub(/.*\//, "", loc) }
      out = out (n ? " < " : "") fn (loc != "" ? " (" loc ")" : "")
      if (++n == 2) { print out; exit }
   }
   END { if (n == 1) print out }'
