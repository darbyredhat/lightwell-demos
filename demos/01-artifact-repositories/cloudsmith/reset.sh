#!/usr/bin/env bash
# Puts the Cloudsmith demo back to its starting state, ready for another run:
#   - deletes the firewall policy (firewall.sh off)
#   - removes the lightwell-advisory tag from the Lightwell builds
#   - releases every quarantined Woodstox and org.json package
# Cached packages stay in Cloudsmith, so the next run downloads nothing new.
#
# Usage: demos/01-artifact-repositories/cloudsmith/reset.sh
# Requires CLOUDSMITH_API_KEY and CLOUDSMITH_WORKSPACE (run cloudsmithenv). Prints no secrets.
set -euo pipefail

: "${CLOUDSMITH_API_KEY:?Set CLOUDSMITH_API_KEY (run cloudsmithenv)}"
: "${CLOUDSMITH_WORKSPACE:?Set CLOUDSMITH_WORKSPACE (run cloudsmithenv)}"
DEMO="$(cd "$(dirname "$0")" && pwd)"
REPO="${CLOUDSMITH_REPO:-acmebank-java-repo}"
API="https://api.cloudsmith.io/v1/packages/$CLOUDSMITH_WORKSPACE/$REPO"

"$DEMO/firewall.sh" off

curl -s -G -H "X-Api-Key: $CLOUDSMITH_API_KEY" "$API/" \
  --data-urlencode 'query=name:^woodstox-core$ OR name:^json$' --data-urlencode "page_size=50" |
python3 -I -c '
import json, sys
for p in json.load(sys.stdin):
    tags = {t for ts in (p.get("tags") or {}).values() for t in ts}
    print(p["slug_perm"], p["name"], p["version"], p.get("status_str"), "tagged" if "lightwell-advisory" in tags else "-")' |
while read -r slug name version status tagged; do
  if [[ "$tagged" == "tagged" ]]; then
    code=$(curl -s -o /dev/null -w '%{http_code}' -X POST -H "X-Api-Key: $CLOUDSMITH_API_KEY" -H 'Content-Type: application/json' \
      "$API/$slug/tag/" -d '{"action": "Remove", "tags": ["lightwell-advisory"]}')
    [[ "$code" == 2* ]] && echo "OK    $name $version: removed tag lightwell-advisory" || echo "FAIL  $name $version: remove tag ($code)"
  fi
  if [[ "$status" == "Quarantined" ]]; then
    code=$(curl -s -o /dev/null -w '%{http_code}' -X POST -H "X-Api-Key: $CLOUDSMITH_API_KEY" -H 'Content-Type: application/json' \
      "$API/$slug/quarantine/" -d '{"release": true}')
    [[ "$code" == 2* ]] && echo "OK    $name $version: released from quarantine" || echo "FAIL  $name $version: release ($code)"
  fi
done

"$DEMO/firewall.sh" status
