#!/usr/bin/env bash
# Reads the event that started the run and writes mode, branch and start to GITHUB_OUTPUT.
# Writes nothing, so that the later jobs are skipped, when the request is refused.
set -euo pipefail

# A comment on a pull request has the number of the pull request. The work belongs to an issue.
thread=$ISSUE
say() { gh issue comment "$thread" --repo "$REPO" --body "$1" >/dev/null; }
refuse() { say "$1"; echo "Refused: $1"; exit 0; }

# A label starts a plan. A comment starts whatever its first word says.
mode=plan
if [ -n "$COMMENT_BODY" ]; then
  body=${COMMENT_BODY//$'\r'/}
  read -r command rest <<<"${body//$'\n'/ }"
  case "$command" in
    /plan | /revise) mode=plan ;;
    /approve) mode=build ;;
    /fix) mode=fix ;;
    *) echo "Not a factory command."; exit 0 ;;
  esac
fi
if [ "$IS_PR" = true ] && [ "$mode" != fix ]; then
  echo "Only /fix works on a pull request."
  exit 0
fi

permission=$(gh api "repos/$REPO/collaborators/$PERSON/permission" --jq .permission)
case "$permission" in
  admin | write) ;;
  *) echo "$PERSON has no write access."; exit 0 ;;
esac

if [ "$mode" = fix ]; then
  [ "$IS_PR" = true ] || refuse "\`/fix\` works on the factory's pull request. To change the plan, comment \`/revise\` followed by what to change."
  IFS=$'\t' read -r branch head_repo < <(gh api "repos/$REPO/pulls/$thread" --jq '[.head.ref, .head.repo.full_name] | @tsv')
  if [ "$head_repo" != "$REPO" ] || ! [[ "$branch" =~ ^factory/issue-([0-9]+)$ ]]; then
    refuse "The factory did not make this pull request, so \`/fix\` does not work here."
  fi
  ISSUE=${BASH_REMATCH[1]}
  [ -n "$rest" ] || refuse "Say what to fix, for example \`/fix Remove the unused setting\`."
fi
branch="factory/issue-$ISSUE"

if [ "$mode" = build ] && [ -n "$rest" ]; then
  refuse "\`/approve\` takes no extra text, so nothing was started. To change the plan, comment \`/revise\` followed by what to change. To build it as it is, comment \`/approve\` on its own."
fi

[ "$HAS_CREDENTIALS" = true ] ||
  refuse "The factory has no Claude credential. Add \`CLAUDE_CODE_OAUTH_TOKEN\` or \`ANTHROPIC_API_KEY\` to this repository's Actions secrets."

# Exact match: the API also returns branches that only start with this name.
tip() { gh api "repos/$REPO/git/matching-refs/heads/$1" --jq ".[] | select(.ref == \"refs/heads/$1\") | .object.sha"; }
start=$(tip "$branch")

if [ "$mode" = build ]; then
  plan=$(gh api --paginate "repos/$REPO/issues/$ISSUE/comments?per_page=100" \
    --jq '.[] | select(.user.login == "github-actions[bot]" and (.body | contains("<!-- factory:plan "))) | .created_at + " " + (.body | capture("<!-- factory:plan (?<sha>[0-9a-f]+) -->").sha)' | tail -n 1)
  read -r planned_at planned_sha <<<"$plan"
  if [ -z "$planned_at" ] || [ -z "$start" ]; then
    refuse "There is no plan to approve yet. Comment \`/plan\` to get one."
  fi
  # The approval may have waited behind a revision that was still running.
  if [[ "$COMMENT_AT" < "$planned_at" ]]; then
    refuse "The plan changed after you approved it. Read the new one, then comment \`/approve\` again."
  fi
  # Building moves the branch on, but the plan on it has to be the one the person was shown.
  for file in spec design; do
    path="repos/$REPO/contents/docs/specs/issue-$ISSUE/$file.md"
    shown=$(gh api "$path?ref=$planned_sha" --jq .sha)
    current=$(gh api "$path?ref=$start" --jq .sha)
    [ "$shown" = "$current" ] ||
      refuse "The plan on the branch is not the one shown here, so nothing was started. Comment \`/plan\` to see it as it is now."
  done
fi

if [ "$mode" = fix ] && [ -z "$start" ]; then refuse "The branch \`$branch\` is gone, so there is nothing to fix."; fi
[ -n "$start" ] || start=$(tip "$DEFAULT_BRANCH")

if [ "$mode" = plan ]; then
  say "Writing a plan. [Follow the run]($RUN_URL)."
elif [ "$mode" = fix ]; then
  say "Working on the fix. [Follow the run]($RUN_URL)."
else
  say "Building the approved plan (\`${start:0:7}\`). [Follow the run]($RUN_URL)."
fi

{
  echo "mode=$mode"
  echo "issue=$ISSUE"
  echo "thread=$thread"
  echo "branch=$branch"
  echo "start=$start"
} >>"$GITHUB_OUTPUT"
