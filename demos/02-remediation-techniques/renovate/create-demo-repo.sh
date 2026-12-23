#!/usr/bin/env bash
# Creates the Renovate demo repo under your GitHub account (run once):
#   OWNER/lightwell-demo-payments-renovate  the app (from apps/payments-service), public, tagged demo-start
# with Renovate annotations on the pom's version properties, renovate.json (Red Hat's Lightwell
# preset), and a workflow that runs Renovate on demand. Stores RENOVATE_TOKEN on the repo; the token
# is read without echo and never written to a file.
#
# Usage: demos/02-remediation-techniques/renovate/create-demo-repo.sh OWNER
# Requires: gh (logged in as OWNER), git, python3.
set -euo pipefail

OWNER="${1:?Usage: $0 OWNER (your GitHub user or org)}"
REPO_ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
DEMO="$REPO_ROOT/demos/02-remediation-techniques/renovate"
APP_REPO="$OWNER/lightwell-demo-payments-renovate"

gh auth status >/dev/null 2>&1 || { echo "Log in first: gh auth login" >&2; exit 1; }
if gh repo view "$APP_REPO" >/dev/null 2>&1; then
  echo "$APP_REPO already exists. To start over, use reset.sh; to recreate, delete it on GitHub first." >&2
  exit 1
fi

WORK="$(mktemp -d /tmp/lw-demo7-repo.XXXXXX)"
trap 'rm -rf "$WORK"' EXIT
(cd "$REPO_ROOT/apps/payments-service" && tar -cf - --exclude target --exclude .idea --exclude lightwell-badge-sync.yml .) | (cd "$WORK" && tar -xf -)
# The GitHub plugin demo's badge doesn't apply here.
sed -i.bak '/^\[!\[Lightwell library updates\]/d' "$WORK/README.md" && rm -f "$WORK/README.md.bak"
python3 "$DEMO/annotate-pom.py" "$WORK/pom.xml"
cp "$DEMO/renovate.json" "$WORK/renovate.json"
cp "$DEMO/renovate.yml" "$WORK/.github/workflows/renovate.yml"

git -C "$WORK" init -q -b main
git -C "$WORK" add -A
git -C "$WORK" commit -q -m "Initial demo copy from lightwell-demos"
git -C "$WORK" tag demo-start

gh repo create "$APP_REPO" --public --description "Demo app for Lightwell with Renovate (from lightwell-demos)" >/dev/null
echo "OK    created https://github.com/$APP_REPO"
gh label create lightwell -R "$APP_REPO" --description "Lightwell remediation proposals" --color "0E4429" >/dev/null
echo "OK    created label lightwell"

git -C "$WORK" remote add origin "https://github.com/$APP_REPO.git"
git -C "$WORK" push -q origin main demo-start
echo "OK    pushed main, tagged demo-start"

echo
echo "Paste a classic GitHub token with repo scope (see setup.md)."
echo "Input is hidden. Press Enter on an empty line to skip and set it later."
read -rs TOKEN_INPUT
if [[ -n "$TOKEN_INPUT" ]]; then
  printf '%s' "$TOKEN_INPUT" | gh secret set RENOVATE_TOKEN -R "$APP_REPO"
  echo "OK    secret RENOVATE_TOKEN set on $APP_REPO"
else
  echo "SKIP  secret not set"
fi
unset TOKEN_INPUT
