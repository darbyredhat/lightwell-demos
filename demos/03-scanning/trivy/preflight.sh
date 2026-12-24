#!/usr/bin/env bash
# Read-only checks before recording the Trivy scanning demo. Prints OK or FAIL per check; exits 1 if any check fails.
# Requires NEXUS_URL, NEXUS_USER, NEXUS_PASSWORD. Prints no secrets.
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
WORK="$HOME/.cache/lightwell-trivy-scanning"
TRIVY_IMAGE="docker.io/aquasec/trivy:0.74.0"
APP_PORT=8080
FAILED=0

ok()   { echo "OK    $1"; }
fail() { echo "FAIL  $1"; FAILED=1; }

check() {
  local label="$1"; shift
  if "$@" >/dev/null 2>&1; then ok "$label"; else fail "$label"; fi
}

for tool in podman mvn java jq curl; do
  check "$tool installed" command -v "$tool"
done
check "Podman machine running" podman info

for var in NEXUS_URL NEXUS_USER NEXUS_PASSWORD; do
  if [[ -n "${!var:-}" ]]; then ok "$var set"; else fail "$var set (run nexusenv)"; fi
done
if [[ -n "${NEXUS_URL:-}" && -n "${NEXUS_USER:-}" && -n "${NEXUS_PASSWORD:-}" ]]; then
  if curl -sf -u "$NEXUS_USER:$NEXUS_PASSWORD" "$NEXUS_URL/service/rest/v1/repositories" | grep -q '"acmebank_java_repo"'; then
    ok "Nexus running at $NEXUS_URL with acmebank_java_repo"
  else
    fail "Nexus running at $NEXUS_URL with acmebank_java_repo (run prep.sh)"
  fi
fi

for copy in baseline upstream-fix lightwell; do
  check "workspace copy $copy/ (run prep.sh)" test -f "$WORK/$copy/pom.xml"
done
check "upstream-fix/ uses SnakeYAML 2.0" grep -q '<snakeyaml.version>2.0</snakeyaml.version>' "$WORK/upstream-fix/pom.xml"
check "lightwell/ uses woodstox-core 6.0.3.rhlw-00001" grep -q '<woodstox.version>6.0.3.rhlw-00001</woodstox.version>' "$WORK/lightwell/pom.xml"
check "lightwell/ uses json-path 2.8.0.rhlw-00001" grep -q '<json-path.version>2.8.0.rhlw-00001</json-path.version>' "$WORK/lightwell/pom.xml"
for jar in com/fasterxml/woodstox/woodstox-core/6.0.3.rhlw-00001/woodstox-core-6.0.3.rhlw-00001.jar \
           org/json/json/20220320.0.0.rhlw-00007/json-20220320.0.0.rhlw-00007.jar \
           com/jayway/jsonpath/json-path/2.8.0.rhlw-00001/json-path-2.8.0.rhlw-00001.jar; do
  check "Lightwell jar in the demo Maven repository: ${jar##*/}" test -f "$WORK/m2/$jar"
done
check "lightwell/target/payments-service.jar packaged" test -f "$WORK/lightwell/target/payments-service.jar"
check "no reports left from a previous take (run reset.sh)" test ! -e "$WORK/reports"
if curl -s -o /dev/null "localhost:$APP_PORT"; then
  echo "INFO  port $APP_PORT in use; demo.sh lightwell will start the app on the next free port"
else
  ok "port $APP_PORT free"
fi

check "Trivy image $TRIVY_IMAGE pulled" podman image exists "$TRIVY_IMAGE"
if podman run --rm -v lightwell-trivy-cache:/root/.cache/trivy --entrypoint sh "$TRIVY_IMAGE" -c 'test -s /root/.cache/trivy/db/trivy.db' >/dev/null 2>&1; then
  ok "Trivy vulnerability database cached"
else
  fail "Trivy vulnerability database cached (run prep.sh)"
fi

VEX="$REPO_ROOT/demos/01-artifact-repositories/nexus-trivy/vex/lightwell.openvex.json"
check "workspace VEX matches the Nexus demo's file (run prep.sh)" cmp -s "$VEX" "$WORK/vex/lightwell.openvex.json"
for file in trivy.yaml story.jq; do
  check "workspace $file matches the demo's copy (run prep.sh)" cmp -s "$REPO_ROOT/demos/03-scanning/trivy/workspace/$file" "$WORK/$file"
done
missing=$(python3 -I - "$VEX" <<'PY'
import json, sys
covered = {n for s in json.load(open(sys.argv[1]))["statements"] for n in [s["vulnerability"]["name"], *s["vulnerability"].get("aliases", [])]}
print(" ".join(sorted({"CVE-2022-40152", "CVE-2022-45688", "CVE-2023-5072", "CVE-2026-59171", "CVE-2023-51074"} - covered)))
PY
)
if [[ $? -eq 0 && -z "$missing" ]]; then ok "VEX file covers the 5 CVEs"; else fail "VEX file covers the 5 CVEs (missing: ${missing:-file unreadable})"; fi

advisory=$(jq -r '.statements[] | select(.vulnerability.name == "CVE-2022-40152") | .vulnerability.aliases[] | select(startswith("RHLW-"))' "$VEX" 2>/dev/null | head -1)
if [[ -n "$advisory" ]]; then
  code=$(curl -s -o /dev/null -w '%{http_code}' "https://api.osv.dev/v1/vulns/$advisory")
  if [[ "$code" == "200" ]]; then ok "woodstox-core advisory on osv.dev"; else fail "woodstox-core advisory on osv.dev ($code)"; fi
  echo "INFO  osv.dev tab: https://osv.dev/vulnerability/$advisory"
else
  fail "woodstox-core advisory ID in the VEX file"
fi

exit "$FAILED"
