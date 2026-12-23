#!/usr/bin/env bash
# Read-only checks before presenting the Dependabot demo. Prints OK or FAIL per check; exits 1 if any check fails.
#
# Usage: demos/02-remediation-techniques/dependabot/preflight.sh OWNER
set -uo pipefail

OWNER="${1:?Usage: $0 OWNER (your GitHub user or org)}"
PLUGIN_REPO="$OWNER/lightwell-demo-plugin"
APP_REPO="$OWNER/lightwell-demo-payments-dependabot"
FAILED=0

ok()   { echo "OK    $1"; }
fail() { echo "FAIL  $1"; FAILED=1; }

if gh auth status >/dev/null 2>&1; then ok "gh logged in"; else fail "gh logged in (gh auth login)"; exit 1; fi
for repo in "$PLUGIN_REPO" "$APP_REPO"; do
  if gh repo view "$repo" >/dev/null 2>&1; then ok "$repo exists"; else fail "$repo exists (see setup.md)"; fi
done

if gh secret list -R "$PLUGIN_REPO" 2>/dev/null | grep -q '^LIGHTWELL_REPO_TOKEN'; then
  ok "secret LIGHTWELL_REPO_TOKEN on $PLUGIN_REPO"
else
  fail "secret LIGHTWELL_REPO_TOKEN on $PLUGIN_REPO (see the GitHub plugin demo setup.md)"
fi

if gh api "repos/$PLUGIN_REPO/contents/.github/workflows/lightwell-remediate.yml" -H 'Accept: application/vnd.github.raw' 2>/dev/null \
    | grep -q -- "- $APP_REPO"; then
  ok "plugin workflow lists $APP_REPO as a target"
else
  fail "plugin workflow lists $APP_REPO as a target (update lightwell-remediate.yml on $PLUGIN_REPO)"
fi

open_prs=$(gh pr list -R "$APP_REPO" --state open --json number --jq 'length' 2>/dev/null || echo "?")
if [[ "$open_prs" == "0" ]]; then ok "no open PRs on $APP_REPO"; else fail "no open PRs on $APP_REPO ($open_prs open; run reset.sh)"; fi

start_sha=$(gh api "repos/$APP_REPO/git/ref/tags/demo-start" --jq .object.sha 2>/dev/null || true)
main_sha=$(gh api "repos/$APP_REPO/git/ref/heads/main" --jq .object.sha 2>/dev/null || true)
if [[ -n "$start_sha" && "$start_sha" == "$main_sha" ]]; then ok "main at demo-start"; else fail "main at demo-start (run reset.sh)"; fi

graph_woodstox=$(gh api "repos/$APP_REPO/dependency-graph/sbom" \
  --jq '.sbom.packages[] | select(.name == "com.fasterxml.woodstox:woodstox-core") | .versionInfo' 2>/dev/null || true)
if [[ "$graph_woodstox" == "6.0.3" ]]; then
  ok "dependency graph shows woodstox-core 6.0.3"
else
  fail "dependency graph shows woodstox-core 6.0.3 (shows '${graph_woodstox:-nothing}'; run reset.sh and wait a minute)"
fi

for cve in CVE-2022-40152 CVE-2022-45688 CVE-2023-5072 CVE-2026-59171; do
  state=$(gh api "repos/$APP_REPO/dependabot/alerts?per_page=100" \
    --jq "[.[] | select(.security_advisory.cve_id == \"$cve\")][0].state // \"missing\"" 2>/dev/null || echo "?")
  if [[ "$state" == "open" ]]; then ok "Dependabot alert $cve open"; else fail "Dependabot alert $cve open ($state; run reset.sh)"; fi
done

exit "$FAILED"
