#!/usr/bin/env bash
# Runs the factory's skills without a person present, then collects their commits and report in OUT.
# A plan is written, then checked against the issue in a separate session. For a build, a separate
# session first writes the checks that decide whether it worked, and another one reviews them. This script starts those sessions
# itself, so that the agents who do the work cannot leave them out.
# The result is input for the verify and publish jobs, which do their own checks.
set -uo pipefail

case "$MODE" in
  plan | build) ;;
  *) echo "Unknown mode: $MODE" >&2; exit 1 ;;
esac
# A mistyped limit must not mean no limit.
if [ -n "$MAX_BUDGET_USD" ] && ! [[ "$MAX_BUDGET_USD" =~ ^[0-9]+(\.[0-9]+)?$ ]]; then
  echo "The spending limit is not a number: $MAX_BUDGET_USD" >&2
  exit 1
fi

plugin=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../plugins/software-factory" && pwd) || exit 1
spec="docs/specs/issue-$ISSUE"
mkdir -p "$OUT"
: >"$OUT/status"
: >"$OUT/title"
: >"$OUT/comment.md"
: >"$OUT/attention.md"
: >"$OUT/details.md"
: >"$OUT/notes.md"

git config user.name "github-actions[bot]"
git config user.email "41898282+github-actions[bot]@users.noreply.github.com"
git switch --quiet -C "$BRANCH" "$START" || exit 1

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
read_status() {
  status=$(head -n 1 "$OUT/status" | tr -d '[:space:]')
  [ -n "$reason" ] || [ "$status" = ready ] || [ "$status" = blocked ] ||
    reason="The run ended without saying whether the work is finished."
}

all_tools="Agent,Bash,Edit,Glob,Grep,Read,Skill,WebFetch,WebSearch,Write"
checks=

# Writes the checks, has them examined, and commits them. Sets checks to that commit, or reason or
# status when it can't. A wrong test fails before the code exists just like a good one, so without this
# it would only be found after the build.
write_checks() {
  local before earlier planned round
  before=$(git rev-parse HEAD)
  checks=$(git log -1 --format=%H -- "$spec/checks.json")
  planned=$(git log -1 --format=%H -- "$spec/spec.md" "$spec/design.md")
  if [ -n "$checks" ] && git merge-base --is-ancestor "$planned" "$checks" && ! jq -e .rejected "$spec/checks.json" >/dev/null; then
    echo "Using the checks that were already written for this plan."
    return
  fi
  checks=
  earlier=$(jq -r '.files[]?' "$spec/checks.json" 2>/dev/null)
  # What an earlier build found wrong with them, if that is why they are written again.
  jq -r '.rejected // empty' "$spec/checks.json" >"$OUT/review.md" 2>/dev/null

  for round in 1 2 3; do
    write_round "$round"
    if [ -n "$reason" ] || [ "$status" = blocked ]; then break; fi
    if [ ! -s "$OUT/review.md" ]; then
      : >"$OUT/status"
      : >"$OUT/comment.md"
      return
    fi
    echo "Problems with the checks, round $round:"
    cat "$OUT/review.md"
  done

  git reset --quiet --hard "$before"
  checks=
  [ "$status" != blocked ] || [ -n "$reason" ] || return 0
  if [ -z "$reason" ]; then
    reason="The tests for this plan still have problems after three attempts."
    cp "$OUT/review.md" "$OUT/comment.md"
  fi
  reason="Nothing was built, because there are no good tests for this plan yet. $reason"
}

