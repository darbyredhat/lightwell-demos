#!/usr/bin/env bash
# Checks before presenting the Jenkins demo. Prints OK or FAIL per check; exits 1 if any check fails.
# Changes nothing, except one dry run of lightwell-remediate (no push, no pull request), which checks the
# Lightwell catalog against the public feed (it changes without notice) and the "every repo" target.
#
# Usage: demos/02-remediation-techniques/jenkins/preflight.sh OWNER
# Requires: podman, gh (logged in as OWNER), curl, python3.
set -uo pipefail

OWNER="${1:?Usage: $0 OWNER (your GitHub user or org)}"
APP_REPO="$OWNER/lightwell-demo-payments-jenkins"
RULESET="lightwell-demo-required-check"
JENKINS="http://localhost:8090"
NEXUS="http://localhost:8081"
WOODSTOX_POM="com/fasterxml/woodstox/woodstox-core/6.0.3.rhlw-00001/woodstox-core-6.0.3.rhlw-00001.pom"
FAILED=0

ok()   { echo "OK    $1"; }
fail() { echo "FAIL  $1"; FAILED=1; }
running() { [[ "$(podman inspect -f '{{.State.Running}}' "$1" 2>/dev/null)" == "true" ]]; }
# Jenkins API as admin; the password goes through a curl config on a pipe, never on the command line.
jenkins_api() {
  curl -s --max-time 20 -K <(printf 'user = "admin:%s"\n' "$(security find-generic-password -a "$USER" -s lightwell-jenkins-admin-password -w 2>/dev/null)") \
    -b "$COOKIES" -c "$COOKIES" "$JENKINS$1" "${@:2}"
}
COOKIES="$(mktemp /tmp/lw-jenkins-preflight.XXXXXX)"
trap 'rm -f "$COOKIES"' EXIT
last_build() { jenkins_api "/job/$1/api/json?tree=lastBuild%5Bnumber%5D" | python3 -c 'import json, sys; b = json.load(sys.stdin)["lastBuild"]; print(b["number"] if b else 0)' 2>/dev/null; }
# dry_run_matches TARGET_REPO: runs lightwell-remediate with DRY_RUN and prints the Matches count it reports.
dry_run_matches() {
  local before crumb number log
  before=$(last_build lightwell-remediate)
  crumb=$(jenkins_api /crumbIssuer/api/json | python3 -c 'import json, sys; d = json.load(sys.stdin); print(d["crumbRequestField"] + ":" + d["crumb"])' 2>/dev/null)
  jenkins_api /job/lightwell-remediate/buildWithParameters -X POST -H "$crumb" --data-urlencode "TARGET_REPO=$1" --data DRY_RUN=true -o /dev/null
  for _ in $(seq 1 45); do
    number=$(last_build lightwell-remediate)
    if [[ -n "$number" ]] && (( number > before )); then
      log=$(jenkins_api "/job/lightwell-remediate/$number/consoleText")
      if [[ "$log" == *$'\nFinished: '* ]]; then sed -n 's/.*Matches: \([0-9]*\).*/\1/p' <<<"$log" | tail -1; return; fi
    fi
    sleep 2
  done
}

if podman info >/dev/null 2>&1; then ok "podman running"; else fail "podman running (podman machine start)"; exit 1; fi
machine_mb=$(podman machine inspect --format '{{.Resources.Memory}}' 2>/dev/null | head -1)
if [[ -n "$machine_mb" ]] && (( machine_mb >= 6144 )); then
  ok "Podman machine memory ${machine_mb} MB, enough for Nexus and Jenkins"
else
  fail "Podman machine memory ${machine_mb:-?} MB (Nexus and Jenkins need 6144 MB or more; see setup.md)"
fi

if running lightwell-nexus && [[ "$(curl -s -o /dev/null -w '%{http_code}' "$NEXUS/service/rest/v1/status/writable")" == "200" ]]; then
  ok "Nexus up at $NEXUS"
else
  fail "Nexus up at $NEXUS (demos/01-artifact-repositories/nexus-trivy/start-nexus.sh)"; exit 1
fi
if running lightwell-jenkins && [[ "$(curl -s -o /dev/null -w '%{http_code}' "$JENKINS/login")" == "200" ]]; then
  ok "Jenkins up at $JENKINS"
else
  fail "Jenkins up at $JENKINS (nexusenv, then start.sh $OWNER)"; exit 1
fi

