#!/usr/bin/env bash
# Read-only checks before presenting the Jenkins demo. Prints OK or FAIL per check; exits 1 if any check fails.
#
# Usage: demos/02-remediation-techniques/jenkins/preflight.sh OWNER
# Requires: podman, gh (logged in as OWNER), curl, python3.
# Doesn't check the Lightwell catalog against the public feed: do the dry run in the README's checklist.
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
  curl -s --max-time 20 -K <(printf 'user = "admin:%s"\n' "$(security find-generic-password -a "$USER" -s lightwell-jenkins-admin-password -w 2>/dev/null)") "$JENKINS$1"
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
