#!/usr/bin/env bash
# Creates the Tekton demo repo under your GitHub account (run once):
#   OWNER/lightwell-demo-payments-tekton  the app (from apps/payments-service), public, tagged demo-start
# with no .github directory: OpenShift Pipelines does the remediation and the pull request checks.
# The cluster side (pipelines, webhook, token) is set up by setup-cluster.sh, for each new cluster.
#
# Usage: demos/02-remediation-techniques/tekton/create-demo-repo.sh OWNER
# Requires: gh (logged in as OWNER), git.
set -euo pipefail

OWNER="${1:?Usage: $0 OWNER (your GitHub user or org)}"
REPO_ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
APP_REPO="$OWNER/lightwell-demo-payments-tekton"

gh auth status >/dev/null 2>&1 || { echo "Log in first: gh auth login" >&2; exit 1; }
if gh repo view "$APP_REPO" >/dev/null 2>&1; then
  echo "$APP_REPO already exists. To start over, use reset.sh; to recreate, delete it on GitHub first." >&2
  exit 1
fi

WORK="$(mktemp -d /tmp/lw-demo8-repo.XXXXXX)"
trap 'rm -rf "$WORK"' EXIT
(cd "$REPO_ROOT/apps/payments-service" && tar -cf - --exclude target --exclude .idea --exclude .github .) | (cd "$WORK" && tar -xf -)
# The GitHub plugin demo's badge and GitHub workflows don't apply here.
sed -i.bak \
  -e '/^\[!\[Lightwell library updates\]/d' \
  -e 's|^In the GitHub plugin demo repo, .*|In the Tekton demo repo, OpenShift Pipelines runs `mvn verify` on each pull request and reports it as the `tekton/mvn-verify` check; the repo has no GitHub workflows.|' \
  "$WORK/README.md" && rm -f "$WORK/README.md.bak"

git -C "$WORK" init -q -b main
git -C "$WORK" add -A
git -C "$WORK" commit -q -m "Initial demo copy from lightwell-demos"
git -C "$WORK" tag demo-start

gh repo create "$APP_REPO" --public --description "Demo app for Lightwell with OpenShift Pipelines (from lightwell-demos)" >/dev/null
echo "OK    created https://github.com/$APP_REPO"
gh label create lightwell -R "$APP_REPO" --description "Lightwell remediation proposals" --color "0E4429" >/dev/null
echo "OK    created label lightwell"

git -C "$WORK" remote add origin "https://github.com/$APP_REPO.git"
git -C "$WORK" push -q origin main demo-start
echo "OK    pushed main, tagged demo-start"
echo
echo "Next: log in to your cluster with oc, then run demos/02-remediation-techniques/tekton/setup-cluster.sh $OWNER"
