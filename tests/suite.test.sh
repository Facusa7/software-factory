#!/usr/bin/env bash
# Tests all the project's tests, and the final check. Started by run.sh.
# shellcheck source=tests/lib.sh
source "$(dirname "$0")/lib.sh"

begin "all tests pass"; project; with_suite; FAKE_CHECKS=$SUITE FAKE_WORK="$BUILD $OK" whole
check PR has "$FAKE/pr.sent" "✅ **3 of 3 criteria proven"; check told is "$(folded pr.sent "All the project's tests pass on the new code, and no existing test")" no
begin "all tests pass, but one was changed"; project; with_suite; FAKE_CHECKS=$SUITE FAKE_WORK="echo y >tests/old; $BUILD $OK" whole
check PR has "$FAKE/pr.sent" "2 of 3 criteria proven by tests, 1 to check by hand"; check told has "$FAKE/pr.sent" "changed some that already existed"
begin "another test breaks"; project; with_suite; FAKE_CHECKS=$CHECKS_OK FAKE_FINAL="$OK" FAKE_WORK="echo broken >>code.txt; $BUILD $OK" whole
no_pr; check told is "$(folded comments.sent "own tests fail")" no; check "no final check" [ ! -e "$FAKE/claude.args.final" ]
begin "suite without a script"; project; FAKE_CHECKS=$SUITE FAKE_WORK="$BUILD $OK" whole
no_pr; check told has "$FAKE/comments.sent" "has no \`.github/factory/run-all.sh\`"
begin "text search is counted apart"; project; FAKE_CHECKS=${CHECKS_OK/'"kind":"new"'/'"kind":"new","by":"text"'} FAKE_WORK="$BUILD $OK" whole
check PR has "$FAKE/pr.sent" "1 of 3 criteria proven by tests, 1 only by searching the files, 1 to check by hand"; check row has "$FAKE/pr.sent" "Only searched for in the files"

# --- the final check
begin "final check is shown"; project; FAKE_CHECKS=$CHECKS_OK FAKE_FINAL="cp \$OUT/changes.diff \$OUT/proof.md \$FAKE; $FOUND" FAKE_WORK="$BUILD $OK" whole
check verdict is "$(folded pr.sent "issue:** Does what the issue asks.")" no; check finding is "$(folded pr.sent "unused word")" no; check "how to fix" has "$FAKE/pr.sent" 'comment `/fix`'; check table is "$(folded pr.sent "The table")" yes; check "cost of all" has "$FAKE/pr.sent" '$4.50'
check "saw the change" has "$FAKE/changes.diff" "+new"; check "not the plan" lacks "$FAKE/changes.diff" checks.json; check "saw the proof" has "$FAKE/proof.md" "Works now"; check "read-only tools" lacks "$FAKE/claude.args.final" Bash
check "changed nothing" lacks <(git -C "$work/remote.git" show factory/issue-7:code.txt) evil; check "no false marker" lacks "$FAKE/pr.sent" "<!-- factory:plan"
begin "final check never hides a missing part"; project; FAKE_CHECKS=$CHECKS_OK FAKE_FINAL="printf 'Does what the issue asks.\n\n| Blue | **Missing** |\n' >\$OUT/check.md; $OK" FAKE_WORK="$BUILD $OK" whole
check visible is "$(folded pr.sent "**Missing**")" no
begin "final check fails"; project; FAKE_CHECKS=$CHECKS_OK FAKE_FINAL="echo half >\$OUT/check.md; exit 1" FAKE_WORK="$BUILD $OK" whole
check "still a PR" has "$FAKE/pr.sent" "final check did not finish"; check "not half of it" lacks "$FAKE/pr.sent" "Compared with"
begin "final check shares the spending limit"; project; export MAX_BUDGET_USD=6; FAKE_CHECKS=$CHECKS_OK FAKE_FINAL=$OK FAKE_WORK="$BUILD $OK" whole; check rest is "$(budget .final)" 3
begin "no final check with the agents' own settings"; project; FAKE_CHECKS=$CHECKS_OK FAKE_FINAL=$OK FAKE_WORK="mkdir .claude; echo {} >.claude/settings.json; git add .; $BUILD $OK" whole
check "not started" [ ! -e "$FAKE/claude.args.final" ]; no_pr
begin "final check without a check script"; MODE=build; FAKE_FINAL=$FOUND FAKE_WORK="$BUILD $OK" whole; check verdict has "$FAKE/pr.sent" "Does what the issue asks."
