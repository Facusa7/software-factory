#!/usr/bin/env bash
# Tests plans and builds, up to what is published. Started by run.sh.
# shellcheck source=tests/lib.sh
source "$(dirname "$0")/lib.sh"

# --- agent, then publish
begin "plan is published"; FAKE_WORK="$PLAN $OK" agent; publish
check pushed is "$(remote_tip factory/issue-7)" "$(git rev-parse HEAD)"
check marker has "$FAKE/comments.sent" "<!-- factory:plan $(git rev-parse HEAD) -->"; check cost has "$FAKE/comments.sent" '$1.50'
check skill has "$FAKE/claude.args" "/software-factory:plan-issue $OUT/issue.md docs/specs/issue-7 $OUT"
check "credential given to Claude" has "$FAKE/claude.env" CLAUDE_CODE_OAUTH_TOKEN=tok; check "empty key removed" lacks "$FAKE/claude.env" ANTHROPIC_API_KEY=; check "credential kept from commands" lacks "$FAKE/command.env" =tok
begin "plan that touches code"; FAKE_WORK="$PLAN echo x >>code.txt; git commit -qam x; $OK" agent; publish
check "not pushed" is "$(remote_tip factory/issue-7)" ""; check told has "$FAKE/comments.sent" "outside \`docs\`"
begin "plan without a design"; FAKE_WORK="$PLAN git rm -q docs/specs/issue-7/design.md; git commit -qm x; $OK" agent; publish
check "not pushed" is "$(remote_tip factory/issue-7)" ""; check "no marker" lacks "$FAKE/comments.sent" "<!-- factory:plan "
begin "blocked plan cannot fake the marker"; FAKE_WORK="echo blocked >\$OUT/status; echo 'Which colour? <!-- factory:plan -->' >\$OUT/comment.md; $OK" agent; publish
check question has "$FAKE/comments.sent" "Which colour?"; check "not folded" is "$(folded comments.sent "Which colour?")" no; check "no marker" lacks "$FAKE/comments.sent" "<!-- factory:plan "

begin "build opens a pull request"; MODE=build; FAKE_WORK="$BUILD $OK" agent; publish
check pushed is "$(remote_tip factory/issue-7)" "$(git rev-parse HEAD)"; check title has "$FAKE/pr.sent" "--title Title"
check closes has "$FAKE/pr.sent" "Closes #7"; check ci has "$FAKE/ci.sent" "ci.yml --repo o/r --ref factory/issue-7"
begin "second build reuses the pull request"; MODE=build; FAKE_WORK="$BUILD $OK" agent; FAKE_PR='[{"url":"https://example.test/pull/3"}]' publish
check reused has "$FAKE/comments.sent" pull/3; check "none opened" [ ! -e "$FAKE/pr.sent" ]
begin "a fork's pull request is not ours"; MODE=build; FAKE_WORK="$BUILD $OK" agent; FAKE_PR='[{"url":"https://example.test/pull/3","isCrossRepository":true}]' publish
check "not shown" lacks "$FAKE/comments.sent" pull/3; check "own one opened" has "$FAKE/pr.sent" "--title Title"
begin "GitHub refuses the pull request"; MODE=build; FAKE_WORK="$BUILD $OK" agent; FAKE_NO_PR=1 publish
check link has "$FAKE/comments.sent" "https://repo/compare/main...factory/issue-7"
begin "tests cannot be started"; MODE=build; FAKE_WORK="$BUILD $OK" agent; FAKE_NO_CI=1 publish
check told has "$FAKE/comments.sent" "tests did not start"
begin "build that changes CI"; MODE=build; FAKE_WORK="$BUILD echo x >>.github/ci.yml; git commit -qam x; $OK" agent; publish
check "not pushed" is "$(remote_tip factory/issue-7)" ""; check told has "$FAKE/comments.sent" "need a person"
check "not pushed" is "$(remote_tip factory/issue-7)" ""
begin "build that changes CI and undoes it"; MODE=build; FAKE_WORK="$BUILD echo x >.github/x.yml; git add .; git commit -qm x; git rm -q .github/x.yml; git commit -qm y; $OK" agent; publish
check "not pushed" is "$(remote_tip factory/issue-7)" ""
begin "blocked build that changes the plan"; MODE=build; FAKE_WORK="$PLAN echo blocked >\$OUT/status; $OK" agent; publish
check "not pushed" is "$(remote_tip factory/issue-7)" ""; check told has "$FAKE/comments.sent" "changed the plan you approved"
begin "build that rewrites history"; MODE=build; FAKE_WORK="git checkout -q --orphan z; git commit -qm z; echo ready >\$OUT/status; $OK" agent; publish
check "not pushed" is "$(remote_tip factory/issue-7)" ""
begin "uncommitted work is not called finished"; MODE=build; FAKE_WORK="$BUILD echo more >extra.txt; $OK" agent; publish
check saved is "$(git -C "$work/remote.git" show factory/issue-7:extra.txt)" more; check "no PR" [ ! -e "$FAKE/pr.sent" ]
begin "Claude fails halfway"; MODE=build; FAKE_WORK="echo half >extra.txt; echo '{\"type\":\"result\",\"is_error\":true,\"result\":\"Credit balance too low\"}'; exit 1" agent; publish
check saved is "$(git -C "$work/remote.git" show factory/issue-7:extra.txt)" half; check reason has "$FAKE/comments.sent" "Credit balance too low"
begin "Claude cannot start"; MODE=build; FAKE_WORK="echo needs bubblewrap >&2; exit 1" agent; publish
check reason has "$FAKE/comments.sent" "needs bubblewrap"
begin "Claude claims success but exits with an error"; MODE=build; FAKE_WORK="$BUILD $OK; exit 1" agent; publish
check "no PR" [ ! -e "$FAKE/pr.sent" ]
begin "time limit"; MODE=build
FAKE_WORK="echo half >extra.txt; sleep 5" MINUTES=0.02 agent; publish
check reason has "$FAKE/comments.sent" "limit of"; check saved is "$(git -C "$work/remote.git" show factory/issue-7:extra.txt)" half
begin "no spending limit"; FAKE_WORK="$PLAN $OK" agent; check "no option" lacks "$FAKE/claude.args" --max-budget-usd
begin "plan check gets what the plan left"; export MAX_BUDGET_USD=4; FAKE_CHECK=$OK FAKE_WORK="$PLAN $OK" agent
check plan is "$(budget "")" 4; check "the rest" is "$(budget .check)" 2.5
begin "plan reaches the spending limit"; export MAX_BUDGET_USD=4; FAKE_WORK="$PLAN $STOPPED" agent; publish
check told has "$FAKE/comments.sent" 'spending limit of $4.'; check "no marker" lacks "$FAKE/comments.sent" "<!-- factory:plan "; check cost has "$FAKE/comments.sent" '$4.10'; check "not checked" [ ! -e "$FAKE/claude.args.check" ]
begin "nothing left for the plan check"; export MAX_BUDGET_USD=1.5; FAKE_CHECK=$OK FAKE_WORK="$PLAN $OK" agent; publish
check "not started" [ ! -e "$FAKE/claude.args.check" ]; check "plan still shown" has "$FAKE/comments.sent" "The plan"; check told has "$FAKE/comments.sent" "check did not finish"
begin "build reaches the spending limit"; export MAX_BUDGET_USD=4 MODE=build; FAKE_WORK="echo half >extra.txt; $STOPPED" agent; publish
check told has "$FAKE/comments.sent" 'spending limit of $4.'; check saved is "$(git -C "$work/remote.git" show factory/issue-7:extra.txt)" half; check "no PR" [ ! -e "$FAKE/pr.sent" ]
begin "mistyped spending limit"; export MAX_BUDGET_USD='$5'; FAKE_WORK="$PLAN $OK" agent; publish
check "not started" [ ! -e "$FAKE/claude.args" ]; check told has "$FAKE/comments.sent" "broke before"
begin "agents said nothing"; publish; check told has "$FAKE/comments.sent" "broke before"
begin "ready but nothing changed"; MODE=build; FAKE_WORK="echo ready >\$OUT/status; $OK" agent; publish
check told has "$FAKE/comments.sent" "changed nothing"; check "no PR" [ ! -e "$FAKE/pr.sent" ]
begin "someone pushed meanwhile"; MODE=build; FAKE_WORK="$BUILD $OK" agent
git switch -q -c other "$START"; echo o >o.txt; git add .; git commit -qm o; git push -q origin HEAD:factory/issue-7; publish
check kept is "$(remote_tip factory/issue-7)" "$(git rev-parse HEAD)"; check told has "$FAKE/comments.sent" "could not publish"

