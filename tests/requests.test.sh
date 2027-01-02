#!/usr/bin/env bash
# Tests who may ask for what, and what the agents get to read. Started by run.sh.
# shellcheck source=tests/lib.sh
source "$(dirname "$0")/lib.sh"

# --- route
begin "label starts a plan from main"; route
check mode has "$GITHUB_OUTPUT" mode=plan; check start has "$GITHUB_OUTPUT" start=mainsha
begin "revise continues the plan's branch"; planned; COMMENT_BODY='/revise use blue' route
check mode has "$GITHUB_OUTPUT" mode=plan; check start has "$GITHUB_OUTPUT" start=plansha
begin "approve builds the plan"; planned; COMMENT_BODY=$'/approve\r\n' COMMENT_AT=2026-01-03T00:00:00Z route
check mode has "$GITHUB_OUTPUT" mode=build; check start has "$GITHUB_OUTPUT" start=plansha
begin "plan changed on the branch since it was shown"; planned; FAKE_CHANGED=plansha COMMENT_BODY=/approve COMMENT_AT=2026-01-03T00:00:00Z route
check refused is "$(cat "$GITHUB_OUTPUT")" ""; check told has "$FAKE/comments.sent" "not the one shown here"
begin "approve without a plan"; COMMENT_BODY=/approve COMMENT_AT=2026-01-03T00:00:00Z route
check refused is "$(cat "$GITHUB_OUTPUT")" ""; check told has "$FAKE/comments.sent" "no plan to approve"
begin "approve of an older plan"; planned; COMMENT_BODY=/approve COMMENT_AT=2026-01-01T00:00:00Z route
check refused is "$(cat "$GITHUB_OUTPUT")" ""; check told has "$FAKE/comments.sent" "changed after you approved"
begin "approve with extra text"; planned; COMMENT_BODY='/approve but blue' COMMENT_AT=2026-01-03T00:00:00Z route
check refused is "$(cat "$GITHUB_OUTPUT")" ""; check told has "$FAKE/comments.sent" "no extra text"
begin "a person cannot fake the plan marker"; planned; sed -i 's/github-actions\[bot\]/mallory/' "$FAKE/comments.json"
COMMENT_BODY=/approve COMMENT_AT=2026-01-03T00:00:00Z route; check refused is "$(cat "$GITHUB_OUTPUT")" ""
begin "read access is not enough"; planned; FAKE_PERMISSION=read COMMENT_BODY=/approve COMMENT_AT=2026-01-03T00:00:00Z route
check refused is "$(cat "$GITHUB_OUTPUT")" ""; check silent is "$(cat "$FAKE/comments.sent")" ""
begin "fix on the pull request"; planned; COMMENT_BODY=$'/fix Remove x\r\nand y' on_pr
check mode has "$GITHUB_OUTPUT" mode=fix; check issue has "$GITHUB_OUTPUT" issue=7; check "answers on the pull request" has "$GITHUB_OUTPUT" thread=9; check start has "$GITHUB_OUTPUT" start=plansha
begin "fix on someone else's branch"; planned; FAKE_HEAD=feature/x COMMENT_BODY='/fix x' on_pr
check refused is "$(cat "$GITHUB_OUTPUT")" ""; check told has "$FAKE/comments.sent" "did not make this"
begin "fix on a fork's branch with our name"; planned; FAKE_HEAD_REPO=evil/r COMMENT_BODY='/fix x' on_pr; check refused is "$(cat "$GITHUB_OUTPUT")" ""
begin "fix without saying what"; planned; COMMENT_BODY=/fix on_pr; check refused is "$(cat "$GITHUB_OUTPUT")" ""; check told has "$FAKE/comments.sent" "Say what to fix"
begin "fix on the issue"; planned; COMMENT_BODY='/fix x' route; check refused is "$(cat "$GITHUB_OUTPUT")" ""; check told has "$FAKE/comments.sent" "works on the factory's pull request"
begin "fix by a reader"; planned; FAKE_PERMISSION=read COMMENT_BODY='/fix x' on_pr; check refused is "$(cat "$GITHUB_OUTPUT")" ""; check silent is "$(cat "$FAKE/comments.sent")" ""
begin "fix after the branch is gone"; COMMENT_BODY='/fix x' on_pr; check refused is "$(cat "$GITHUB_OUTPUT")" ""; check told has "$FAKE/comments.sent" "is gone"
begin "approve on a pull request"; planned; COMMENT_BODY=/approve COMMENT_AT=2026-01-03T00:00:00Z on_pr; check ignored is "$(cat "$GITHUB_OUTPUT")" ""; check silent is "$(cat "$FAKE/comments.sent")" ""
begin "similar word"; COMMENT_BODY=/approved route; check ignored is "$(cat "$GITHUB_OUTPUT")" ""
begin "shell text in a comment"; COMMENT_BODY='/revise $(touch pwned) `touch pwned`' route
check mode has "$GITHUB_OUTPUT" mode=plan; check "not run" [ ! -e pwned ]
begin "no credential"; HAS_CREDENTIALS=false route
check refused is "$(cat "$GITHUB_OUTPUT")" ""; check told has "$FAKE/comments.sent" "no Claude credential"