jobs=$(jenkins_api "/api/json?tree=jobs%5Bname%5D" | python3 -c 'import json, sys; print(" ".join(sorted(j["name"] for j in json.load(sys.stdin)["jobs"])))' 2>/dev/null)
if [[ "$jobs" == "lightwell-remediate payments-service" ]]; then
  ok "admin login, jobs lightwell-remediate and payments-service"
else
  fail "admin login, jobs lightwell-remediate and payments-service (got: ${jobs:-no answer}; rerun start.sh)"
fi

if podman exec lightwell-jenkins sh -c "curl -sf -o /dev/null -u \"lightwell-jenkins:\$NEXUS_PASSWORD\" \"\$NEXUS_URL/repository/acmebank_java_repo/$WOODSTOX_POM\""; then
  ok "Jenkins reads Lightwell builds through acmebank_java_repo (user lightwell-jenkins)"
else
  fail "Jenkins reads Lightwell builds through acmebank_java_repo (nexusenv, then rerun start.sh; check setup-repos.sh ran)"
fi

# The token is checked from inside the container, so it never leaves Jenkins' secrets.
token=$(podman exec lightwell-jenkins sh -c 'printf "Authorization: Bearer %s\n" "$(cat /run/secrets/GITHUB_TOKEN)" |
  curl -s -o /dev/null -D - -H @- https://api.github.com/user' 2>/dev/null | tr -d '\r')
scopes=$(sed -n 's/^x-oauth-scopes: //Ip' <<<"$token")
expires=$(sed -n 's/^github-authentication-token-expiration: //Ip' <<<"$token")
if [[ "$token" == HTTP/*" 200"* && ", $scopes," == *", repo,"* ]]; then
  ok "GitHub token works, repo scope (expires ${expires:-never})"
else
  fail "GitHub token works, repo scope (replace it in the Keychain, then rerun start.sh; see setup.md)"
fi

matches=$(dry_run_matches "$APP_REPO")
if [[ "$matches" == "2" ]]; then ok "dry run on $APP_REPO: Matches 2 (catalog matches the feed)"
else fail "dry run on $APP_REPO: Matches 2 (got ${matches:-no result}; see the README's Troubleshooting)"; fi
matches=$(dry_run_matches "$OWNER/lightwell-demo-payments-tekton")
if [[ "$matches" == "2" ]]; then ok "dry run on $OWNER/lightwell-demo-payments-tekton: Matches 2 (Part 2's second repo)"
else fail "dry run on $OWNER/lightwell-demo-payments-tekton: Matches 2 (got ${matches:-no result}; reset that repo with the Tekton demo's reset.sh)"; fi

main_build=$(jenkins_api "/job/payments-service/job/main/lastBuild/api/json?tree=result" | python3 -c 'import json, sys; print(json.load(sys.stdin)["result"])' 2>/dev/null)
if [[ "$main_build" == "SUCCESS" ]]; then
  ok "payments-service main built green (Maven cache warm)"
else
  fail "payments-service main built green (${main_build:-no build yet}; Jenkins > payments-service > Scan Repository Now)"
fi

if gh auth status >/dev/null 2>&1; then ok "gh logged in"; else fail "gh logged in (gh auth login)"; exit 1; fi

enforcement=$(gh api "repos/$APP_REPO/rulesets" --jq ".[] | select(.name == \"$RULESET\") | .enforcement" 2>/dev/null)
if [[ "$enforcement" == "active" ]]; then
  ok "jenkins/mvn-verify required on main"
else
  fail "jenkins/mvn-verify required on main (ruleset ${enforcement:-missing}; see setup.md)"
fi

open=$(gh pr list -R "$APP_REPO" --state open --json number --jq 'length' 2>/dev/null)
if [[ "$open" == "0" ]]; then ok "no open PRs"; else fail "no open PRs (${open:-?} open; run reset.sh)"; fi

if gh api "repos/$APP_REPO/git/ref/heads/lightwell/remediations" >/dev/null 2>&1; then
  fail "no lightwell/remediations branch (run reset.sh)"
else
  ok "no lightwell/remediations branch"
fi

start=$(gh api "repos/$APP_REPO/git/ref/tags/demo-start" --jq .object.sha 2>/dev/null)
main=$(gh api "repos/$APP_REPO/git/ref/heads/main" --jq .object.sha 2>/dev/null)
if [[ -n "$start" && "$start" == "$main" ]]; then ok "main at demo-start"; else fail "main at demo-start (run reset.sh)"; fi

exit "$FAILED"
