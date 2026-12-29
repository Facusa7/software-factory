#!/usr/bin/env bash
# Puts the agents' result on GitHub. Everything in OUT came from the agents, so it is checked here
# and never run.
set -euo pipefail

message=$(mktemp)
# GitHub refuses comments over 65,536 characters.
comment() {
  head -c 60000 "$message" >"$message.cut"
  gh issue comment "$ISSUE" --repo "$REPO" --body-file "$message.cut" >/dev/null
}
stop() {
  trap - ERR
  printf '%s\n\n[Look at the run](%s).\n' "$1" "$RUN_URL" >"$message"
  comment
  echo "$1" >&2
  exit 1
}
trap 'stop "The factory could not publish its result."' ERR

[ -f "$OUT/status" ] || stop "The run broke before the agents could report anything."
status=$(head -n 1 "$OUT/status" | tr -d '[:space:]')
# Hidden markers are how this workflow recognises its own plans, so agents may not write them.
clean() { sed 's/<!--/\&lt;!--/g' "$1"; }
report=$(clean "$OUT/comment.md")
title=$(head -n 1 "$OUT/title" | tr -d '\r' | cut -c 1-200)
[ -n "$title" ] || title="$ISSUE_TITLE"

tip=$START
if [ -f "$OUT/factory.bundle" ]; then
  git fetch --quiet "$OUT/factory.bundle" HEAD
  tip=$(git rev-parse --verify 'FETCH_HEAD^{commit}')
  git merge-base --is-ancestor "$START" "$tip" || stop "The agents rewrote earlier history, so nothing was pushed."
fi
# Looks at every commit, so that a change which a later commit undoes counts too. If git fails, the
# answer is yes, which refuses the result.
changed() {
  local commits
  commits=$(git log --full-history --format=%H "$START..$tip" -- "$@") || return 0
  [ -n "$commits" ]
}

spec="docs/specs/issue-$ISSUE"

if [ "$MODE" = plan ]; then
  if [ "$status" != ready ]; then
    printf '**No new plan.** If there was an earlier plan, it still stands.\n\n%s\n\n[Look at the run](%s). Comment `/revise` with an answer or a correction to try again.\n' "$report" "$RUN_URL" >"$message"
    comment
    exit 0
  fi
  ! changed . ':(exclude)docs' || stop "The planning run changed files outside \`docs\`, so nothing was pushed."
  for file in spec design; do
    git cat-file -e "$tip:$spec/$file.md" 2>/dev/null || stop "The planning run did not write \`$spec/$file.md\`, so nothing was pushed."
  done
  git push --quiet origin "$tip:refs/heads/$BRANCH"
  if [ -s "$OUT/check.md" ]; then
    check=$(clean "$OUT/check.md" | head -c 10000)
  else
    check="The independent check did not finish. Compare the plan with your issue yourself."
  fi
  cat >"$message" <<END
$(head -c 45000 <<<"$report")

## Does this match your issue?

$check

---

Read the full [spec]($REPO_URL/blob/$tip/$spec/spec.md) and [design]($REPO_URL/blob/$tip/$spec/design.md).

- To build it, comment \`/approve\`.
- To change it, comment \`/revise\` followed by what to change.

<!-- factory:plan $tip -->
END
  comment
  exit 0
fi

! changed "$spec/spec.md" "$spec/design.md" || stop "The build changed the plan you approved, so nothing was pushed. The commits are in the run's \`factory-result\` file."
# These run by themselves, in CI or when someone opens the repository in Claude Code.
! changed .github .claude .mcp.json || stop "The agents changed automation files (\`.github\`, \`.claude\` or \`.mcp.json\`). Those need a person, so nothing was pushed. The commits are in the run's \`factory-result\` file."

# A build only counts as finished when the verify job has proven it.
proof=
if [ "$status" = ready ]; then
  if ! git cat-file -e "$START:.github/factory/run-checks.sh" 2>/dev/null; then
    proof="**Not proven.** This repository has no \`.github/factory/run-checks.sh\`, so the result rests on the report above."
  elif [ -s "$PROOF/proof.md" ] && [ -f "$PROOF/verdict" ]; then
    proof=$(clean "$PROOF/proof.md" | head -c 20000)
    [ "$(head -n 1 "$PROOF/verdict")" = proven ] || status=unproven
  else
    proof="The checks could not be run."
    status=unproven
  fi
  report=$(printf '%s\n\n## Proof\n\n%s' "$(head -c 35000 <<<"$report")" "$proof")
fi

[ "$tip" = "$START" ] || git push --quiet origin "$tip:refs/heads/$BRANCH"

if [ "$status" = unproven ]; then
  report=$(printf 'The agents reported success, but the checks do not confirm it. See **Proof** below.\n\n%s' "$report")
fi
if [ "$status" != ready ]; then
  printf '**The build is not finished,** so there is no new pull request.\n\n%s\n\nThe work so far is on [`%s`](%s/tree/%s). [Look at the run](%s).\n\nComment `/approve` to continue from there, or `/revise` with what to change in the plan.\n' \
    "$(head -c 55000 <<<"$report")" "$BRANCH" "$REPO_URL" "$BRANCH" "$RUN_URL" >"$message"
  comment
  exit 0
fi
[ "$tip" != "$START" ] || stop "The build reported success but changed nothing."

pr=$(gh pr list --repo "$REPO" --head "$BRANCH" --base "$DEFAULT_BRANCH" --state open \
  --json url,isCrossRepository --jq '[.[] | select(.isCrossRepository | not)][0].url // empty')
if [ -z "$pr" ]; then
  printf '%s\n\nCloses #%s\n' "$(head -c 59000 <<<"$report")" "$ISSUE" >"$message"
  if ! pr=$(gh pr create --repo "$REPO" --head "$BRANCH" --base "$DEFAULT_BRANCH" --title "$title" --body-file "$message"); then
    printf '**Built, but the pull request is yours to open.** GitHub did not let this workflow open one.\n\n[Open it](%s/compare/%s...%s?expand=1). The tests start when you do.\n\n%s\n' \
      "$REPO_URL" "$DEFAULT_BRANCH" "$BRANCH" "$report" >"$message"
    comment
    exit 0
  fi
fi

# A pull request opened with the workflow's own token does not start other workflows by itself.
tests="The tests are running on it now."
gh workflow run "$CI_WORKFLOW" --repo "$REPO" --ref "$BRANCH" ||
  tests="**The tests did not start.** Run \`$CI_WORKFLOW\` on \`$BRANCH\` by hand before merging."
printf 'Built: %s\n\n%s\n\n%s Merge only if they pass.\n' "$pr" "$proof" "$tests" >"$message"
comment
