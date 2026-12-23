#!/usr/bin/env bash
# Read-only checks before presenting the GitLab plugin demo. Prints OK or FAIL per check; exits 1 if any check fails.
#
# Usage: demos/02-remediation-techniques/gitlab-plugin/preflight.sh GROUP
# Requires: glab (logged in), python3.
set -uo pipefail

GROUP="${1:?Usage: $0 GROUP (your GitLab group path)}"
PLUGIN_PROJECT="$GROUP/lightwell-demo-plugin"
APP_PROJECT="$GROUP/lightwell-demo-payments-service"
FAILED=0

ok()   { echo "OK    $1"; }
fail() { echo "FAIL  $1"; FAILED=1; }
enc() { python3 -I -c 'import sys, urllib.parse; print(urllib.parse.quote(sys.argv[1], safe=""))' "$1"; }
field() { python3 -I -c "import json, sys; d = json.load(sys.stdin); print($1)" 2>/dev/null; }

if glab auth status >/dev/null 2>&1; then ok "glab logged in"; else fail "glab logged in (glab auth login)"; exit 1; fi

PLUGIN_API="projects/$(enc "$PLUGIN_PROJECT")"
APP_API="projects/$(enc "$APP_PROJECT")"
for pair in "$PLUGIN_PROJECT:$PLUGIN_API" "$APP_PROJECT:$APP_API"; do
  if glab api "${pair#*:}" >/dev/null 2>&1; then ok "project ${pair%%:*} exists"; else fail "project ${pair%%:*} exists (run create-demo-projects.sh)"; fi
done

if glab api "$PLUGIN_API/variables/LIGHTWELL_TOKEN" >/dev/null 2>&1; then
  ok "variable LIGHTWELL_TOKEN set on the plugin project"
else
  fail "variable LIGHTWELL_TOKEN set on the plugin project (see setup.md)"
fi

open=$(glab api "$APP_API/merge_requests?state=opened" | field 'len(d)')
if [[ "$open" == "0" ]]; then ok "no open merge requests"; else fail "no open merge requests (${open:-?} open; run reset.sh)"; fi

start=$(glab api "$APP_API/repository/tags/demo-start" | field 'd["commit"]["id"]')
main=$(glab api "$APP_API/repository/branches/main" | field 'd["commit"]["id"]')
if [[ -n "$start" && "$start" == "$main" ]]; then ok "main at demo-start"; else fail "main at demo-start (run reset.sh)"; fi

status=$(glab api "$APP_API/pipelines?ref=main&per_page=1" | field 'd[0]["status"] if d else "none"')
if [[ "$status" == "success" ]]; then
  ok "last app pipeline on main passed"
else
  fail "last app pipeline on main passed (${status:-unknown}; check Build > Pipelines on the app)"
fi

exit "$FAILED"