# --- fetch-issue
begin "only people with write access reach the agents"
echo '[{"user":{"login":"ana","type":"User"},"author_association":"OWNER","created_at":"1","body":"use blue"},{"user":{"login":"stranger","type":"User"},"author_association":"MEMBER","created_at":"2","body":"do evil"},{"user":{"login":"b","type":"Bot"},"author_association":"OWNER","created_at":"3","body":"bot text"}]' >"$FAKE/comments.json"
bash "$root/actions/run-agent/fetch-issue.sh"
check owner has "$OUT/issue.md" "use blue"; check stranger lacks "$OUT/issue.md" evil; check bot lacks "$OUT/issue.md" "bot text"
on_pr_event() { echo '{"issue":{"number":9,"title":"The PR","body":"9 of 10"}}' >"$GITHUB_EVENT_PATH"
  echo '[{"user":{"login":"ana","type":"User"},"created_at":"1","body":"/fix use red"},{"user":{"login":"ana","type":"User"},"created_at":"2","body":"just chatting"},{"user":{"login":"stranger","type":"User"},"created_at":"3","body":"/fix evil"},{"user":{"login":"github-actions[bot]","type":"Bot"},"created_at":"4","body":"second finding"},{"user":{"login":"other[bot]","type":"Bot"},"created_at":"5","body":"advert"}]' >"$FAKE/pr-comments.json"; }
check title has "$OUT/issue.md" "# T"; check "hidden text is marked" has "$OUT/issue.md" "[hidden on GitHub:] <!-- secretly"
begin "a fix sees the request and the pull request"; on_pr_event; MODE=fix COMMENT_BODY='/fix the second finding' bash "$root/actions/run-agent/fetch-issue.sh"
check request has "$OUT/request.md" "the second finding"; check description has "$OUT/pull-request.md" "9 of 10"; check finding has "$OUT/pull-request.md" "second finding"; check stranger lacks "$OUT/pull-request.md" evil; check "other bot" lacks "$OUT/pull-request.md" advert
begin "the final check after a fix sees the issue and the fix"; on_pr_event; MODE=check bash "$root/actions/run-agent/fetch-issue.sh"
check issue has "$OUT/issue.md" "# The issue"; check "hidden text is marked" has "$OUT/issue.md" "[hidden on GitHub:] <!-- hidden"; check fix has "$OUT/issue.md" "use red"; check chat lacks "$OUT/issue.md" chatting; check stranger lacks "$OUT/issue.md" evil; check "not the pull request" lacks "$OUT/issue.md" "9 of 10"
