#!/usr/bin/env bash
# Builds and starts Jenkins for the Lightwell demo in Podman on http://localhost:8090, beside the
# Nexus + Trivy demo's Nexus (lightwell-nexus). Safe to rerun: it rebuilds the image (cached), refreshes the
# secrets, and recreates the container; jobs and build history stay in the volume lightwell-jenkins-home.
#   1. Keychain: reads the GitHub token (lightwell-jenkins-github-token, you create it; see setup.md) and
#      creates the Jenkins admin and Nexus passwords if missing (lightwell-jenkins-admin-password,
#      lightwell-jenkins-nexus-password).
#   2. Nexus: creates or updates the role lightwell-ci-read (read acmebank_java_repo) and the user lightwell-jenkins.
#   3. Builds localhost/lightwell-jenkins with the Lightwell scripts, then (re)creates the container lightwell-jenkins.
#
# Usage: demos/02-remediation-techniques/jenkins/start.sh OWNER
# Requires: podman, curl, python3, NEXUS_URL, NEXUS_USER, NEXUS_PASSWORD (nexusenv), lightwell-nexus running.
# Prints no secrets.
set -euo pipefail

OWNER="${1:?Usage: $0 OWNER (your GitHub user or org)}"
DEMO="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$DEMO/../../.." && pwd)"
IMAGE="localhost/lightwell-jenkins"
CONTAINER="lightwell-jenkins"
VOLUME="lightwell-jenkins-home"
PORT=8090
URL="http://localhost:$PORT"
NEXUS_FROM_CONTAINER="http://host.containers.internal:8081"
TOKEN_SERVICE="lightwell-jenkins-github-token"
ADMIN_SERVICE="lightwell-jenkins-admin-password"
NEXUS_SERVICE="lightwell-jenkins-nexus-password"

: "${NEXUS_URL:?Set NEXUS_URL (run nexusenv)}"
: "${NEXUS_USER:?Set NEXUS_USER (run nexusenv)}"
: "${NEXUS_PASSWORD:?Set NEXUS_PASSWORD (run nexusenv)}"
command -v podman >/dev/null || { echo "podman not found: brew install podman" >&2; exit 1; }
podman info >/dev/null 2>&1 || { echo "Start the Podman machine first: podman machine start" >&2; exit 1; }

keychain() { security find-generic-password -a "$USER" -s "$1" -w 2>/dev/null; }
ensure_password() {  # ensure_password SERVICE: creates a random password in the Keychain if missing
  if ! keychain "$1" >/dev/null; then
    security add-generic-password -a "$USER" -s "$1" -w "$(LC_ALL=C tr -dc 'A-Za-z0-9' </dev/urandom | head -c 24)"
    echo "OK    created a password in the Keychain ($1)"
  fi
}

# 1. Keychain
keychain "$TOKEN_SERVICE" >/dev/null ||
  { echo "GitHub token not in the Keychain ($TOKEN_SERVICE); see setup.md, step 2." >&2; exit 1; }
ensure_password "$ADMIN_SERVICE"
ensure_password "$NEXUS_SERVICE"

# 2. Nexus: a read-only user for Jenkins, so CI never holds the Nexus admin password.
[[ "$(curl -s -o /dev/null -w '%{http_code}' "$NEXUS_URL/service/rest/v1/status/writable")" == "200" ]] ||
  { echo "Nexus not answering at $NEXUS_URL; run demos/01-artifact-repositories/nexus-trivy/start-nexus.sh" >&2; exit 1; }
nexus() {  # nexus METHOD PATH [CONTENT_TYPE]: body from stdin; prints the HTTP status
  curl -s -o /dev/null -w '%{http_code}' -u "$NEXUS_USER:$NEXUS_PASSWORD" -X "$1" \
    -H "Content-Type: ${3:-application/json}" --data-binary @- "$NEXUS_URL/service/rest/v1$2"
}
role='{"id": "lightwell-ci-read", "name": "lightwell-ci-read", "description": "Read acmebank_java_repo (Jenkins)",
  "privileges": ["nx-repository-view-maven2-acmebank_java_repo-read", "nx-repository-view-maven2-acmebank_java_repo-browse"], "roles": []}'
