#!/usr/bin/env bash
# Tests fixes of a pull request. Started by run.sh.
# shellcheck source=tests/lib.sh
source "$(dirname "$0")/lib.sh"

# --- fixes
begin "fix is proven and pushed"; built; FAKE_CHECKS="touch \$FAKE/again" FAKE_FINAL=$FOUND FAKE_WORK="$FIXED $OK" whole
check skill has "$FAKE/claude.args" "fix-build docs/specs/issue-7"; check pushed has <(git -C "$work/remote.git" show factory/issue-7:code.txt) tidy; check told has "$FAKE/comments.sent" "**Fixed.**"; check what has "$FAKE/comments.sent" Tidied; check proof has "$FAKE/comments.sent" "2 of 3 criteria proven"
check verdict has "$FAKE/comments.sent" "Does what the issue asks."; check CI has "$FAKE/ci.sent" "factory/issue-7"; check "same checks" [ ! -e "$FAKE/again" ]; no_pr
begin "fix that breaks a criterion"; built; FAKE_WORK="echo other >code.txt; git commit -qam x; echo ready >\$OUT/status; $OK" whole
check "not pushed" is "$(remote_tip factory/issue-7)" "$START"; check told has "$FAKE/comments.sent" "has not changed"; check which has "$FAKE/comments.sent" "Does not work"
begin "fix that needs an answer"; built; FAKE_WORK="echo x >>code.txt; git commit -qam x; echo blocked >\$OUT/status; echo 'AC-1 says otherwise' >\$OUT/comment.md; $OK" whole
check "not pushed" is "$(remote_tip factory/issue-7)" "$START"; check told has "$FAKE/comments.sent" "AC-1 says otherwise"
begin "fix that changes the checks itself"; built; FAKE_WORK="echo >>tests/issue7; $FIXED $OK" whole
check "not pushed" is "$(remote_tip factory/issue-7)" "$START"; check told has "$FAKE/comments.sent" "changed the checks"
begin "fix of the checks"; built; FAKE_CHECKS="cp \$OUT/review.md \$FAKE/told; ${CHECKS_OK/AC-2/AC-2 better}" FAKE_WORK="echo 'AC-2 is too weak' >\$OUT/checks-wrong.md; echo ready >\$OUT/status; echo 'Better tests' >\$OUT/comment.md; $OK" whole
check "writer was told" has "$FAKE/told" "too weak"; check reviewed [ -e "$FAKE/claude.args.review" ]; check pushed has <(git -C "$work/remote.git" show factory/issue-7:tests/issue7) better; check told has "$FAKE/comments.sent" "Better tests"; check warned has "$FAKE/comments.sent" "were written again"; check "not rejected" lacks <(git -C "$work/remote.git" show factory/issue-7:docs/specs/issue-7/checks.json) rejected
begin "fix of the checks fails"; built; FAKE_CHECKS=$CHECKS_OK FAKE_REVIEW=$FIX FAKE_WORK="echo 'Drop AC-2' >\$OUT/checks-wrong.md; $FIXED $OK" whole
check "not pushed" is "$(remote_tip factory/issue-7)" "$START"; check told has "$FAKE/comments.sent" "Nothing was fixed"
begin "fix after the plan changed"; built; git switch -q --detach "$START"; echo more >>docs/specs/issue-7/spec.md; git commit -qam replan; git push -q origin HEAD:factory/issue-7; START=$(git rev-parse HEAD)
FAKE_WORK="touch \$FAKE/worked; $FIXED $OK" whole; check "not started" [ ! -e "$FAKE/worked" ]; check told has "$FAKE/comments.sent" "plan changed after this was built"
begin "project without a check script"; MODE=build; FAKE_WORK="$BUILD $OK" whole
check PR has "$FAKE/pr.sent" "Not proven"
