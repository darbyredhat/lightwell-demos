#!/usr/bin/env bash
# Puts the Trivy scanning demo back to its starting state between takes: stops the app if a step left it
# running and removes the reports and the SBOM. Keeps the app copies, the demo Maven repository, and the
# Trivy cache, so the next take starts immediately.
#
# Usage: demos/03-scanning/trivy/reset.sh
set -euo pipefail

WORK="$HOME/.cache/lightwell-trivy-scanning"

if [[ -f "$WORK/reports/app.pid" ]]; then
  kill "$(cat "$WORK/reports/app.pid")" 2>/dev/null || true
  echo "OK    stopped the app"
fi
rm -rf "${WORK:?}/reports"
echo "OK    removed the reports in $WORK"
