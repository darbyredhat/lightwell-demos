#!/usr/bin/env bash
# Read-only checks before presenting the Bitbucket plugin demo. Prints OK or FAIL per check; exits 1 if any check fails.
#
# Usage: demos/02-remediation-techniques/bitbucket-plugin/preflight.sh WORKSPACE
# Requires: curl, python3, and BITBUCKET_API_TOKEN (bbenv).
set -uo pipefail

WORKSPACE="${1:?Usage: $0 WORKSPACE (your Bitbucket workspace ID)}"
PLUGIN_REPO="$WORKSPACE/lightwell-demo-plugin"
APP_REPO="$WORKSPACE/lightwell-demo-payments-service"
API="https://api.bitbucket.org/2.0"
FAILED=0

ok()   { echo "OK    $1"; }
fail() { echo "FAIL  $1"; FAILED=1; }
bb_api() {  # bb_api PATH: prints the response; fails on HTTP errors
  curl -sf "$API/$1" -K <(printf 'header = "Authorization: Bearer %s"\n' "$BITBUCKET_API_TOKEN") -H "Accept: application/json"
}
field() { python3 -I -c "import json, sys; d = json.load(sys.stdin); print($1)" 2>/dev/null; }

if [[ -z "${BITBUCKET_API_TOKEN:-}" ]]; then fail "BITBUCKET_API_TOKEN set (run bbenv)"; exit 1; fi
if bb_api "workspaces/$WORKSPACE" >/dev/null; then ok "token reads workspace $WORKSPACE"; else fail "token reads workspace $WORKSPACE (expired, or missing scopes; see setup.md)"; exit 1; fi

for repo in "$PLUGIN_REPO" "$APP_REPO"; do
  if bb_api "repositories/$repo" >/dev/null; then ok "repo $repo exists"; else fail "repo $repo exists (run create-demo-repos.sh)"; continue; fi
  enabled=$(bb_api "repositories/$repo/pipelines_config" | field 'd["enabled"]')
  if [[ "$enabled" == "True" ]]; then ok "Pipelines enabled on $repo"; else fail "Pipelines enabled on $repo (Repository settings > Pipelines > Settings)"; fi
done

if bb_api "repositories/$PLUGIN_REPO/pipelines_config/variables/?pagelen=100" | field '"yes" if any(v["key"] == "LIGHTWELL_TOKEN" and v["secured"] for v in d["values"]) else "no"' | grep -q yes; then
  ok "secured variable LIGHTWELL_TOKEN set on the plugin repo"
else
  fail "secured variable LIGHTWELL_TOKEN set on the plugin repo (see setup.md)"
fi

open=$(bb_api "repositories/$APP_REPO/pullrequests?state=OPEN" | field 'd["size"]')
if [[ "$open" == "0" ]]; then ok "no open pull requests"; else fail "no open pull requests (${open:-?} open; run reset.sh)"; fi

start=$(bb_api "repositories/$APP_REPO/refs/tags/demo-start" | field 'd["target"]["hash"]')
main=$(bb_api "repositories/$APP_REPO/refs/branches/main" | field 'd["target"]["hash"]')
if [[ -n "$start" && "$start" == "$main" ]]; then ok "main at demo-start"; else fail "main at demo-start (run reset.sh)"; fi

result=$(bb_api "repositories/$APP_REPO/pipelines/?target.branch=main&sort=-created_on&pagelen=1" |
  field 'd["values"][0]["state"].get("result", d["values"][0]["state"])["name"] if d["values"] else "none"')
if [[ "$result" == "SUCCESSFUL" ]]; then
  ok "last app pipeline on main passed"
else
  fail "last app pipeline on main passed (${result:-unknown}; check Pipelines on the app)"
fi

exit "$FAILED"
