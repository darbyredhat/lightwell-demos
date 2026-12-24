#!/usr/bin/env bash
# Read-only checks before presenting the SonarQube reporting demo. Prints OK or FAIL per check; exits 1 if any check fails.
#
# Usage: demos/02-remediation-techniques/sonarqube-reporting/preflight.sh
# Requires: SONAR_TOKEN. Prints no secrets.
set -uo pipefail

DEMO="$(cd "$(dirname "$0")" && pwd)"
SONAR_URL="http://localhost:9000"
SONAR_CONTAINER="lightwell-sonarqube"
PROJECT_KEY="lightwell-payments-service"
GATE="Lightwell"
TRIVY_IMAGE="docker.io/aquasec/trivy:0.74.0"
TRIVY_CACHE="lightwell-trivy-cache"
FAILED=0

ok()   { echo "OK    $1"; }
fail() { echo "FAIL  $1"; FAILED=1; }
check() { local label="$1"; shift; if "$@" >/dev/null 2>&1; then ok "$label"; else fail "$label"; fi; }
sonar_api() { curl -sf -u "$SONAR_TOKEN:" "$SONAR_URL/api/$1"; }

check "mvn installed" command -v mvn
check "python3 installed" command -v python3
if podman info >/dev/null 2>&1; then ok "podman running"; else fail "podman running (podman machine start)"; exit 1; fi
# SonarQube beside the Nexus demo's container needs a 4 GB Podman machine (Nexus was OOM-killed at 3.8 GB).
machine_mb=$(podman machine inspect --format '{{.Resources.Memory}}' 2>/dev/null | head -1)
if [[ -n "$machine_mb" && "$(podman inspect -f '{{.State.Running}}' lightwell-nexus 2>/dev/null)" == "true" ]]; then
  if (( machine_mb >= 4096 )); then ok "Podman machine memory ${machine_mb} MB, enough beside lightwell-nexus"
  else fail "Podman machine memory ${machine_mb} MB with lightwell-nexus running (podman stop lightwell-nexus, or give the machine 4096 MB; see setup.md)"; fi
fi
check "Trivy image $TRIVY_IMAGE pulled" podman image exists "$TRIVY_IMAGE"
check "Trivy DB cached in volume $TRIVY_CACHE (run-demo.sh baseline once)" podman run --rm -v "$TRIVY_CACHE:/c" --entrypoint ls "$TRIVY_IMAGE" /c/db/trivy.db

running=$(podman inspect -f '{{.State.Running}}' "$SONAR_CONTAINER" 2>/dev/null)
if [[ "$running" == "true" ]]; then ok "container $SONAR_CONTAINER running"; else fail "container $SONAR_CONTAINER running (run-demo.sh start)"; exit 1; fi
status=$(curl -s "$SONAR_URL/api/system/status" | python3 -I -c 'import json, sys; print(json.load(sys.stdin)["status"])' 2>/dev/null)
if [[ "$status" == "UP" ]]; then ok "SonarQube UP at $SONAR_URL"; else fail "SonarQube UP at $SONAR_URL (${status:-no answer}; wait, or see podman logs $SONAR_CONTAINER)"; exit 1; fi

if [[ -z "${SONAR_TOKEN:-}" ]]; then fail "SONAR_TOKEN set (see setup.md)"; exit 1; fi
if sonar_api authentication/validate | grep -q '"valid":true'; then ok "SONAR_TOKEN valid"; else fail "SONAR_TOKEN valid (create a new one: My Account > Security)"; exit 1; fi

if sonar_api "qualitygates/show?name=$GATE" | grep -q software_quality_security_issues; then
  ok "gate $GATE with the security issues condition"
else
  fail "gate $GATE with the security issues condition (see setup.md)"
fi
gate=$(sonar_api "qualitygates/get_by_project?project=$PROJECT_KEY" | python3 -I -c 'import json, sys; print(json.load(sys.stdin)["qualityGate"]["name"])' 2>/dev/null)
if [[ "$gate" == "$GATE" ]]; then ok "project $PROJECT_KEY uses gate $GATE"; else fail "project $PROJECT_KEY uses gate $GATE (run reset.sh)"; fi
analyses=$(sonar_api "project_analyses/search?project=$PROJECT_KEY" | python3 -I -c 'import json, sys; print(len(json.load(sys.stdin)["analyses"]))' 2>/dev/null)
if [[ "$analyses" == "0" ]]; then ok "project has no analyses yet"; else fail "project has no analyses yet (${analyses:-?}; run reset.sh)"; fi

missing=$(python3 -I - "$DEMO/vex/lightwell.openvex.json" <<'PY'
import json, sys
covered = {n for s in json.load(open(sys.argv[1]))["statements"] for n in [s["vulnerability"]["name"], *s["vulnerability"].get("aliases", [])]}
print(" ".join(sorted({"CVE-2022-40152", "CVE-2022-45688", "CVE-2023-5072", "CVE-2026-59171"} - covered)))
PY
)
if [[ $? -eq 0 && -z "$missing" ]]; then ok "VEX file covers the 4 CVEs"; else fail "VEX file covers the 4 CVEs (missing: ${missing:-file unreadable})"; fi

exit "$FAILED"
