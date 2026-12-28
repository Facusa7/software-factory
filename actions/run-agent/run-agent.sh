#!/usr/bin/env bash
# Runs one factory skill without a person present, then collects its commits and report in OUT.
# The report is input for the publish job, which does its own checks.
set -uo pipefail

case "$MODE" in
  plan) request="plan-issue $OUT/issue.md docs/specs/issue-$ISSUE $OUT" ;;
  build) request="build-plan docs/specs/issue-$ISSUE $OUT" ;;
  *) echo "Unknown mode: $MODE" >&2; exit 1 ;;
esac

plugin=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../plugins/software-factory" && pwd) || exit 1
mkdir -p "$OUT"

git config user.name "github-actions[bot]"
git config user.email "41898282+github-actions[bot]@users.noreply.github.com"
git switch --quiet -C "$BRANCH" "$START" || exit 1

# An empty key would be used in preference to the subscription token.
[ -n "${ANTHROPIC_API_KEY:-}" ] || unset ANTHROPIC_API_KEY
[ -n "${CLAUDE_CODE_OAUTH_TOKEN:-}" ] || unset CLAUDE_CODE_OAUTH_TOKEN

# Bash reads BASH_ENV before each command, so what Claude runs does not inherit the credential. This
# stops accidents, such as a test that prints its environment. It does not stop a command that goes
# looking for the credential. Claude Code's own protection (CLAUDE_CODE_SUBPROCESS_ENV_SCRUB=1) also
# blocks Docker, which integration tests need, and leaves placeholder files that break "git add".
export CLAUDE_CODE_SUBPROCESS_ENV_SCRUB=0
export BASH_ENV="$OUT/no-credentials.sh"
echo "unset ANTHROPIC_API_KEY CLAUDE_CODE_OAUTH_TOKEN" >"$BASH_ENV"
export DISABLE_UPDATES=1
# Full test suites take longer than the two minutes a command gets by default.
export BASH_DEFAULT_TIMEOUT_MS=900000 BASH_MAX_TIMEOUT_MS=1800000
# Wait for agents that run in the background instead of giving up after ten minutes.
export CLAUDE_CODE_PRINT_BG_WAIT_CEILING_MS=10800000

args=(
  -p "/software-factory:$request"
  --plugin-dir "$plugin"
  --add-dir "$OUT" "$plugin"
  --permission-mode dontAsk
  --allowedTools "Agent,Bash,Edit,Glob,Grep,Read,Skill,WebFetch,WebSearch,Write"
  --output-format stream-json --verbose
)
[ -z "$MODEL" ] || args+=(--model "$MODEL")
[ -z "$MAX_BUDGET_USD" ] || args+=(--max-budget-usd "$MAX_BUDGET_USD")

timeout --signal=INT --kill-after=60s "${MINUTES}m" "$CLAUDE" "${args[@]}" \
  </dev/null >"$OUT/transcript.jsonl" 2>"$OUT/errors.log"
code=$?

result=$(jq -c 'select(.type == "result")' "$OUT/transcript.jsonl" 2>/dev/null | tail -n 1)
cost=$(jq -r '.total_cost_usd // empty' <<<"$result")
failed=$(jq -r '.is_error // false' <<<"$result")
echo "Claude exited with $code. Estimated cost: ${cost:-unknown} USD."

status=$(head -n 1 "$OUT/status" 2>/dev/null | tr -d '[:space:]')
reason=
if [ "$code" -eq 124 ] || [ "$code" -eq 137 ]; then
  reason="The run reached its limit of $MINUTES minutes."
elif [ "$code" -ne 0 ] || [ "$failed" = true ] || [ -z "$result" ]; then
  detail=$(jq -r '.result // .subtype // empty' <<<"$result")
  [ -n "$detail" ] || detail=$(tail -n 5 "$OUT/errors.log")
  reason="Claude stopped with an error: ${detail:0:500}"
elif [ "$status" != ready ] && [ "$status" != blocked ]; then
  reason="The run ended without saying whether the work is finished."
fi

unset BASH_ENV

# Save work that was never committed, so that a run cut short is not lost.
git add --all
if ! git diff --cached --quiet; then
  git commit --quiet --no-verify -m "Save work the factory left uncommitted"
  [ -n "$reason" ] || [ "$status" = blocked ] || reason="The run finished with uncommitted changes, so what it tested may differ from what it committed."
fi

if [ -n "$reason" ]; then
  echo "$reason"
  printf 'failed\n' >"$OUT/status"
  { printf '%s\n\n' "$reason"; cat "$OUT/comment.md" 2>/dev/null; } >"$OUT/comment.tmp"
  mv "$OUT/comment.tmp" "$OUT/comment.md"
fi
touch "$OUT/comment.md" "$OUT/title"
[ -z "$cost" ] || printf '\n\nEstimated cost: $%.2f\n' "$cost" >>"$OUT/comment.md"

if [ "$(git rev-parse HEAD)" != "$START" ]; then
  git bundle create --quiet "$OUT/factory.bundle" "$START..HEAD" || exit 1
fi
