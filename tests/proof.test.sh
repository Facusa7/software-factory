#!/usr/bin/env bash
# Tests checks before the code, and the proof. Started by run.sh.
# shellcheck source=tests/lib.sh
source "$(dirname "$0")/lib.sh"

# --- checks before the code, and the proof

begin "proven build"; project; FAKE_CHECKS=$CHECKS_OK FAKE_WORK="$BUILD $OK" whole
check PR has "$FAKE/pr.sent" "2 of 3 criteria proven by tests, 1 to check by hand"; check before has "$FAKE/pr.sent" "Gets new | Failed | Passed | Works now"
check same has "$FAKE/pr.sent" "Keeps code | Passed | Passed | Still works"; check manual is "$(folded pr.sent "Check AC-3 by hand: Open it")" no; check comment has "$FAKE/comments.sent" "2 of 3 criteria proven"; check "comment is short" lacks "$FAKE/comments.sent" "Works now"
check "table folded" is "$(folded pr.sent "Gets new |")" yes; check "missing review shown" is "$(folded pr.sent "No code reviewer looked")" no; check "cost folded" is "$(folded pr.sent '$3.00')" yes
begin "reviewed build"; project; FAKE_CHECKS=$CHECKS_OK FAKE_WORK="$BUILD echo '- Look at the logo' >\$OUT/attention.md; echo '12 passed' >\$OUT/details.md; echo '$REVIEWED'; $OK" whole
check "no complaint" lacks "$FAKE/pr.sent" "No code reviewer"; check attention is "$(folded pr.sent "Look at the logo")" no; check details is "$(folded pr.sent "12 passed")" yes
begin "existing pull request gets the report as a comment"; project; FAKE_CHECKS=$CHECKS_OK FAKE_PR='[{"url":"https://example.test/pull/3"}]' FAKE_WORK="$BUILD $OK" whole
check report has "$FAKE/comments.sent" "Works now"
begin "feature does not work"; project; FAKE_CHECKS=$CHECKS_OK FAKE_WORK="${BUILD/new/other} $OK" whole
no_pr; check told is "$(folded comments.sent "Does not work")" no; check "only what failed" is "$(folded comments.sent "Keeps code |")" yes; check pushed is "$(remote_tip factory/issue-7)" "$(git rev-parse HEAD)"
begin "build breaks what worked"; project; FAKE_CHECKS=$CHECKS_OK FAKE_WORK="echo new >code.txt; git commit -qam x; echo ready >\$OUT/status; $OK" whole
no_pr; check told has "$FAKE/comments.sent" "Keeps code | Passed | Failed"
begin "check that always passes"; project; FAKE_CHECKS="${CHECKS_OK/AC-1\\tnew/AC-1\\tcode}" FAKE_WORK="$BUILD $OK" whole
no_pr; check told has "$FAKE/comments.sent" "already passes on the old code"; check "not built" [ ! -e "$FAKE/claude.args" ]
begin "criterion without a check"; project; FAKE_CHECKS="${CHECKS_OK/AC-1\\tnew\\n/}" FAKE_WORK="$BUILD $OK" whole
no_pr; check told has "$FAKE/comments.sent" "AC-1 has no test that ran"; check "not built" [ ! -e "$FAKE/claude.args" ]
begin "criterion left off the list"; project; FAKE_CHECKS="${CHECKS_OK/\"AC-1\":{\"kind\":\"new\"\},/}" FAKE_WORK="$BUILD $OK" whole
no_pr; check told has "$FAKE/comments.sent" "AC-1 has no kind"
begin "build changes a check"; project; FAKE_CHECKS=$CHECKS_OK FAKE_WORK="printf 'AC-1\tcode\nAC-2\tcode\n' >tests/issue7; git commit -qam cheat; echo ready >\$OUT/status; $OK" whole
no_pr; check told has "$FAKE/comments.sent" "changed the checks"; check restored has <(git -C "$work/remote.git" show factory/issue-7:tests/issue7) new
begin "verify refuses changed checks by itself"; project; FAKE_CHECKS=$CHECKS_OK FAKE_WORK="$BUILD $OK" agent
printf 'AC-1\tcode\n' >tests/issue7; git commit -qam cheat; git bundle create -q "$OUT/factory.bundle" "$START..HEAD"; verify; publish
no_pr; check told has "$FAKE/comments.sent" "they prove nothing"
begin "checks that contain the feature"; project; FAKE_CHECKS="echo new >>code.txt; $CHECKS_OK" FAKE_WORK="touch \$FAKE/built; $BUILD $OK" whole
no_pr; check told has "$FAKE/comments.sent" "not a test: code.txt"; check "not built" [ ! -e "$FAKE/built" ]
begin "checks that change an existing test"; project; FAKE_CHECKS="echo x >tests/old; $CHECKS_OK" FAKE_WORK="$BUILD $OK" whole
no_pr; check told has "$FAKE/comments.sent" "existing file: tests/old"
begin "checks cannot be written"; project; FAKE_CHECKS="echo blocked >\$OUT/status; echo 'AC-1 contradicts AC-2' >\$OUT/comment.md; $OK" FAKE_WORK="touch \$FAKE/built; $BUILD $OK" whole
no_pr; check told has "$FAKE/comments.sent" "AC-1 contradicts AC-2"; check "not built" [ ! -e "$FAKE/built" ]
begin "verify job never reported"; project; FAKE_CHECKS=$CHECKS_OK FAKE_WORK="$BUILD $OK" agent; publish
no_pr; check told has "$FAKE/comments.sent" "checks could not be run"
begin "second build uses the same checks and compares with main"; project; FAKE_CHECKS=$CHECKS_OK FAKE_WORK="echo new >>code.txt; git commit -qam x; echo blocked >\$OUT/status; $OK" whole
no_pr; git fetch -q; START=$(git rev-parse origin/factory/issue-7); rm "$OUT"/*; FAKE_CHECKS="touch \$FAKE/again" FAKE_WORK="echo more >>code.txt; git commit -qam y; echo ready >\$OUT/status; $OK" whole
check "not rewritten" [ ! -e "$FAKE/again" ]; check proven has "$FAKE/pr.sent" "Gets new | Failed | Passed | Works now"
begin "changed plan gets new checks"; project; FAKE_CHECKS=$CHECKS_OK FAKE_WORK="echo blocked >\$OUT/status; $OK" whole
git fetch -q; git switch -q --detach origin/factory/issue-7; echo more >>docs/specs/issue-7/spec.md; git commit -qam replan; git push -q origin HEAD:factory/issue-7; START=$(git rev-parse HEAD)
FAKE_CHECKS="echo >>tests/issue7b; $CHECKS_OK" FAKE_WORK="$BUILD $OK" agent
check rewritten has "$FAKE/claude.args.checks" write-checks; check "both files kept" has docs/specs/issue-7/checks.json tests/issue7b; check "and the old" has docs/specs/issue-7/checks.json '"tests/issue7"'
begin "everything is checked by hand"; project; sed -i 1,2d docs/specs/issue-7/spec.md; git commit -qam x; git push -q origin HEAD:main HEAD:factory/issue-7; START=$(git rev-parse HEAD)
FAKE_CHECKS="echo '{\"criteria\":{\"AC-3\":{\"kind\":\"manual\",\"how\":\"Look\"}}}' >docs/specs/issue-7/checks.json; echo ready >\$OUT/status; $OK" FAKE_WORK="$BUILD $OK" whole
check PR has "$FAKE/pr.sent" "0 of 1 criteria proven by tests, 1 to check by hand"
begin "wrong test is written again"; project; FAKE_CHECKS="cat \$OUT/review.md >>\$FAKE/told; echo x >>\$FAKE/written; $CHECKS_OK" FAKE_REVIEW="if [ -e \$FAKE/seen ]; then echo ready >\$OUT/status; $OK; else touch \$FAKE/seen; $FIX; fi" FAKE_WORK="$BUILD $OK" whole
check "written twice" is "$(wc -l <"$FAKE/written" | tr -d ' ')" 2; check "writer was told" has "$FAKE/told" "should be 4001"; check PR has "$FAKE/pr.sent" "2 of 3 criteria proven"
check "reviewer cannot change tests" lacks tests/issue7 evil; check "or add files" [ ! -e evil.txt ]; check "read-only tools" lacks "$FAKE/claude.args.review" Bash
begin "smaller gaps reach the person"; project; FAKE_CHECKS=$CHECKS_OK FAKE_REVIEW="echo 'Colour is not tested' >\$OUT/notes.md; echo ready >\$OUT/status; $OK" FAKE_WORK="$BUILD $OK" whole
check PR is "$(folded pr.sent "Colour is not tested")" yes
begin "later round knows the earlier points"; project; FAKE_CHECKS=$CHECKS_OK FAKE_REVIEW="cat \$OUT/earlier-review.md >>\$FAKE/earlier 2>/dev/null; if [ -s \$FAKE/earlier ]; then echo ready >\$OUT/status; $OK; else $FIX; fi" FAKE_WORK="$BUILD $OK" whole
check told has "$FAKE/earlier" "should be 4001"; check PR has "$FAKE/pr.sent" "criteria proven"
begin "writer can undo a change to an existing test"; project; FAKE_CHECKS="if [ -s \$OUT/review.md ]; then echo t >tests/old; else echo x >tests/old; fi; $CHECKS_OK" FAKE_WORK="$BUILD $OK" whole
check PR has "$FAKE/pr.sent" "criteria proven"; check restored is "$(cat tests/old)" t
begin "tests stay wrong"; project; FAKE_CHECKS="echo x >>\$FAKE/written; $CHECKS_OK" FAKE_REVIEW=$FIX FAKE_WORK="touch \$FAKE/built; $BUILD $OK" whole
no_pr; check "three attempts" is "$(wc -l <"$FAKE/written" | tr -d ' ')" 3; check told has "$FAKE/comments.sent" "should be 4001"; check "not built" [ ! -e "$FAKE/built" ]; check "nothing pushed" is "$(remote_tip factory/issue-7)" "$START"
begin "the plan itself is wrong"; project; FAKE_CHECKS=$CHECKS_OK FAKE_REVIEW="echo blocked >\$OUT/status; echo 'AC-1 says 2 but 3999 + 2 is 4001' >\$OUT/comment.md; $OK" FAKE_WORK="touch \$FAKE/built; $BUILD $OK" whole
no_pr; check told has "$FAKE/comments.sent" "3999 + 2 is 4001"; check "not built" [ ! -e "$FAKE/built" ]
begin "all sessions of a build share one spending limit"; project; export MAX_BUDGET_USD=6; FAKE_CHECKS=$CHECKS_OK FAKE_REVIEW="echo ready >\$OUT/status; $OK" FAKE_WORK="$BUILD $OK" whole
check tests is "$(budget .checks)" 6; check review is "$(budget .review)" 4.5; check build is "$(budget "")" 3; check PR has "$FAKE/pr.sent" '$4.50'
begin "tests use up the spending limit"; project; export MAX_BUDGET_USD=4; FAKE_CHECKS=$CHECKS_OK FAKE_REVIEW=$FIX FAKE_WORK="touch \$FAKE/built; $BUILD $OK" whole
no_pr; check told has "$FAKE/comments.sent" 'spending limit of $4.'; check "not built" [ ! -e "$FAKE/built" ]; check "nothing pushed" is "$(remote_tip factory/issue-7)" "$START"
begin "reviewer fails"; project; FAKE_CHECKS=$CHECKS_OK FAKE_REVIEW="exit 1" FAKE_WORK="touch \$FAKE/built; $BUILD $OK" whole
no_pr; check told has "$FAKE/comments.sent" "could not be reviewed"; check "not built" [ ! -e "$FAKE/built" ]
begin "a range is not a criterion"; project; printf -- '- **AC-1** a\n- **AC-2** b\n- **AC-3** c\n' >docs/specs/issue-7/spec.md; git commit -qam x; git push -q origin HEAD:main HEAD:factory/issue-7; START=$(git rev-parse HEAD)
FAKE_CHECKS="printf 'AC-1_to_AC-3\tnew\n' >tests/issue7; echo '{\"criteria\":{\"AC-1\":{\"kind\":\"new\"},\"AC-2\":{\"kind\":\"new\"},\"AC-3\":{\"kind\":\"new\"}}}' >docs/specs/issue-7/checks.json; echo ready >\$OUT/status; $OK" FAKE_WORK="$BUILD $OK" whole
no_pr; check told has "$FAKE/comments.sent" "AC-2 has no test that ran"; check "others are fine" lacks "$FAKE/comments.sent" "AC-1 has"
begin "build finds the tests wrong"; project; FAKE_CHECKS=$CHECKS_OK FAKE_WORK="echo new >>code.txt; git commit -qam x; echo blocked >\$OUT/status; echo 'AC-1 is off by one' >\$OUT/checks-wrong.md; $OK" whole
no_pr; check told has "$FAKE/comments.sent" "written and reviewed again"; git fetch -q; START=$(git rev-parse origin/factory/issue-7)
OUT="$work/out2"; mkdir "$OUT"
FAKE_CHECKS="cp \$OUT/review.md \$FAKE/told; $CHECKS_OK" FAKE_WORK="echo more >>code.txt; git commit -qam y; echo ready >\$OUT/status; $OK" whole
check "writer was told" has "$FAKE/told" "off by one"; check "proven against the code before both builds" has "$FAKE/pr.sent" "Gets new | Failed | Passed | Works now"; check "no longer rejected" lacks docs/specs/issue-7/checks.json rejected
begin "the proof does not rely on the early check"; mkdir -p "$work/p" "$PROOF"; printf -- '- **AC-1** a\n- **AC-2** b\n- **AC-3** c\n' >"$work/p/spec.md"; echo '{"criteria":{"AC-1":{"kind":"new"},"AC-2":{"kind":"new"}}}' >"$work/p/checks.json"
printf 'passed\tAC-1 x\n' | tee "$work/p/before.tsv" >"$work/p/after.tsv"; node "$root/actions/verify/proof.mjs" "$work/p" "$PROOF" 0 ""
check "always passes" has "$PROOF/proof.md" "passed before the change too"; check "never ran" has "$PROOF/proof.md" "did not run"; check "not listed" has "$PROOF/proof.md" "No check"; check "whole table" has "$PROOF/table.md" "AC-3"; check verdict has "$PROOF/verdict" unproven
