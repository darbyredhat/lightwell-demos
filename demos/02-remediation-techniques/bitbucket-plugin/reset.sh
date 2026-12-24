#!/usr/bin/env bash
# Puts the Bitbucket plugin demo app repo back to its starting state (before and after each run):
# declines open pull requests, deletes lightwell/remediations, and moves main back to the
# demo-start tag (undoing a merged pull request without revert commits).
#
# Usage: demos/02-remediation-techniques/bitbucket-plugin/reset.sh WORKSPACE
# Requires: git, curl, python3, and BITBUCKET_API_TOKEN (bbenv).
set -euo pipefail

WORKSPACE="${1:?Usage: $0 WORKSPACE (your Bitbucket workspace ID)}"
APP_REPO="$WORKSPACE/lightwell-demo-payments-service"
API="https://api.bitbucket.org/2.0"

: "${BITBUCKET_API_TOKEN:?Run bbenv first (see setup.md)}"
bb_api() {  # bb_api METHOD PATH: prints the response; fails on HTTP errors
  curl -sf -X "$1" "$API/$2" -K <(printf 'header = "Authorization: Bearer %s"\n' "$BITBUCKET_API_TOKEN") -H "Accept: application/json"
}
field() { python3 -I -c "import json, sys; d = json.load(sys.stdin); print($1)"; }
GIT_AUTH=(-c credential.helper= -c 'credential.helper=!f() { echo username=x-bitbucket-api-token-auth; echo "password=$BITBUCKET_API_TOKEN"; }; f')

for id in $(bb_api GET "repositories/$APP_REPO/pullrequests?state=OPEN" | field '" ".join(str(p["id"]) for p in d["values"])'); do
  bb_api POST "repositories/$APP_REPO/pullrequests/$id/decline" >/dev/null
  echo "OK    declined pull request #$id"
done

if bb_api GET "repositories/$APP_REPO/refs/branches/lightwell%2Fremediations" >/dev/null 2>&1; then
  bb_api DELETE "repositories/$APP_REPO/refs/branches/lightwell%2Fremediations" >/dev/null
  echo "OK    deleted branch lightwell/remediations"
fi

START_SHA=$(bb_api GET "repositories/$APP_REPO/refs/tags/demo-start" | field 'd["target"]["hash"]')
MAIN_SHA=$(bb_api GET "repositories/$APP_REPO/refs/branches/main" | field 'd["target"]["hash"]')
if [[ "$MAIN_SHA" == "$START_SHA" ]]; then
  echo "SKIP  main already at demo-start"
else
  # The API can't move a branch, so force-push the tag's commit to main.
  WORK="$(mktemp -d /tmp/lw-bitbucket-reset.XXXXXX)"
  trap 'rm -rf "$WORK"' EXIT
  git -C "$WORK" init -q
  git -C "$WORK" "${GIT_AUTH[@]}" fetch -q "https://bitbucket.org/$APP_REPO.git" "refs/tags/demo-start"
  git -C "$WORK" "${GIT_AUTH[@]}" push -q --force "https://bitbucket.org/$APP_REPO.git" "FETCH_HEAD:refs/heads/main"
  echo "OK    main moved back to demo-start (${START_SHA:0:7})"
fi
