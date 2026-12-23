#!/usr/bin/env bash
# Puts the Dependabot demo app repo back to its starting state (before and after each run):
# closes open PRs and deletes their branches, moves main back to the demo-start tag
# (undoing a merged PR without revert commits), reopens the Dependabot alerts dismissed
# as "inaccurate" during the demo, and reruns dependency submission so the graph shows
# the community versions again.
#
# Usage: demos/02-remediation-techniques/dependabot/reset.sh OWNER
# Requires: gh (logged in as OWNER).
set -euo pipefail

OWNER="${1:?Usage: $0 OWNER (your GitHub user or org)}"
APP_REPO="$OWNER/lightwell-demo-payments-dependabot"

for pr in $(gh pr list -R "$APP_REPO" --state open --json number --jq '.[].number'); do
  gh pr close "$pr" -R "$APP_REPO" --delete-branch >/dev/null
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
  gh api -X PATCH "repos/$APP_REPO/git/refs/heads/main" -f sha="$START_SHA" -F force=true >/dev/null
  echo "OK    main moved back to demo-start (${START_SHA:0:7})"
fi

# The alert list can lag a few seconds behind recent dismissals, so check again until none are left.
for attempt in 1 2 3 4 5; do
  dismissed=$(gh api "repos/$APP_REPO/dependabot/alerts?state=dismissed&per_page=100" \
    --jq '.[] | select(.dismissed_reason == "inaccurate") | .number')
  [[ -z "$dismissed" ]] && break
  for alert in $dismissed; do
    gh api -X PATCH "repos/$APP_REPO/dependabot/alerts/$alert" -f state=open >/dev/null
    echo "OK    reopened alert #$alert"
  done
  sleep 5
done

gh workflow run dependency-submission.yml -R "$APP_REPO" >/dev/null
echo "OK    dependency submission started; the graph shows woodstox 6.0.3 again about 1 minute after it finishes"
