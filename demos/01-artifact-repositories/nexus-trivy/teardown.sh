#!/usr/bin/env bash
# Deletes the Lightwell demo repositories created by setup-repos.sh (groups first).
# maven-central is kept, because Nexus creates it by default.
# Also deletes the demo workspace ($HOME/.cache/lightwell-nexus-trivy: app copies, Maven repository, Trivy reports).
# Set REMOVE_CONTAINER=1 to also delete the Podman container, its data volume, and the Trivy cache volume.
# Requires NEXUS_URL, NEXUS_USER, NEXUS_PASSWORD.
set -euo pipefail

: "${NEXUS_URL:?Set NEXUS_URL (run nexusenv)}"
: "${NEXUS_USER:?Set NEXUS_USER (run nexusenv)}"
: "${NEXUS_PASSWORD:?Set NEXUS_PASSWORD (run nexusenv)}"

for name in acmebank_java_repo lightwell-java lightwell-java-remediated lightwell-java-validated; do
  code=$(curl -s -o /dev/null -w '%{http_code}' -u "$NEXUS_USER:$NEXUS_PASSWORD" -X DELETE "$NEXUS_URL/service/rest/v1/repositories/$name")
  echo "DELETE $name ($code)"
done

rm -rf "$HOME/.cache/lightwell-nexus-trivy" && echo "DELETE workspace \$HOME/.cache/lightwell-nexus-trivy"

if [[ "${REMOVE_CONTAINER:-}" == "1" ]]; then
  podman rm -f lightwell-nexus >/dev/null && echo "DELETE container lightwell-nexus"
  podman volume rm lightwell-nexus-data >/dev/null && echo "DELETE volume lightwell-nexus-data"
  podman volume rm lightwell-trivy-cache >/dev/null 2>&1 && echo "DELETE volume lightwell-trivy-cache"
  echo "The Keychain password (lightwell-nexus-password) is kept; the next start-nexus.sh reuses it."
fi
