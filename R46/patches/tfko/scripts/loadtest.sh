#!/usr/bin/env bash
# Isolated, parallel load test of every package that depends on the core stack.
set -uo pipefail
WORK=/tmp/deploy/r_knk
cd "$WORK"

Rscript list_dependents.R > dependents.txt 2>/dev/null
n=$(wc -l < dependents.txt)
echo "dependents: $n"

rm -rf loadtest && mkdir -p loadtest
export WORK
cat dependents.txt | xargs -P 8 -I{} bash -c '
  out="'"$WORK"'/loadtest/$(echo {} | tr "/" "_").log"
  if Rscript "'"$WORK"'/load_one.R" {} > "$out" 2>&1; then
    echo "OK {}" >> "'"$WORK"'/loadtest/results.txt"
  else
    echo "FAIL {}" >> "'"$WORK"'/loadtest/results.txt"
  fi
'

echo "=== isolated load results ==="
sort "$WORK/loadtest/results.txt" | awk '{print $1}' | sort | uniq -c
echo
echo "=== failures ==="
grep '^FAIL' "$WORK/loadtest/results.txt" | sort || echo "(none)"
