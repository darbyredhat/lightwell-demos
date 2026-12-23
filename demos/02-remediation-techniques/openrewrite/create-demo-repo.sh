#!/usr/bin/env bash
# Creates the OpenRewrite demo repo under your GitHub account (run once):
#   OWNER/lightwell-demo-payments-openrewrite  the app (from apps/payments-service), public, tagged demo-start
# with rewrite.yml (the Lightwell recipe) and a workflow that runs it on demand and opens a pull
# request. Stores OPENREWRITE_TOKEN on the repo; the token is read without echo and never written to a file.
#
# Usage: demos/02-remediation-techniques/openrewrite/create-demo-repo.sh OWNER
# Requires: gh (logged in as OWNER), git.
set -euo pipefail

OWNER="${1:?Usage: $0 OWNER (your GitHub user or org)}"
REPO_ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
DEMO="$REPO_ROOT/demos/02-remediation-techniques/openrewrite"
APP_REPO="$OWNER/lightwell-demo-payments-openrewrite"

gh auth status >/dev/null 2>&1 || { echo "Log in first: gh auth login" >&2; exit 1; }
if gh repo view "$APP_REPO" >/dev/null 2>&1; then
  echo "$APP_REPO already exists. To start over, use reset.sh; to recreate, delete it on GitHub first." >&2
  exit 1
fi

WORK="$(mktemp -d /tmp/lw-openrewrite-repo.XXXXXX)"
trap 'rm -rf "$WORK"' EXIT
(cd "$REPO_ROOT/apps/payments-service" && tar -cf - --exclude target --exclude .idea --exclude lightwell-badge-sync.yml .) | (cd "$WORK" && tar -xf -)
# The GitHub plugin demo's badge doesn't apply here.
sed -i.bak '/^\[!\[Lightwell library updates\]/d' "$WORK/README.md" && rm -f "$WORK/README.md.bak"
cp "$DEMO/rewrite.yml" "$WORK/rewrite.yml"
cp "$DEMO/openrewrite.yml" "$WORK/.github/workflows/openrewrite.yml"

git -C "$WORK" init -q -b main
git -C "$WORK" add -A
git -C "$WORK" commit -q -m "Initial demo copy from lightwell-demos"
git -C "$WORK" tag demo-start

gh repo create "$APP_REPO" --public --description "Demo app for Lightwell with OpenRewrite (from lightwell-demos)" >/dev/null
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
  printf '%s' "$TOKEN_INPUT" | gh secret set OPENREWRITE_TOKEN -R "$APP_REPO"
  echo "OK    secret OPENREWRITE_TOKEN set on $APP_REPO"
else
  echo "SKIP  secret not set"
fi
unset TOKEN_INPUT
