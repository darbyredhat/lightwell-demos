#!/usr/bin/env bash
# Read-only checks before presenting the Renovate demo. Prints OK or FAIL per check; exits 1 if any check fails.
#
# Usage: demos/02-remediation-techniques/renovate/preflight.sh OWNER
# Requires: gh (logged in as OWNER).
set -uo pipefail

OWNER="${1:?Usage: $0 OWNER (your GitHub user or org)}"
APP_REPO="$OWNER/lightwell-demo-payments-renovate"
FAILED=0

ok()   { echo "OK    $1"; }
fail() { echo "FAIL  $1"; FAILED=1; }

if gh auth status >/dev/null 2>&1; then ok "gh logged in"; else fail "gh logged in (gh auth login)"; exit 1; fi
if gh repo view "$APP_REPO" >/dev/null 2>&1; then ok "$APP_REPO exists"; else fail "$APP_REPO exists (run create-demo-repo.sh)"; exit 1; fi

if gh secret list -R "$APP_REPO" --json name --jq '.[].name' 2>/dev/null | grep -qx RENOVATE_TOKEN; then
  ok "secret RENOVATE_TOKEN on $APP_REPO"
else
  fail "secret RENOVATE_TOKEN on $APP_REPO (see setup.md)"
fi

open=$(gh pr list -R "$APP_REPO" --state open --json number --jq 'length')
if [[ "$open" == "0" ]]; then ok "no open PRs"; else fail "no open PRs (${open:-?} open; run reset.sh)"; fi

branches=$(gh api "repos/$APP_REPO/git/matching-refs/heads/renovate/" --jq 'length')
if [[ "$branches" == "0" ]]; then ok "no renovate/* branches"; else fail "no renovate/* branches (${branches:-?}; run reset.sh)"; fi

start=$(gh api "repos/$APP_REPO/git/ref/tags/demo-start" --jq .object.sha 2>/dev/null)
main=$(gh api "repos/$APP_REPO/git/ref/heads/main" --jq .object.sha 2>/dev/null)
if [[ -n "$start" && "$start" == "$main" ]]; then ok "main at demo-start"; else fail "main at demo-start (run reset.sh)"; fi

exit "$FAILED"
