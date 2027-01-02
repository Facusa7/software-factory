# Shared by the test files: real git repositories, and stand-ins for GitHub and Claude.
# shellcheck shell=bash disable=SC2034
set -uo pipefail
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
export PATH="$root/tests/bin:$PATH" GIT_CONFIG_GLOBAL=/dev/null
passed=0 failures=0
trap 'echo "$passed $failures" >"$TOTALS"' EXIT

check() { # description, command...
  local what=$1; shift
  if "$@"; then passed=$((passed + 1)); else failures=$((failures + 1)); echo "FAILED: $name: $what"; fi
}
has() { grep -qF -- "$2" "$1" 2>/dev/null; }
lacks() { ! has "$@"; }
is() { [ "$1" = "$2" ]; }
folded() { # file, text: is its first appearance inside a folded part?
  awk -v t="$2" '/^<details>/ { d = 1 } /^<\/details>/ { d = 0 } index($0, t) { print d ? "yes" : "no"; exit }' "$FAKE/$1"
}
remote_tip() { git -C "$work/remote.git" rev-parse --verify --quiet "refs/heads/$1"; }

begin() { # test name: fresh remote and clone, default settings
  name=$1
  work=$(mktemp -d)
  export FAKE="$work/fake" OUT="$work/out" PROOF="$work/proof" FACTORY_SCREENSHOTS="$work/shots" GITHUB_OUTPUT="$work/output"
  mkdir -p "$FAKE" "$OUT"; : >"$GITHUB_OUTPUT"; : >"$FAKE/comments.sent"
  git init --quiet --bare -b main "$work/remote.git"
  git clone --quiet "$work/remote.git" "$work/repo" 2>/dev/null
  cd "$work/repo" || exit 1
  git config user.name t; git config user.email t@example.test
  mkdir -p docs .github; echo code >code.txt; echo ci >.github/ci.yml
  git add . && git commit --quiet -m start && git push --quiet origin HEAD:main
  export START; START=$(git rev-parse HEAD)
  export REPO=o/r ISSUE=7 DEFAULT_BRANCH=main PERSON=ana RUN_URL=https://run REPO_URL=https://repo
  export THREAD=7 IS_PR=false CHECK="$work/check"
  export HAS_CREDENTIALS=true COMMENT_BODY='' COMMENT_AT='' FAKE_PERMISSION=admin
  export BRANCH=factory/issue-7 MODE=plan MINUTES=1 MODEL='' MAX_BUDGET_USD='' CI_WORKFLOW=ci.yml ISSUE_TITLE='Issue title'
  export CLAUDE="$root/tests/bin/claude" CLAUDE_CODE_OAUTH_TOKEN=tok ANTHROPIC_API_KEY=''
  unset FAKE_FINAL FAKE_HEAD FAKE_HEAD_REPO FAKE_PR FAKE_NO_PR FAKE_NO_CI FAKE_CHECK FAKE_CHECKS FAKE_REVIEW
  echo '[{"ref":"refs/heads/main","object":{"sha":"mainsha"}}]' >"$FAKE/refs.json"
  echo '[]' >"$FAKE/comments.json"; echo '[]' >"$FAKE/pr-comments.json"
  export GITHUB_EVENT_PATH="$FAKE/event.json"
  echo '{"issue":{"number":7,"title":"T","body":"Do it <!-- secretly -->"}}' >"$GITHUB_EVENT_PATH"
}
route() { bash "$root/actions/route/route.sh" >"$work/log" 2>&1; }
agent() { bash "$root/actions/run-agent/run-agent.sh" >"$work/log" 2>&1; }
publish() { ( cd "$work" && rm -rf pub && git clone --quiet remote.git pub && cd pub && bash "$root/actions/publish/publish.sh" ) >"$work/log" 2>&1; }
planned() { # the branch and the plan comment exist
  echo '[{"ref":"refs/heads/factory/issue-7","object":{"sha":"plansha"}},{"ref":"refs/heads/factory/issue-77","object":{"sha":"othersha"}}]' >"$FAKE/refs.json"
  echo '[{"user":{"login":"github-actions[bot]"},"created_at":"2026-01-02T00:00:00Z","body":"x <!-- factory:plan abc123 -->"}]' >"$FAKE/comments.json"
}
OK='echo "{\"type\":\"result\",\"is_error\":false,\"total_cost_usd\":1.5}"'
PLAN='mkdir -p docs/specs/issue-7; echo s >docs/specs/issue-7/spec.md; echo d >docs/specs/issue-7/design.md; git add .; git commit -qm plan; echo ready >$OUT/status; echo "The plan" >$OUT/comment.md;'
BUILD='echo new >>code.txt; git commit -qam feature; echo ready >$OUT/status; echo Title >$OUT/title; echo "The build" >$OUT/comment.md;'

