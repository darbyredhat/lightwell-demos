#!/usr/bin/env bash
# Creates the Dependabot demo repo under your GitHub account (run once):
#   OWNER/lightwell-demo-payments-dependabot  the app (from apps/payments-service), public, tagged demo-start
# with Dependabot alerts on and a workflow that submits the resolved Maven dependencies to GitHub's
# dependency graph (GitHub's own pom.xml parsing doesn't resolve this pom's ${...} version properties).
# The GitHub plugin demo's Lightwell plugin opens the remediation PR on this repo, so LIGHTWELL_REPO_TOKEN must
# also be granted on it afterwards (see setup.md).
#
# Usage: demos/02-remediation-techniques/dependabot/create-demo-repo.sh OWNER
# Requires: gh (logged in as OWNER), git.
set -euo pipefail

OWNER="${1:?Usage: $0 OWNER (your GitHub user or org)}"
REPO_ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
APP_REPO="$OWNER/lightwell-demo-payments-dependabot"

gh auth status >/dev/null 2>&1 || { echo "Log in first: gh auth login" >&2; exit 1; }
if gh repo view "$APP_REPO" >/dev/null 2>&1; then
  echo "$APP_REPO already exists. To start over, use reset.sh; to recreate, delete it on GitHub first." >&2
  exit 1
fi

WORK="$(mktemp -d /tmp/lw-demo4-repo.XXXXXX)"
trap 'rm -rf "$WORK"' EXIT
(cd "$REPO_ROOT/apps/payments-service" && tar -cf - --exclude target --exclude .idea --exclude lightwell-badge-sync.yml .) | (cd "$WORK" && tar -xf -)
# The GitHub plugin demo's badge doesn't apply here.
sed -i.bak '/^\[!\[Lightwell library updates\]/d' "$WORK/README.md" && rm -f "$WORK/README.md.bak"
cp "$REPO_ROOT/demos/02-remediation-techniques/dependabot/dependency-submission.yml" "$WORK/.github/workflows/"

git -C "$WORK" init -q -b main
git -C "$WORK" add -A
git -C "$WORK" commit -q -m "Initial demo copy from lightwell-demos"
git -C "$WORK" tag demo-start

# Turn on alerts before the first push, so the first dependency submission raises them.
gh repo create "$APP_REPO" --public --description "Demo app for Lightwell with Dependabot alerts (from lightwell-demos)" >/dev/null
echo "OK    created https://github.com/$APP_REPO"
gh api -X PUT "repos/$APP_REPO/vulnerability-alerts" >/dev/null
echo "OK    enabled Dependabot alerts"
gh label create lightwell -R "$APP_REPO" --description "Lightwell remediation proposals" --color "0E4429" >/dev/null
echo "OK    created label lightwell"

git -C "$WORK" remote add origin "https://github.com/$APP_REPO.git"
git -C "$WORK" push -q origin main demo-start
echo "OK    pushed main, tagged demo-start"
echo
echo "Dependency submission runs now; Dependabot alerts appear a few minutes after it finishes."
echo "Next: grant LIGHTWELL_REPO_TOKEN on $APP_REPO (see setup.md), then run demos/02-remediation-techniques/dependabot/preflight.sh $OWNER."
