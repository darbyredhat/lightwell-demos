#!/usr/bin/env bash
# Puts the Tekton demo app repo back to its starting state (before and after each run):
# closes open PRs, deletes lightwell/remediations, and moves main back to the demo-start tag
# (undoing a merged PR without revert commits). The required-check ruleset on main is turned off
# only while main moves, and always turned back on. Nothing changes on the cluster.
#
# Usage: demos/02-remediation-techniques/tekton/reset.sh OWNER
# Requires: gh (logged in as OWNER).
set -euo pipefail

OWNER="${1:?Usage: $0 OWNER (your GitHub user or org)}"
APP_REPO="$OWNER/lightwell-demo-payments-tekton"
RULESET="lightwell-demo-required-check"

for pr in $(gh pr list -R "$APP_REPO" --state open --json number --jq '.[].number'); do
  gh pr close "$pr" -R "$APP_REPO" >/dev/null
  echo "OK    closed PR #$pr"
done

if gh api "repos/$APP_REPO/git/ref/heads/lightwell/remediations" >/dev/null 2>&1; then
  gh api -X DELETE "repos/$APP_REPO/git/refs/heads/lightwell/remediations" >/dev/null
  echo "OK    deleted branch lightwell/remediations"
fi

START_SHA=$(gh api "repos/$APP_REPO/git/ref/tags/demo-start" --jq .object.sha)
MAIN_SHA=$(gh api "repos/$APP_REPO/git/ref/heads/main" --jq .object.sha)
if [[ "$MAIN_SHA" == "$START_SHA" ]]; then
  echo "SKIP  main already at demo-start"
else
  # demo-start has no tekton/mvn-verify status, so the required check would block the move.
  RULESET_ID=$(gh api "repos/$APP_REPO/rulesets" --jq ".[] | select(.name == \"$RULESET\") | .id")
  if [[ -n "$RULESET_ID" ]]; then
    trap 'gh api -X PUT "repos/$APP_REPO/rulesets/$RULESET_ID" -f enforcement=active >/dev/null' EXIT
    gh api -X PUT "repos/$APP_REPO/rulesets/$RULESET_ID" -f enforcement=disabled >/dev/null
  fi
  gh api -X PATCH "repos/$APP_REPO/git/refs/heads/main" -f sha="$START_SHA" -F force=true >/dev/null
  echo "OK    main moved back to demo-start (${START_SHA:0:7})"
fi
