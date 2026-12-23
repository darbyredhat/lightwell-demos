#!/usr/bin/env bash
# Puts the SonarQube reporting demo back to its starting state (before and after each run):
# deletes the SonarQube project and creates it again with the Lightwell gate (an empty history),
# and removes the app copies and reports in the workspace. Keeps the demo Maven repository and
# the Trivy cache, so the next run stays fast.
#
# Usage: demos/02-remediation-techniques/sonarqube-reporting/reset.sh
# Requires: curl, and SONAR_TOKEN.
set -euo pipefail

SONAR_URL="http://localhost:9000"
PROJECT_KEY="lightwell-payments-service"
GATE="Lightwell"
WORK="$HOME/.cache/lightwell-sonarqube"

: "${SONAR_TOKEN:?Export SONAR_TOKEN first (see setup.md)}"
sonar_api() { local method="$1" path="$2"; shift 2; curl -sf -u "$SONAR_TOKEN:" -X "$method" "$SONAR_URL/api/$path" "$@"; }

if sonar_api GET "projects/search?projects=$PROJECT_KEY" | grep -q "\"key\":\"$PROJECT_KEY\""; then
  sonar_api POST projects/delete -d project="$PROJECT_KEY"
  echo "OK    deleted project $PROJECT_KEY"
fi
sonar_api POST projects/create -d project="$PROJECT_KEY" -d name=payments-service >/dev/null
sonar_api POST qualitygates/select -d gateName="$GATE" -d projectKey="$PROJECT_KEY"
echo "OK    created project $PROJECT_KEY with gate $GATE"

rm -rf "${WORK:?}/baseline" "$WORK/remediated" "$WORK/out" "$WORK/catalog.json"
echo "OK    removed the app copies and reports in $WORK"
