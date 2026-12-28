#!/usr/bin/env bash
# Saves the issue and the comments of people with write access for the planning run.
set -euo pipefail
mkdir -p "$OUT"

# From the event, so that this is the text as it was when the run was asked for.
jq -r '.issue | "# \(.title)\n\n\(.body // "(no description)")"' "$GITHUB_EVENT_PATH" >"$OUT/issue.raw"

comments=$(gh api --paginate "repos/$REPO/issues/$ISSUE/comments?per_page=100" --jq '
  .[] | select(.user.type != "Bot") | {login: .user.login, at: .created_at, body}')
for login in $(jq -r .login <<<"$comments" | sort -u); do
  permission=$(gh api "repos/$REPO/collaborators/$login/permission" --jq .permission || echo none)
  case "$permission" in
    admin | write) ;;
    *) comments=$(jq -c --arg login "$login" 'select(.login != $login)' <<<"$comments") ;;
  esac
done
jq -r '"\n---\n\nComment by \(.login) at \(.at):\n\n\(.body)"' <<<"$comments" >>"$OUT/issue.raw"

# GitHub does not show HTML comments, so mark them as text nobody could see.
sed 's/<!--/[hidden on GitHub:] <!--/g' "$OUT/issue.raw" >"$OUT/issue.md"
rm "$OUT/issue.raw"
