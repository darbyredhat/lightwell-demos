#!/usr/bin/env bash
# Puts the Snyk demo app repo back to its starting state (before and after each run):
# closes open PRs (the Lightwell PR and Snyk's fix PR) and deletes their branches, and moves main
# back to the demo-start tag (undoing a merged PR without revert commits).
# Snyk's API isn't available on the Free plan, so the Snyk steps are printed at the end, to do by hand.
#
# Usage: demos/03-scanning/snyk/reset.sh OWNER
# Requires: gh (logged in as OWNER).
set -euo pipefail

OWNER="${1:?Usage: $0 OWNER (your GitHub user or org)}"
APP_REPO="$OWNER/lightwell-demo-payments-snyk"

for pr in $(gh pr list -R "$APP_REPO" --state open --json number --jq '.[].number'); do
  gh pr close "$pr" -R "$APP_REPO" --delete-branch >/dev/null
  echo "OK    closed PR #$pr"
done

# Branches left by closed or merged PRs: lightwell/remediations, and Snyk's snyk-fix-*.
# (lightwell/badge belongs to the plugin and stays.)
for branch in $(gh api "repos/$APP_REPO/branches?per_page=100" \
    --jq '.[].name | select(. == "lightwell/remediations" or startswith("snyk-fix-"))'); do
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

cat <<EOF

Now in Snyk (https://app.snyk.io), project $APP_REPO > pom.xml > Issues:
  1. Filters > Status: check Ignored (uncheck Open). For each issue ignored in the demo: ... > Unignore.
  2. Filters > Status: check Open again, uncheck Ignored.
  3. Retest now. Expect woodstox-core@6.0.3 (1 issue) and json@20220320 (3 issues).
Then run demos/03-scanning/snyk/preflight.sh $OWNER
EOF
