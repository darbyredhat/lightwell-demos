#!/usr/bin/env bash
# Read-only checks before presenting the Snyk demo. Prints OK or FAIL per check; exits 1 if any check fails.
# Snyk's API isn't available on the Free plan, so the Snyk project itself is checked by hand (the TODO lines).
#
# Usage: demos/03-scanning/snyk/preflight.sh OWNER
set -uo pipefail

OWNER="${1:?Usage: $0 OWNER (your GitHub user or org)}"
REPO_ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
PLUGIN_REPO="$OWNER/lightwell-demo-plugin"
APP_REPO="$OWNER/lightwell-demo-payments-snyk"
FEED="https://packages.redhat.com/lightwell/public-lightwell-demo/java"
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
  fail "plugin workflow lists $APP_REPO as a target (see setup.md step 3)"
fi

# Snyk adds this webhook on import; Snyk's pull request check needs it.
if gh api "repos/$APP_REPO/hooks" --jq '.[].config.url' 2>/dev/null | grep -q '^https://api.snyk.io/webhook/github/'; then
  ok "Snyk webhook on $APP_REPO"
else
  fail "Snyk webhook on $APP_REPO (import the repo in Snyk; see setup.md step 2)"
fi

open_prs=$(gh pr list -R "$APP_REPO" --state open --json number --jq 'length' 2>/dev/null || echo "?")
if [[ "$open_prs" == "0" ]]; then ok "no open PRs on $APP_REPO"; else fail "no open PRs on $APP_REPO ($open_prs open; run reset.sh)"; fi

start_sha=$(gh api "repos/$APP_REPO/git/ref/tags/demo-start" --jq .object.sha 2>/dev/null || true)
main_sha=$(gh api "repos/$APP_REPO/git/ref/heads/main" --jq .object.sha 2>/dev/null || true)
if [[ -n "$start_sha" && "$start_sha" == "$main_sha" ]]; then ok "main at demo-start"; else fail "main at demo-start (run reset.sh)"; fi

for path in com/fasterxml/woodstox/woodstox-core/6.0.3.rhlw-00001/woodstox-core-6.0.3.rhlw-00001.pom \
            org/json/json/20220320.0.0.rhlw-00007/json-20220320.0.0.rhlw-00007.pom; do
  code=$(curl -s -o /dev/null -w '%{http_code}' "$FEED/remediated/$path")
  if [[ "$code" == "200" ]]; then ok "Lightwell feed has $(basename "$path" .pom)"; else fail "Lightwell feed has $(basename "$path" .pom) ($code; the public feed changed)"; fi
done

# Part 5's ignore reasons cite these advisories; each must cover every CVE Snyk reports for its build.
if python3 -I - "$REPO_ROOT" <<'PY'
import sys, tempfile
from pathlib import Path
sys.path.insert(0, sys.argv[1] + "/tools/lightwell-github-plugin/lightwell-github")
import osv_cves
with tempfile.TemporaryDirectory() as cache:
    records = {r.get("id"): r for r in osv_cves.fetch_osv_records(osv_cves.DEFAULT_OSV_URL, cache_dir=Path(cache))}
need = {"RHLW-2026-403d1e66c95ef9bb": ("6.0.3.rhlw-00001", {"CVE-2022-40152"}),
        "RHLW-2026-d89997f37c9b5a5d": ("20220320.0.0.rhlw-00007", {"CVE-2022-45688", "CVE-2023-5072", "CVE-2026-59171"})}
for rid, (fixed, cves) in need.items():
    r = records.get(rid)
    events = {e.get("fixed") for a in (r or {}).get("affected", []) for g in a.get("ranges", []) for e in g.get("events", [])}
    if not r or fixed not in events or not cves <= set(osv_cves.advisory_aliases(r)):
        sys.exit(1)
PY
then ok "Lightwell advisories cover the 4 CVEs (woodstox rhlw-00001, json rhlw-00007)"; else fail "Lightwell advisories cover the 4 CVEs (the public OSV feed changed; update the ignore reasons in README.md)"; fi

echo "TODO  in Snyk, project $APP_REPO > pom.xml: no ignored issues (Status: Ignored shows none)"
echo "TODO  in Snyk, after Retest now: woodstox-core@6.0.3 1 issue, json@20220320 3 issues"
exit "$FAILED"
