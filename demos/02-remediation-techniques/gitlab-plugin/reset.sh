#!/usr/bin/env bash
# Puts the GitLab plugin demo app project back to its starting state (before and after each run):
# closes open merge requests, deletes lightwell/remediations, and moves main back to the
# demo-start tag (undoing a merged merge request without revert commits).
#
# Usage: demos/02-remediation-techniques/gitlab-plugin/reset.sh GROUP
# Requires: glab (logged in), git, python3.
set -euo pipefail

GROUP="${1:?Usage: $0 GROUP (your GitLab group path)}"
APP_PROJECT="$GROUP/lightwell-demo-payments-service"
enc() { python3 -I -c 'import sys, urllib.parse; print(urllib.parse.quote(sys.argv[1], safe=""))' "$1"; }
API="projects/$(enc "$APP_PROJECT")"

for iid in $(glab api "$API/merge_requests?state=opened" | python3 -I -c 'import json, sys; print(" ".join(str(m["iid"]) for m in json.load(sys.stdin)))'); do
  glab api -X PUT "$API/merge_requests/$iid" -f state_event=close >/dev/null
  echo "OK    closed merge request !$iid"
done

if glab api "$API/repository/branches/$(enc lightwell/remediations)" >/dev/null 2>&1; then
  glab api -X DELETE "$API/repository/branches/$(enc lightwell/remediations)" >/dev/null
  echo "OK    deleted branch lightwell/remediations"
fi

START_SHA=$(glab api "$API/repository/tags/demo-start" | python3 -I -c 'import json, sys; print(json.load(sys.stdin)["commit"]["id"])')
MAIN_SHA=$(glab api "$API/repository/branches/main" | python3 -I -c 'import json, sys; print(json.load(sys.stdin)["commit"]["id"])')
if [[ "$MAIN_SHA" == "$START_SHA" ]]; then
  echo "SKIP  main already at demo-start"
else
  # The API can't move a branch, so force-push the tag's commit to main (allowed by create-demo-projects.sh).
  WORK="$(mktemp -d /tmp/lw-demo6-reset.XXXXXX)"
  trap 'rm -rf "$WORK"' EXIT
  git -C "$WORK" init -q
  GIT_AUTH=(-c credential.helper= -c credential.helper='!glab auth git-credential')
  git -C "$WORK" "${GIT_AUTH[@]}" fetch -q "https://gitlab.com/$APP_PROJECT.git" "refs/tags/demo-start"
  git -C "$WORK" "${GIT_AUTH[@]}" push -q --force "https://gitlab.com/$APP_PROJECT.git" "FETCH_HEAD:refs/heads/main"
  echo "OK    main moved back to demo-start (${START_SHA:0:7})"
fi