# One attempt. Leaves what is wrong with it in review.md, which the next attempt reads.
write_round() {
  local files file minutes=30
  [ "$1" = 1 ] || minutes=15
  : >"$OUT/status"
  session "-checks-$1" "$minutes" "Bash,Edit,Glob,Grep,Read,Write" "write-checks $spec $ISSUE $OUT"
  read_status
  # Take the files whether or not they were committed.
  git reset --quiet --soft "$before"
  git add --all
  if [ -n "$reason" ] || [ "$status" = blocked ]; then return; fi

  files=$(git -c core.quotepath=off diff --cached --name-only --no-renames "$before" -- ':(exclude)'"$spec/checks.json")
  while read -r file; do
    [ -n "$file" ] || continue # every criterion is checked by hand
    if ! grep -qE '(^|/)tests?/' <<<"$file"; then
      reason="The checks changed a file that is not a test: $file."
    elif git cat-file -e "$before:$file" 2>/dev/null && ! grep -qxF "$file" <<<"$earlier"; then
      reason="The checks changed an existing file: $file."
    fi
  done <<<"$files"
  jq -e '.criteria | type == "object" and length > 0' "$spec/checks.json" >/dev/null 2>&1 ||
    reason="There is no valid checks.json."
  if [ -n "$reason" ]; then # the writer can still put this right
    echo "- $reason Undo that." >"$OUT/review.md"
    reason=
    return
  fi

  # Everything the checks consist of, so that the build can be stopped from changing it.
  files=$(while read -r file; do [ ! -f "$file" ] || printf '%s\n' "$file"; done <<<"$files"$'\n'"$earlier")
  jq --arg files "$files" 'del(.rejected) | .files = ($files | split("\n") | map(select(. != "")) | unique)' "$spec/checks.json" >"$OUT/checks.json" &&
    cp "$OUT/checks.json" "$spec/checks.json"
  git add --all
  git commit --quiet --no-verify -m "Add checks for the plan of issue $ISSUE"
  checks=$(git rev-parse HEAD)

  try_checks
  : >"$OUT/status"
  # A later round looks at what the one before it asked for.
  [ "$1" = 1 ] || cp "$OUT/review.md" "$OUT/earlier-review.md"
  : >"$OUT/review.md"
  : >"$OUT/notes.md"
  session "-review-$1" 10 "Glob,Grep,Read,Write" "review-checks $spec $OUT"
  # The reviewer can write files, but nothing it does may end up in the result.
  git reset --quiet --hard "$checks"
  git clean --quiet --force -d
  status=$(head -n 1 "$OUT/status" | tr -d '[:space:]')
  if [ -n "$reason" ]; then
    reason="They could not be reviewed. $reason"
    return
  fi
  case "$status" in
    ready) : >"$OUT/review.md" ;;
    fix) [ -s "$OUT/review.md" ] || reason="The reviewer rejected them without saying why." ;;
    blocked) return ;;
    *) reason="The review ended without a verdict." ;;
  esac
  cat "$OUT/early.md" >>"$OUT/review.md"
}

# Runs the checks on the code from before any build of this issue, as the verify job will do later.
try_checks() {
  local work base files
  work=$(mktemp -d)
  base=$(git merge-base "origin/${DEFAULT_BRANCH:-main}" "$before" 2>/dev/null) || base=$before
  git show "$before:.github/factory/run-checks.sh" >"$work/run-checks.sh"
  cp "$spec/spec.md" "$spec/checks.json" "$work"
  : >"$work/before.tsv"
  mapfile -t files < <(jq -r '.files[]' "$spec/checks.json")
  if [ "${#files[@]}" -gt 0 ]; then
    git checkout --quiet --force --detach "$base"
    git clean --quiet --force -d
    git checkout --quiet "$checks" -- "${files[@]}"
    env -u ANTHROPIC_API_KEY -u CLAUDE_CODE_OAUTH_TOKEN timeout 20m \
      bash "$work/run-checks.sh" "$ISSUE" "$work/before.tsv" >"$OUT/errors-try.log" 2>&1 || echo "Trying the checks ended with $?."
    git reset --quiet --hard
    git clean --quiet --force -d
    git checkout --quiet --force "$BRANCH"
  fi
  node "$plugin/../../actions/verify/early.mjs" "$work" >"$OUT/early.md" ||
    echo "- The checks could not be compared with the spec." >>"$OUT/early.md"
}