code=$(printf '%s' "$role" | nexus PUT /security/roles/lightwell-ci-read)
[[ "$code" == "404" ]] && code=$(printf '%s' "$role" | nexus POST /security/roles)
[[ "$code" =~ ^20 ]] || { echo "FAIL  Nexus role lightwell-ci-read (HTTP $code)" >&2; exit 1; }
echo "OK    Nexus role lightwell-ci-read"
if [[ "$(curl -s -u "$NEXUS_USER:$NEXUS_PASSWORD" "$NEXUS_URL/service/rest/v1/security/users?userId=lightwell-jenkins")" != *'"userId" : "lightwell-jenkins"'* ]]; then
  # Created with a throwaway password; the real one is set from the Keychain below.
  code=$(python3 -c 'import json, secrets; print(json.dumps({"userId": "lightwell-jenkins", "firstName": "Lightwell", "lastName": "Jenkins",
    "emailAddress": "lightwell-jenkins@example.com", "password": secrets.token_urlsafe(24), "status": "active", "roles": ["lightwell-ci-read"]}))' |
    nexus POST /security/users)
  [[ "$code" == "200" ]] || { echo "FAIL  Nexus user lightwell-jenkins (HTTP $code)" >&2; exit 1; }
fi
code=$(printf '%s' "$(keychain "$NEXUS_SERVICE")" | nexus PUT /security/users/lightwell-jenkins/change-password text/plain)
[[ "$code" == "204" ]] || { echo "FAIL  Nexus user lightwell-jenkins password (HTTP $code)" >&2; exit 1; }
echo "OK    Nexus user lightwell-jenkins (read-only)"

# 3. Image: the container files plus the Lightwell scripts and this demo's scripts, as /opt/lightwell.
CONTEXT="$(mktemp -d /tmp/lw-jenkins-image.XXXXXX)"
trap 'rm -rf "$CONTEXT"' EXIT
cp "$DEMO/container/"* "$CONTEXT/"
mkdir -p "$CONTEXT/lightwell/plugin"
cp "$REPO_ROOT/tools/lightwell-github-plugin/lightwell-github/"*.py "$REPO_ROOT/tools/lightwell-github-plugin/lightwell-github/catalog.json" "$CONTEXT/lightwell/plugin/"
cp -R "$DEMO/scripts" "$CONTEXT/lightwell/scripts"
cp "$DEMO/lightwell-remediate.Jenkinsfile" "$CONTEXT/lightwell/"
echo "== Building $IMAGE (the first build downloads Jenkins and its plugins, a few minutes)"
podman build -q -t "$IMAGE" -f "$CONTEXT/Containerfile" "$CONTEXT" >/dev/null
echo "OK    image $IMAGE"

# Secrets: Configuration as Code reads the files in /run/secrets; Maven reads NEXUS_PASSWORD from the environment.
for pair in "$TOKEN_SERVICE:GITHUB_TOKEN" "$ADMIN_SERVICE:JENKINS_ADMIN_PASSWORD" "$NEXUS_SERVICE:NEXUS_PASSWORD"; do
  printf '%s' "$(keychain "${pair%%:*}")" | podman secret create --replace "${pair%%:*}" - >/dev/null
done
podman volume exists "$VOLUME" || podman volume create "$VOLUME" >/dev/null
podman rm -f "$CONTAINER" >/dev/null 2>&1 || true
podman run -d --name "$CONTAINER" -p "$PORT:8080" -v "$VOLUME:/var/jenkins_home" --memory 1536m \
  -e GITHUB_OWNER="$OWNER" -e NEXUS_URL="$NEXUS_FROM_CONTAINER" \
  --secret "$TOKEN_SERVICE,target=GITHUB_TOKEN" \
  --secret "$ADMIN_SERVICE,target=JENKINS_ADMIN_PASSWORD" \
  --secret "$NEXUS_SERVICE,type=env,target=NEXUS_PASSWORD" \
  "$IMAGE" >/dev/null
echo -n "== Waiting for Jenkins"
for _ in $(seq 1 60); do
  if [[ "$(curl -s -o /dev/null -w '%{http_code}' "$URL/login")" == "200" ]]; then
    echo " ready at $URL"
    echo "Log in as admin; copy the password with: security find-generic-password -a \"\$USER\" -s $ADMIN_SERVICE -w | pbcopy"
    echo "Next: demos/02-remediation-techniques/jenkins/preflight.sh $OWNER"
    exit 0
  fi
  echo -n "."
  sleep 3
done
echo " not ready after 3 minutes. Check: podman logs $CONTAINER" >&2
exit 1
