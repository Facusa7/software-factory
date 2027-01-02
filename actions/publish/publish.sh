#!/usr/bin/env bash
# Puts the agents' result on GitHub. Everything in OUT came from the agents, so it is checked here
# and never run.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
message=$(mktemp)
# GitHub refuses comments over 65,536 characters.
comment() {
  head -c 60000 "$message" >"$message.cut"
  gh issue comment "$THREAD" --repo "$REPO" --body-file "$message.cut" >/dev/null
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
layout() { node "$here/layout.mjs" "$@"; }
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
    printf '**No new plan.** If there was an earlier plan, it still stands.\n\n%s\n\n[Look at the run](%s). Comment `/revise` with an answer or a correction to try again.\n' "$(layout unfinished)" "$RUN_URL" >"$message"
    comment
    exit 0
  fi
  ! changed . ':(exclude)docs' || stop "The planning run changed files outside \`docs\`, so nothing was pushed."
  for file in spec design; do
    git cat-file -e "$tip:$spec/$file.md" 2>/dev/null || stop "The planning run did not write \`$spec/$file.md\`, so nothing was pushed."
  done
  git push --quiet origin "$tip:refs/heads/$BRANCH"
  git show "$tip:$spec/spec.md" >"$message.spec"
  report=$(layout plan "$message.spec")
  cat >"$message" <<END
$report

---

Comment \`/approve\` to build it, or \`/revise\` followed by what to change. In full: [spec]($REPO_URL/blob/$tip/$spec/spec.md), [design]($REPO_URL/blob/$tip/$spec/design.md).

<!-- factory:plan $tip -->
END
  comment
  exit 0
fi

! changed "$spec/spec.md" "$spec/design.md" || stop "The build changed the plan you approved, so nothing was pushed. The commits are in the run's \`factory-result\` file."
# These run by themselves, in CI or when someone opens the repository in Claude Code.
! changed .github .claude .mcp.json || stop "The agents changed automation files (\`.github\`, \`.claude\` or \`.mcp.json\`). Those need a person, so nothing was pushed. The commits are in the run's \`factory-result\` file."

# A build only counts as finished when the verify job has proven it.
NO_PROOF=
if [ "$status" = ready ]; then
  if ! git cat-file -e "$START:.github/factory/run-checks.sh" 2>/dev/null; then
    NO_PROOF="**Not proven.** This repository has no \`.github/factory/run-checks.sh\`, so the result rests on the agents' own report."
  elif [ -s "$PROOF/proof.md" ] && [ -f "$PROOF/verdict" ]; then
    [ "$(head -n 1 "$PROOF/verdict")" = proven ] || status=unproven
  else
    NO_PROOF="**Not proven.** The checks could not be run."
    status=unproven
  fi
fi
export NO_PROOF
if [ "$status" = ready ]; then report=$(layout build); else report=$(layout unfinished); fi
if [ "$status" = unproven ]; then
  report=$(printf 'The agents reported success, but the checks do not confirm it.\n\n%s' "$report")
fi

# Unlike an unfinished build, an unfinished fix would end up in a pull request that can be merged.
if [ "$MODE" = fix ] && [ "$status" != ready ]; then
  printf '**The fix is not finished,** so this pull request has not changed.\n\n%s\n\n[Look at the run](%s). Comment `/fix` with an answer or a correction to try again.\n' \
    "$(head -c 55000 <<<"$report")" "$RUN_URL" >"$message"
  comment
  exit 0
fi

[ "$tip" = "$START" ] || git push --quiet origin "$tip:refs/heads/$BRANCH"

if [ "$status" != ready ]; then
  printf '**The build is not finished,** so there is no new pull request.\n\n%s\n\nThe work so far is on [`%s`](%s/tree/%s). [Look at the run](%s).\n\nComment `/approve` to continue from there, or `/revise` with what to change in the plan.\n' \
    "$(head -c 55000 <<<"$report")" "$BRANCH" "$REPO_URL" "$BRANCH" "$RUN_URL" >"$message"
  comment
  exit 0
fi
[ "$tip" != "$START" ] || stop "The $MODE reported success but changed nothing."

pr=$(gh pr list --repo "$REPO" --head "$BRANCH" --base "$DEFAULT_BRANCH" --state open \
  --json url,isCrossRepository --jq '[.[] | select(.isCrossRepository | not)][0].url // empty')
opened=
if [ -z "$pr" ]; then
  opened=yes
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
if [ -n "$opened" ]; then
  summary=$(layout headline)
else
  summary=$report # the description of the earlier pull request does not have it
fi
what="Built: $pr"
[ "$MODE" != fix ] || what="**Fixed.** This result replaces the one in the description."
printf '%s\n\n%s\n\n%s Merge only if they pass.\n' "$what" "$summary" "$tests" >"$message"
comment
