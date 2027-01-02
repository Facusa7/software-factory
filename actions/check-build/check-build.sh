#!/usr/bin/env bash
# Has an agent that saw none of the work compare the result with the issue. It can read the code but
# run nothing. Whatever goes wrong here, the pull request says that this check did not finish.
set -uo pipefail

# shellcheck source=actions/run-agent/session.sh
source "$(dirname "${BASH_SOURCE[0]}")/../run-agent/session.sh"
spec="docs/specs/issue-$ISSUE"

git fetch --quiet "$RESULT/factory.bundle" HEAD || exit 1
tip=$(git rev-parse --verify 'FETCH_HEAD^{commit}') || exit 1
# Claude Code loads these by itself. The publish job refuses them too.
commits=$(git log --full-history --format=%H "$START..$tip" -- .claude .mcp.json) || exit 1
if [ -n "$commits" ]; then
  echo "The agents changed files that Claude Code runs, so there is no check."
  exit 1
fi
base=$(git merge-base "origin/$DEFAULT_BRANCH" "$tip") || exit 1
git checkout --quiet --force --detach "$tip" || exit 1

# The plan is there to read. Lock files are long and say nothing here.
git diff "$base" "$tip" -- ':(exclude)docs/specs' ':(exclude,glob)**/package-lock.json' ':(exclude,glob)**/*.lock' >"$OUT/changes.diff"
cp "$PROOF/table.md" "$OUT/proof.md" 2>/dev/null || echo "There is no proof by tests." >"$OUT/proof.md"

# What the build already spent counts too.
total=$(head -n 1 "$RESULT/cost" 2>/dev/null)
[[ "$total" =~ ^[0-9]+(\.[0-9]+)?$ ]] || total=0

rm -f "$OUT/check.md" "$OUT/findings.md"
session "" 15 "Glob,Grep,Read,Write" "check-build $OUT/issue.md $spec $OUT"
if [ -n "$reason" ]; then
  echo "$reason"
  rm -f "$OUT/check.md" "$OUT/findings.md" # half a list looks like a whole one
fi
[ "$total" = 0 ] || printf '%.2f\n' "$total" >"$OUT/cost"
