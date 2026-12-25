#!/usr/bin/env bash
# Creates the Jenkins demo repo under your GitHub account (run once):
#   OWNER/lightwell-demo-payments-jenkins  the app (from apps/payments-service) plus a Jenkinsfile, public, tagged demo-start
# and makes jenkins/mvn-verify a required check on main with the ruleset lightwell-demo-required-check.
# Jenkins itself runs on your laptop (start.sh); it polls GitHub, so the repo needs no webhook.
#
# Usage: demos/02-remediation-techniques/jenkins/create-demo-repo.sh OWNER
# Requires: gh (logged in as OWNER), git.
set -euo pipefail

OWNER="${1:?Usage: $0 OWNER (your GitHub user or org)}"
DEMO="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$DEMO/../../.." && pwd)"
APP_REPO="$OWNER/lightwell-demo-payments-jenkins"
RULESET="lightwell-demo-required-check"

gh auth status >/dev/null 2>&1 || { echo "Log in first: gh auth login" >&2; exit 1; }
if gh repo view "$APP_REPO" >/dev/null 2>&1; then
  echo "$APP_REPO already exists. To start over, use reset.sh; to recreate, delete it on GitHub first." >&2
  exit 1
fi

WORK="$(mktemp -d /tmp/lw-jenkins-repo.XXXXXX)"
trap 'rm -rf "$WORK"' EXIT
(cd "$REPO_ROOT/apps/payments-service" && tar -cf - --exclude target --exclude .idea --exclude .github .) | (cd "$WORK" && tar -xf -)
cp "$DEMO/app/Jenkinsfile" "$WORK/Jenkinsfile"
# The GitHub plugin demo's badge and GitHub workflows don't apply here.
sed -i.bak \
  -e '/^\[!\[Lightwell library updates\]/d' \
  -e 's|^In the GitHub plugin demo repo, .*|In the Jenkins demo repo, Jenkins runs `mvn verify` from the `Jenkinsfile` on `main` and each pull request and reports it as the `jenkins/mvn-verify` check; the repo has no GitHub workflows.|' \
  "$WORK/README.md" && rm -f "$WORK/README.md.bak"

git -C "$WORK" init -q -b main
git -C "$WORK" add -A
git -C "$WORK" commit -q -m "Initial demo copy from lightwell-demos"
git -C "$WORK" tag demo-start

gh repo create "$APP_REPO" --public --description "Demo app for Lightwell with Jenkins (from lightwell-demos)" >/dev/null
echo "OK    created https://github.com/$APP_REPO"
gh label create lightwell -R "$APP_REPO" --description "Lightwell remediation proposals" --color "0E4429" >/dev/null
echo "OK    created label lightwell"

git -C "$WORK" remote add origin "https://github.com/$APP_REPO.git"
git -C "$WORK" push -q origin main demo-start
echo "OK    pushed main, tagged demo-start"

# reset.sh turns the ruleset off briefly to move main back to demo-start.
gh api -X POST "repos/$APP_REPO/rulesets" --input - >/dev/null <<JSON
{"name": "$RULESET", "target": "branch", "enforcement": "active",
 "conditions": {"ref_name": {"include": ["~DEFAULT_BRANCH"], "exclude": []}},
 "rules": [{"type": "required_status_checks", "parameters": {
   "strict_required_status_checks_policy": false,
   "required_status_checks": [{"context": "jenkins/mvn-verify"}]}}]}
JSON
echo "OK    ruleset $RULESET: jenkins/mvn-verify required on main"
echo
echo "Next: nexusenv, then demos/02-remediation-techniques/jenkins/start.sh $OWNER"