on_pr() { ISSUE=9 IS_PR=true route; }
# A budget of 4 with sessions of 1.50 each. STOPPED is how Claude reports that it reached its limit.
STOPPED='echo "{\"type\":\"result\",\"subtype\":\"error_max_budget_usd\",\"is_error\":false,\"total_cost_usd\":4.1}"'
budget() { grep -A1 -xF -- --max-budget-usd "$FAKE/claude.args$1" | tail -n 1; }
# The stand-in project: code.txt holds the features, and tests/<name> holds "criterion<tab>word that has to be in it".
project() {
  mkdir -p .github/factory tests docs/specs/issue-7
  printf '%s\n' 'while IFS=$(printf "\t") read -r id word; do grep -q "$word" code.txt && r=passed || r=failed; printf "%s\t%s\n" $r "$id x" >>"$2"; done < <(cat tests/issue7*)' >.github/factory/run-checks.sh
  printf -- '- **AC-1** Gets new\n- **AC-2** Keeps code\n- **AC-3** Looks good\n' >docs/specs/issue-7/spec.md; echo d >docs/specs/issue-7/design.md; echo t >tests/old
  git add .; git commit -qm project; git push -q origin HEAD:main HEAD:factory/issue-7; START=$(git rev-parse HEAD); MODE=build
}
verify() { # like the job: only when the agent job named the checks
  CHECKS=$(sed -n 's/^checks=//p' "$GITHUB_OUTPUT" | tail -n 1); [ -n "$CHECKS" ] || return 0
  ( cd "$work" && rm -rf ver && git clone -q remote.git ver && cd ver && CHECKS=$CHECKS bash "$root/actions/verify/verify.sh" ) >"$work/verify.log" 2>&1
}
final() { # like the job: only for a finished and proven result
  grep -q ready=true "$GITHUB_OUTPUT" || return 0
  [ ! -f "$PROOF/verdict" ] || [ "$(cat "$PROOF/verdict")" = proven ] || return 0
  ( cd "$work" && rm -rf fin && git clone -q remote.git fin && cd fin && git checkout -q "$START" && export RESULT="$OUT" && OUT=$CHECK bash "$root/actions/check-build/check-build.sh" ) >"$work/final.log" 2>&1
}
whole() { agent; verify; final; publish; }
REVIEWED='{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Agent","input":{"subagent_type":"software-factory:code-reviewer"}}]}}'
KINDS='{"criteria":{"AC-1":{"kind":"new"},"AC-2":{"kind":"unchanged"},"AC-3":{"kind":"manual","how":"Open it"}}}'
CHECKS_OK="printf 'AC-1\tnew\nAC-2\tcode\n' >tests/issue7; echo '$KINDS' >docs/specs/issue-7/checks.json; echo ready >\$OUT/status; $OK"
no_pr() { check "no PR" [ ! -e "$FAKE/pr.sent" ]; }
FIX="echo fix >\$OUT/status; echo 'AC-1 should be 4001' >\$OUT/review.md; echo evil >>tests/issue7; echo evil >evil.txt; $OK"
# A project that can run all its tests: they fail when code.txt has the word "broken".
with_suite() { echo '! grep -q broken code.txt' >.github/factory/run-all.sh; git add .; git commit -qm suite; git push -q origin HEAD:main HEAD:factory/issue-7; START=$(git rev-parse HEAD); }
SUITE=${CHECKS_OK/'"kind":"manual","how":"Open it"'/'"kind":"suite"'}
FOUND="printf 'Does what the issue asks. <!-- factory:plan x -->\n\nThe table\n' >\$OUT/check.md; echo '- code.txt: unused word' >\$OUT/findings.md; echo evil >code.txt; $OK"
built() { # an open pull request with a proven build; what the fix sends ends up in fresh files
  project; FAKE_CHECKS=$CHECKS_OK FAKE_WORK="$BUILD $OK" whole
  git fetch -q; START=$(git rev-parse origin/factory/issue-7); rm -rf "$OUT" "$PROOF" "$CHECK" "$FAKE"/claude.args*; : >"$FAKE/comments.sent"; : >"$GITHUB_OUTPUT"; rm -f "$FAKE/pr.sent" "$FAKE/ci.sent"
  MODE=fix THREAD=9; export FAKE_PR='[{"url":"https://example.test/pull/9"}]'
}
FIXED='echo tidy >>code.txt; git commit -qam tidy; echo ready >$OUT/status; echo "Tidied" >$OUT/comment.md;'
