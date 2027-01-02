#!/usr/bin/env bash
# shellcheck disable=SC2034 # the scripts that source this read reason
# Starts Claude sessions. Sourced by run-agent.sh and check-build.sh, with OUT, CLAUDE, MODEL and MAX_BUDGET_USD set.

# A mistyped limit must not mean no limit.
if [ -n "$MAX_BUDGET_USD" ] && ! [[ "$MAX_BUDGET_USD" =~ ^[0-9]+(\.[0-9]+)?$ ]]; then
  echo "The spending limit is not a number: $MAX_BUDGET_USD" >&2
  exit 1
fi

mkdir -p "$OUT"
plugin=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../plugins/software-factory" && pwd) || exit 1

# An empty key would be used in preference to the subscription token.
[ -n "${ANTHROPIC_API_KEY:-}" ] || unset ANTHROPIC_API_KEY
[ -n "${CLAUDE_CODE_OAUTH_TOKEN:-}" ] || unset CLAUDE_CODE_OAUTH_TOKEN

export CLAUDE_CODE_SUBPROCESS_ENV_SCRUB=0
echo "unset ANTHROPIC_API_KEY CLAUDE_CODE_OAUTH_TOKEN" >"$OUT/no-credentials.sh"
export DISABLE_UPDATES=1
# Full test suites take longer than the two minutes a command gets by default.
export BASH_DEFAULT_TIMEOUT_MS=900000 BASH_MAX_TIMEOUT_MS=1800000
# Wait for agents that run in the background instead of giving up after ten minutes.
export CLAUDE_CODE_PRINT_BG_WAIT_CEILING_MS=10800000

total=0
# Runs one skill in a new session. Sets reason when it did not end well, and adds to total.
session() { # name for the logs, minutes, tools, prompt
  local transcript="$OUT/transcript$1.jsonl" errors="$OUT/errors$1.log" minutes=$2 code result cost failed detail left
  local over="The run reached its spending limit of \$$MAX_BUDGET_USD."
  local args=(
    -p "/software-factory:$4"
    --plugin-dir "$plugin"
    --add-dir "$OUT" "$plugin"
    --permission-mode dontAsk
    --allowedTools "$3"
    --output-format stream-json --verbose
  )
  [ -z "$MODEL" ] || args+=(--model "$MODEL")
  # Claude applies its limit to one session, so each session gets what the earlier ones left.
  if [ -n "$MAX_BUDGET_USD" ]; then
    left=$(jq -n --arg max "$MAX_BUDGET_USD" --arg spent "$total" '($max | tonumber) - ($spent | tonumber) | . * 10000 | floor / 10000')
    if ! jq -en --arg left "$left" '($left | tonumber) > 0' >/dev/null; then
      echo "${4%% *}: not started. $over"
      reason=$over
      return
    fi
    args+=(--max-budget-usd "$left")
  fi

  # Bash reads BASH_ENV before each command, so what Claude runs does not inherit the credential. This
  # stops accidents, such as a test that prints its environment. It does not stop a command that goes
  # looking for the credential. Claude Code's own protection (CLAUDE_CODE_SUBPROCESS_ENV_SCRUB=1) also
  # blocks Docker, which integration tests need, and leaves placeholder files that break "git add".
  BASH_ENV="$OUT/no-credentials.sh" timeout --signal=INT --kill-after=60s "${minutes}m" "$CLAUDE" "${args[@]}" \
    </dev/null >"$transcript" 2>"$errors"
  code=$?

  result=$(jq -c 'select(.type == "result")' "$transcript" 2>/dev/null | tail -n 1)
  cost=$(jq -r '.total_cost_usd // 0' <<<"$result")
  failed=$(jq -r '.is_error // false' <<<"$result")
  total=$(jq -n --arg a "$total" --arg b "${cost:-0}" '($a | tonumber) + ($b | tonumber)')
  echo "${4%% *}: Claude exited with $code. Estimated cost: ${cost:-unknown} USD."

  reason=
  if [ "$(jq -r '.subtype // empty' <<<"$result")" = error_max_budget_usd ]; then
    reason=$over
  elif [ "$code" -eq 124 ] || [ "$code" -eq 137 ]; then
    reason="The run reached its limit of $minutes minutes."
  elif [ "$code" -ne 0 ] || [ "$failed" = true ] || [ -z "$result" ]; then
    detail=$(jq -r '.result // .subtype // empty' <<<"$result")
    [ -n "$detail" ] || detail=$(tail -n 5 "$errors")
    reason="Claude stopped with an error: ${detail:0:500}"
  fi
}
