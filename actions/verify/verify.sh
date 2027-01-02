#!/usr/bin/env bash
# Runs the checks that were written before the code, on the old code and on the new code. Agents take
# no part in this: it runs on a new machine, with the project's script as it was before they started.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
spec="docs/specs/issue-$ISSUE"
mkdir -p "$PROOF" "$FACTORY_SCREENSHOTS"

unproven() {
  echo "$1"
  echo unproven >"$PROOF/verdict"
  printf '%s\n' "$1" >"$PROOF/proof.md"
  exit 0
}

work=$(mktemp -d)
git show "$START:.github/factory/run-checks.sh" >"$work/run-checks.sh"

git fetch --quiet "$OUT/factory.bundle" HEAD
tip=$(git rev-parse --verify 'FETCH_HEAD^{commit}')
checks=$(git rev-parse --verify "$CHECKS^{commit}")
git merge-base --is-ancestor "$checks" "$tip" || unproven "The checks are not part of the result."

git show "$checks:$spec/checks.json" >"$work/checks.json"
git show "$tip:$spec/spec.md" >"$work/spec.md"
list=$(jq -r '.files[]' "$work/checks.json")
files=()
[ -z "$list" ] || mapfile -t files <<<"$list"
git diff --quiet "$checks" "$tip" -- "$spec/checks.json" "${files[@]}" ||
  unproven "The build changed the checks that were written for this plan, so they prove nothing."

# The code this work will be merged into, so that an earlier, unfinished build counts as "after".
base=$(git merge-base "origin/$DEFAULT_BRANCH" "$tip")

run() { # commit, name
  : >"$work/$2.tsv"
  [ "${#files[@]}" -gt 0 ] || return 0 # every criterion is checked by hand
  git checkout --quiet --force --detach "$1"
  # Leaves ignored files, such as installed packages.
  git clean --quiet --force -d
  git checkout --quiet "$checks" -- "${files[@]}"
  bash "$work/run-checks.sh" "$ISSUE" "$work/$2.tsv" >"$PROOF/$2.log" 2>&1 || echo "The script for \"$2\" ended with $?."
  git reset --quiet --hard
}
run "$base" before
# Pictures of the old code would be mistaken for the result.
find "$FACTORY_SCREENSHOTS" -type f -delete
run "$tip" after

# Everything else the project tests, so that a pull request does not open with something broken. A
# branch from before the project had this script uses the one from the default branch.
suite=
if git show "$START:.github/factory/run-all.sh" >"$work/run-all.sh" 2>/dev/null ||
  git show "origin/$DEFAULT_BRANCH:.github/factory/run-all.sh" >"$work/run-all.sh" 2>/dev/null; then
  git checkout --quiet --force --detach "$tip"
  git clean --quiet --force -d
  suite=passed
  env -u FACTORY_SCREENSHOTS timeout 30m bash "$work/run-all.sh" >"$PROOF/full.log" 2>&1 || suite=failed
  git reset --quiet --hard
fi

helpers=$(git diff --name-only --diff-filter=MDR "$base" "$tip" -- ':(glob)**/test/**' ':(glob)**/tests/**' | grep -vxFf <(printf '%s\n' "${files[@]}") || true)
node "$here/proof.mjs" "$work" "$PROOF" "$(find "$FACTORY_SCREENSHOTS" -type f | wc -l)" "$helpers" "$suite"
cat "$PROOF/proof.md" "$PROOF/table.md"
echo "verdict=$(cat "$PROOF/verdict")" >>"${GITHUB_OUTPUT:-/dev/null}"
