#!/usr/bin/env bash
# Puts the GitHub Copilot demo back to its starting state (before and after each run):
#   On GitHub: closes open PRs, deletes the skill's branch (lightwell-remediation-updates), and moves
#   main back to the demo-start tag (undoing a merged PR without revert commits).
#   On this machine: deletes the skill's clone of the app from the workspace folder, and regenerates
#   the skill's catalog.json so the skill doesn't warn that it is older than 48 hours.
#
# Usage: demos/02-remediation-techniques/github-copilot/reset.sh OWNER
# Requires: gh (logged in as OWNER), python3.
set -euo pipefail

OWNER="${1:?Usage: $0 OWNER (your GitHub user or org)}"
APP_NAME="lightwell-demo-payments-copilot"
APP_REPO="$OWNER/$APP_NAME"
BRANCH="lightwell-remediation-updates"
SKILL_DIR="$HOME/.copilot/skills/lightwell-transform"
CLONE_DIR="$HOME/lightwell-copilot-demo/lightwell-clones/$APP_NAME"
DEMO="$(cd "$(dirname "$0")" && pwd)"

for pr in $(gh pr list -R "$APP_REPO" --state open --json number --jq '.[].number'); do
  gh pr close "$pr" -R "$APP_REPO" >/dev/null
  echo "OK    closed PR #$pr"
done

if gh api "repos/$APP_REPO/git/ref/heads/$BRANCH" >/dev/null 2>&1; then
  gh api -X DELETE "repos/$APP_REPO/git/refs/heads/$BRANCH" >/dev/null
  echo "OK    deleted branch $BRANCH"
else
  echo "SKIP  no branch $BRANCH"
fi

START_SHA=$(gh api "repos/$APP_REPO/git/ref/tags/demo-start" --jq .object.sha)
MAIN_SHA=$(gh api "repos/$APP_REPO/git/ref/heads/main" --jq .object.sha)
if [[ "$MAIN_SHA" == "$START_SHA" ]]; then
  echo "SKIP  main already at demo-start"
else
  gh api -X PATCH "repos/$APP_REPO/git/refs/heads/main" -f sha="$START_SHA" -F force=true >/dev/null
  echo "OK    main moved back to demo-start (${START_SHA:0:7})"
fi

if [[ -d "$CLONE_DIR" ]]; then
  rm -rf "${CLONE_DIR:?}"
  echo "OK    deleted the local clone $CLONE_DIR"
else
  echo "SKIP  no local clone"
fi

python3 "$DEMO/generate-catalog.py" "$SKILL_DIR/catalog.json"
