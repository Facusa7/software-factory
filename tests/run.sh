#!/usr/bin/env bash
# Tests the action scripts. Needs Linux, git, jq and node. Runs the test files side by side.
set -uo pipefail
cd "$(dirname "$0")" || exit 1
totals=$(mktemp -d)
for file in *.test.sh; do
  TOTALS="$totals/$file" bash "$file" &
done
wait
passed=0 failed=0 finished=0
for file in "$totals"/*; do
  [ -f "$file" ] || continue
  read -r p f <"$file"
  passed=$((passed + p)) failed=$((failed + f)) finished=$((finished + 1))
done
echo "$passed checks passed, $failed failed, in $finished files."
[ "$failed" -eq 0 ] && [ "$finished" -eq "$(find . -maxdepth 1 -name '*.test.sh' | wc -l)" ]
