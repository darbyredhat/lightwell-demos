#!/usr/bin/env bash
# Puts the OpenRewrite demo repo back to its starting state (before and after each run):
# closes open PRs, deletes the recipe's branch (openrewrite/*), and moves main back to the
# demo-start tag (undoing a merged PR without revert commits).
#
# Usage: demos/02-remediation-techniques/openrewrite/reset.sh OWNER
# Requires: gh (logged in as OWNER).
set -euo pipefail

OWNER="${1:?Usage: $0 OWNER (your GitHub user or org)}"
APP_REPO="$OWNER/lightwell-demo-payments-openrewrite"

for pr in $(gh pr list -R "$APP_REPO" --state open --json number --jq '.[].number'); do
  gh pr close "$pr" -R "$APP_REPO" >/dev/null
  echo "OK    closed PR #$pr"
done

for branch in $(gh api "repos/$APP_REPO/git/matching-refs/heads/openrewrite/" --jq '.[].ref | sub("^refs/heads/"; "")'); do
  gh api -X DELETE "repos/$APP_REPO/git/refs/heads/$branch" >/dev/null
  echo "OK    deleted branch $branch"
done

START_SHA=$(gh api "repos/$APP_REPO/git/ref/tags/demo-start" --jq .object.sha)
MAIN_SHA=$(gh api "repos/$APP_REPO/git/ref/heads/main" --jq .object.sha)
if [[ "$MAIN_SHA" == "$START_SHA" ]]; then
  echo "SKIP  main already at demo-start"
else
  gh api -X PATCH "repos/$APP_REPO/git/refs/heads/main" -f sha="$START_SHA" -F force=true >/dev/null
  echo "OK    main moved back to demo-start (${START_SHA:0:7})"
fi