# Puts back checks that the build changed. The next run would otherwise take them for the real ones.
restore_checks() {
  local files
  [ -n "$checks" ] || return 0
  mapfile -t files < <(git show "$checks:$spec/checks.json" | jq -r '.files[]')
  files+=("$spec/checks.json")
  ! git diff --quiet "$checks" -- "${files[@]}" || return 0
  git checkout --quiet "$checks" -- "${files[@]}"
  git commit --quiet --no-verify -m "Restore the checks for issue $ISSUE" -- "${files[@]}"
  [ -n "$reason" ] || reason="The build changed the checks that were written for this plan. They have been put back, so the result has to be tested again."
}

# A build that finds the checks wrong says so in a file. The next /approve then has them written again.
reject_checks() {
  [ -n "$checks" ] && [ "$status" = blocked ] && [ -s "$OUT/checks-wrong.md" ] || return 0
  jq --rawfile why "$OUT/checks-wrong.md" '.rejected = $why' "$spec/checks.json" >"$OUT/checks.json" &&
    cp "$OUT/checks.json" "$spec/checks.json"
  git commit --quiet --no-verify -m "Mark the checks for issue $ISSUE as wrong" -- "$spec/checks.json"
  printf '\n\nThe next "/approve" has the tests written and reviewed again.\n' >>"$OUT/comment.md"
}

# The build is told to have its code reviewed. Whether it did is read from the log, not from its report.
note_missing_review() {
  [ -z "$reason" ] && [ "$status" = ready ] || return 0
  if ! jq -ne 'any(inputs | select(.type == "assistant") | .message.content[]? | select(.type == "tool_use")
      | .input.subagent_type? // ""; endswith("code-reviewer"))' "$OUT/transcript.jsonl" >/dev/null 2>&1; then
    printf '%s\n' "- No code reviewer looked at this build." | cat - "$OUT/attention.md" >"$OUT/attention.tmp"
    mv "$OUT/attention.tmp" "$OUT/attention.md"
  fi
}

reason=
status=
if [ "$MODE" = plan ]; then
  session "" "$MINUTES" "$all_tools" "plan-issue $OUT/issue.md $spec $OUT"
  read_status
else
  # Without this script the project cannot run checks, and the publish job says so.
  [ ! -f .github/factory/run-checks.sh ] || write_checks
  if [ -z "$reason" ] && [ "$status" != blocked ]; then
    session "" "$MINUTES" "$all_tools" "build-plan $spec $OUT"
    read_status
    restore_checks
    reject_checks
    note_missing_review
  fi
fi

# Save work that was never committed, so that a run cut short is not lost.
git add --all
if ! git diff --cached --quiet; then
  git commit --quiet --no-verify -m "Save work the factory left uncommitted"
  [ -n "$reason" ] || [ "$status" = blocked ] || reason="The run finished with uncommitted changes, so what it tested may differ from what it committed."
fi

if [ -n "$reason" ]; then
  echo "$reason"
  status=failed
  { printf '%s\n\n' "$reason"; cat "$OUT/comment.md"; } >"$OUT/comment.tmp"
  mv "$OUT/comment.tmp" "$OUT/comment.md"
fi
printf '%s\n' "$status" >"$OUT/status"

if [ "$(git rev-parse HEAD)" != "$START" ]; then
  git bundle create --quiet "$OUT/factory.bundle" "$START..HEAD" || exit 1
fi

# After the plan is packed, so that nothing the checker does can end up in it.
if [ "$MODE" = plan ] && [ "$status" = ready ]; then
  session -check 10 "Glob,Grep,Read,Write" "check-plan $OUT/issue.md $spec $OUT"
  [ -z "$reason" ] || echo "$reason"
fi

rm -f "$OUT/cost"
[ "$total" = 0 ] || printf '%.2f\n' "$total" >"$OUT/cost"
[ "$MODE" != build ] || [ "$status" != ready ] || echo "checks=$checks" >>"${GITHUB_OUTPUT:-/dev/null}"
