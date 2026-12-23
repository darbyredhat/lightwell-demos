#!/usr/bin/env bash
# Read-only checks before presenting the Nexus demo. Prints OK or FAIL per check; exits 1 if any check fails.
# Requires NEXUS_URL, NEXUS_USER, NEXUS_PASSWORD. Prints no secrets.
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
FAILED=0

ok()   { echo "OK    $1"; }
fail() { echo "FAIL  $1"; FAILED=1; }

check() {
  local label="$1"; shift
  if "$@" >/dev/null 2>&1; then ok "$label"; else fail "$label"; fi
}

for var in NEXUS_URL NEXUS_USER NEXUS_PASSWORD; do
  if [[ -n "${!var:-}" ]]; then ok "$var set"; else fail "$var set"; fi
done
check "mvn installed" command -v mvn
check "app pom has woodstox 6.0.3 (run the Reset command if not)" grep -q '<woodstox.version>6.0.3</woodstox.version>' "$REPO_ROOT/apps/payments-service/pom.xml"

if [[ -z "${NEXUS_URL:-}" || -z "${NEXUS_USER:-}" || -z "${NEXUS_PASSWORD:-}" ]]; then
  echo "Skipping instance checks: run nexusenv first."
  exit 1
fi

code=$(curl -s -o /dev/null -w '%{http_code}' "$NEXUS_URL/service/rest/v1/status/writable")
if [[ "$code" == "200" ]]; then
  ok "Nexus running at $NEXUS_URL"
else
  fail "Nexus running at $NEXUS_URL ($code; run demos/01-artifact-repositories/nexus-trivy/start-nexus.sh)"
  exit 1
fi

code=$(curl -s -o /dev/null -w '%{http_code}' -u "$NEXUS_USER:$NEXUS_PASSWORD" "$NEXUS_URL/service/rest/v1/status/check")
if [[ "$code" == "200" ]]; then ok "Nexus login works"; else fail "Nexus login works ($code)"; fi

eula=$(curl -s -u "$NEXUS_USER:$NEXUS_PASSWORD" "$NEXUS_URL/service/rest/v1/system/eula" |
  python3 -I -c 'import json, sys; print(json.load(sys.stdin)["accepted"])' 2>/dev/null)
if [[ "$eula" == "True" ]]; then ok "Community Edition EULA accepted"; else fail "Community Edition EULA accepted (sign in at $NEXUS_URL and accept it; see setup.md)"; fi

members() {
  curl -s -u "$NEXUS_USER:$NEXUS_PASSWORD" "$NEXUS_URL/service/rest/v1/repositories/maven/group/$1" |
    python3 -I -c 'import json, sys; print(",".join(json.load(sys.stdin)["group"]["memberNames"]))' 2>/dev/null
}
for expected in "lightwell-java:lightwell-java-remediated,lightwell-java-validated" "acmebank_java_repo:lightwell-java,maven-central"; do
  name="${expected%%:*}"
  want="${expected#*:}"
  got="$(members "$name")"
  if [[ "$got" == "$want" ]]; then ok "group $name = $want"; else fail "group $name = $want (got: ${got:-missing}; rerun setup-repos.sh)"; fi
done

for version in 6.0.3 6.0.3.rhlw-00001; do
  code=$(curl -s -o /dev/null -w '%{http_code}' -u "$NEXUS_USER:$NEXUS_PASSWORD" \
    "$NEXUS_URL/repository/acmebank_java_repo/com/fasterxml/woodstox/woodstox-core/$version/woodstox-core-$version.jar")
  if [[ "$code" == "200" ]]; then ok "woodstox-core $version through acmebank_java_repo"; else fail "woodstox-core $version through acmebank_java_repo ($code)"; fi
done

TRIVY_IMAGE="docker.io/aquasec/trivy:0.74.0"
check "Trivy image $TRIVY_IMAGE pulled (podman pull $TRIVY_IMAGE)" podman image exists "$TRIVY_IMAGE"
if podman run --rm -v lightwell-trivy-cache:/root/.cache/trivy --entrypoint sh "$TRIVY_IMAGE" -c 'test -s /root/.cache/trivy/db/trivy.db' >/dev/null 2>&1; then
  ok "Trivy vulnerability database cached"
else
  fail "Trivy vulnerability database cached (run run-demo.sh baseline once, online)"
fi
DEMO="$REPO_ROOT/demos/01-artifact-repositories/nexus-trivy"
if python3 -I - "$DEMO/vex/lightwell.openvex.json" <<'PY' >/dev/null 2>&1
import json, sys
doc = json.load(open(sys.argv[1]))
have = {(s["vulnerability"]["name"], p["@id"]) for s in doc["statements"] if s["status"] == "fixed" for p in s["products"]}
need = {("CVE-2022-40152", "pkg:maven/com.fasterxml.woodstox/woodstox-core@6.0.3.rhlw-00001"),
        ("CVE-2022-45688", "pkg:maven/org.json/json@20220320.0.0.rhlw-00007")}
sys.exit(0 if doc["@context"].startswith("https://openvex.dev/ns/") and need <= have else 1)
PY
then ok "vex/lightwell.openvex.json covers woodstox and org.json"; else fail "vex/lightwell.openvex.json covers woodstox and org.json (run vex/generate-vex.py)"; fi

exit "$FAILED"