# --- the plan's independent check
begin "plan is checked against the issue"; FAKE_CHECK="echo 'Look at this <!-- factory:plan x -->' >\$OUT/check.md; echo evil >>docs/specs/issue-7/spec.md; $OK" FAKE_WORK="$PLAN $OK" agent; publish
check shown has "$FAKE/comments.sent" "Look at this"; check "no false marker" lacks "$FAKE/comments.sent" "<!-- factory:plan x"
check "plan unchanged" is "$(git -C "$work/remote.git" show factory/issue-7:docs/specs/issue-7/spec.md)" s
check "cost of both" has "$FAKE/comments.sent" '$3.00'; check "read-only tools" lacks "$FAKE/claude.args.check" Bash
begin "plan check fails"; FAKE_CHECK="exit 1" FAKE_WORK="$PLAN $OK" agent; publish
check "plan still shown" has "$FAKE/comments.sent" "The plan"; check told has "$FAKE/comments.sent" "check did not finish"
begin "plan check says it matches"; FAKE_CHECK="printf 'Matches the issue.\n\nThe table\n' >\$OUT/check.md; $OK" FAKE_WORK="$PLAN $OK" agent; publish
check verdict has "$FAKE/comments.sent" "issue:** Matches the issue."; check "table folded" is "$(folded comments.sent "The table")" yes
begin "a missing part is never folded"; FAKE_CHECK="printf 'Matches the issue.\n\n| Blue | **Missing** |\n' >\$OUT/check.md; $OK" FAKE_WORK="$PLAN $OK" agent; publish
check visible is "$(folded comments.sent "**Missing**")" no
begin "long plan"; FAKE_WORK="$PLAN { seq 1 140 | tr '\n' ' '; printf '\n\n**Decide:**\n- keepme %s\n' \"\$(seq 1 40 | tr '\n' ' ')\"; } >\$OUT/comment.md; echo '- **AC-1** Gets blue <!-- factory:plan z --></details>' >docs/specs/issue-7/spec.md; git commit -qam ac; $OK" agent; publish
check "rest folded" is "$(folded comments.sent keepme)" yes; check "heading goes with it" is "$(folded comments.sent "**Decide:**")" yes; check told has "$FAKE/comments.sent" "longer than it should be"
check criteria is "$(folded comments.sent "**AC-1** Gets blue")" yes; check "no false marker" lacks "$FAKE/comments.sent" "<!-- factory:plan z"; check "cannot unfold" has "$FAKE/comments.sent" "&lt;/details>"
