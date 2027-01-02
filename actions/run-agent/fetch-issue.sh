#!/usr/bin/env bash
# Saves what was asked for, in the words of people with write access.
# plan: the issue and its comments, in issue.md. check: the same, and the fixes asked for later on the
# pull request. fix: the comment in request.md, and the pull request it is about in pull-request.md.
set -euo pipefail
mkdir -p "$OUT"

# The comments on an issue or pull request, as JSON, that people with write access made. With "bot",
# also those of this workflow.
comments() { # number, bot
  local comments login permission
  comments=$(gh api --paginate "repos/$REPO/issues/$1/comments?per_page=100" --jq '
    .[] | {login: .user.login, type: .user.type, at: .created_at, body}')
  comments=$(jq -c --arg bot "${2:-}" 'select(.type != "Bot" or ($bot != "" and .login == "github-actions[bot]"))' <<<"$comments")
  for login in $(jq -r 'select(.type != "Bot") | .login' <<<"$comments" | sort -u); do
    permission=$(gh api "repos/$REPO/collaborators/$login/permission" --jq .permission || echo none)
    case "$permission" in
      admin | write) ;;
      *) comments=$(jq -c --arg login "$login" 'select(.login != $login)' <<<"$comments") ;;
    esac
  done
  printf '%s\n' "$comments"
}
text() { jq -r '"\n---\n\nComment by \(.login) at \(.at):\n\n\(.body)"'; }
# GitHub does not show HTML comments, so mark them as text nobody could see.
save() { sed 's/<!--/[hidden on GitHub:] <!--/g' >"$OUT/$1"; }
layout='"# \(.title)\n\n\(.body // "(no description)")"'

if [ "$MODE" = fix ]; then
  printf '%s\n' "$COMMENT_BODY" | save request.md
  { jq -r ".issue | $layout" "$GITHUB_EVENT_PATH"; comments "$(jq .issue.number "$GITHUB_EVENT_PATH")" bot | text; } | save pull-request.md
  exit 0
fi

{
  # From the event if possible, so that this is the text as it was when the run was asked for.
  if [ "$(jq .issue.number "$GITHUB_EVENT_PATH")" = "$ISSUE" ]; then
    jq -r ".issue | $layout" "$GITHUB_EVENT_PATH"
    comments "$ISSUE" | text
  else
    gh api "repos/$REPO/issues/$ISSUE" --jq "$layout"
    comments "$ISSUE" | text
    comments "$(jq .issue.number "$GITHUB_EVENT_PATH")" | jq -c 'select(.body | startswith("/fix"))' | text
  fi
} | save issue.md
