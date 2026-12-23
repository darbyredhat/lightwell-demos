#!/usr/bin/env bash
# Starts Sonatype Nexus Repository Community Edition in Podman on http://localhost:8081.
# Creates the container and its data volume on the first run, and starts them on later runs.
# On the first run it also replaces Nexus's generated admin password with the one in the macOS
# Keychain (service lightwell-nexus-password), creating that password if it doesn't exist yet.
#
# Usage: demos/01-artifact-repositories/nexus-trivy/start-nexus.sh
# Prints no secrets.
set -euo pipefail

IMAGE="docker.io/sonatype/nexus3:3.99.2"
CONTAINER="lightwell-nexus"
VOLUME="lightwell-nexus-data"
PORT=8081
URL="http://localhost:$PORT"
KEYCHAIN_SERVICE="lightwell-nexus-password"

command -v podman >/dev/null || { echo "podman not found: brew install podman" >&2; exit 1; }

if ! podman info >/dev/null 2>&1; then
  echo "== Starting the Podman machine"
  podman machine start
fi

if podman container exists "$CONTAINER"; then
  echo "== Starting existing container $CONTAINER"
  podman start "$CONTAINER" >/dev/null
else
  echo "== Creating container $CONTAINER ($IMAGE)"
  podman volume exists "$VOLUME" || podman volume create "$VOLUME" >/dev/null
  # The default Java heap is larger than a small Podman machine; 1.2 GB is enough for the demo.
  podman run -d --name "$CONTAINER" -p "$PORT:8081" -v "$VOLUME:/nexus-data" \
    -e INSTALL4J_ADD_VM_PARAMS="-Xms1200m -Xmx1200m -XX:MaxDirectMemorySize=1g -Djava.util.prefs.userRoot=/nexus-data/javaprefs" \
    "$IMAGE" >/dev/null
fi

echo -n "== Waiting for Nexus"
for _ in $(seq 1 90); do
  if [[ "$(curl -s -o /dev/null -w '%{http_code}' "$URL/service/rest/v1/status/writable")" == "200" ]]; then
    echo " ready at $URL"
    break
  fi
  echo -n "."
  sleep 5
done
if [[ "$(curl -s -o /dev/null -w '%{http_code}' "$URL/service/rest/v1/status/writable")" != "200" ]]; then
  echo " not ready after 7.5 minutes. Check: podman logs $CONTAINER" >&2
  exit 1
fi

# First run only: Nexus writes a generated admin password to admin.password until it's changed.
if podman exec "$CONTAINER" test -f /nexus-data/admin.password; then
  if ! security find-generic-password -a "$USER" -s "$KEYCHAIN_SERVICE" >/dev/null 2>&1; then
    security add-generic-password -a "$USER" -s "$KEYCHAIN_SERVICE" -w "$(LC_ALL=C tr -dc 'A-Za-z0-9' </dev/urandom | head -c 24)"
    echo "== Created a Nexus admin password in the Keychain ($KEYCHAIN_SERVICE)"
  fi
  initial="$(podman exec "$CONTAINER" cat /nexus-data/admin.password)"
  # printf drops the newline that security adds, which would otherwise become part of the password.
  code=$(printf '%s' "$(security find-generic-password -a "$USER" -s "$KEYCHAIN_SERVICE" -w)" | curl -s -o /dev/null -w '%{http_code}' \
    -u "admin:$initial" -X PUT -H 'Content-Type: text/plain' --data-binary @- \
    "$URL/service/rest/v1/security/users/admin/change-password")
  if [[ "$code" == "204" ]]; then
    podman exec "$CONTAINER" rm -f /nexus-data/admin.password
    echo "OK    admin password set from the Keychain"
  else
    echo "FAIL  setting the admin password ($code)" >&2
    exit 1
  fi
fi
