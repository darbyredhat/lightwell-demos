#!/usr/bin/env bash
# Creates the company repository on Cloudsmith and its Maven upstreams, in the same order as the
# Nexus and Artifactory demos (lower priority number wins):
#   acmebank-java-repo           (private repository)
#     1 lightwell-java-remediated  (Maven upstream, Cache and Proxy)
#     2 lightwell-java-validated   (Maven upstream, Cache and Proxy)
#     3 maven-central              (Maven upstream, Cache and Proxy)
# Leaves existing repositories and upstreams unchanged: an upstream whose URL is already set up is skipped.
#
# Usage: demos/01-artifact-repositories/cloudsmith/setup-repos.sh    (public demo feeds, no Lightwell credentials)
# Requires CLOUDSMITH_API_KEY and CLOUDSMITH_WORKSPACE (run cloudsmithenv). Prints no secrets.
set -euo pipefail

: "${CLOUDSMITH_API_KEY:?Set CLOUDSMITH_API_KEY (run cloudsmithenv)}"
: "${CLOUDSMITH_WORKSPACE:?Set CLOUDSMITH_WORKSPACE (run cloudsmithenv)}"
REPO="${CLOUDSMITH_REPO:-acmebank-java-repo}"
LIGHTWELL_BASE="https://packages.redhat.com/lightwell/public-lightwell-demo/java"
API="https://api.cloudsmith.io/v1/repos/$CLOUDSMITH_WORKSPACE"
OUT="$(mktemp)"
trap 'rm -f "$OUT"' EXIT

# Calls the API; prints the HTTP status and leaves the body in $OUT.
api() {
  local method="$1" url="$2" body="${3:-}"
  if [[ -n "$body" ]]; then
    curl -s -o "$OUT" -w '%{http_code}' -X "$method" -H "X-Api-Key: $CLOUDSMITH_API_KEY" \
      -H 'Content-Type: application/json' "$url" -d "$body"
  else
    curl -s -o "$OUT" -w '%{http_code}' -X "$method" -H "X-Api-Key: $CLOUDSMITH_API_KEY" "$url"
  fi
}

fail() { echo "FAIL  $1: $(head -c 400 "$OUT")"; exit 1; }

code=$(api GET "$API/$REPO/")
if [[ "$code" == "200" ]]; then
  echo "SKIP  repository $REPO (already exists; left unchanged)"
elif [[ "$code" == "404" ]]; then
  body=$(python3 -I -c 'import json, sys; print(json.dumps({"name": sys.argv[1], "slug": sys.argv[1], "repository_type_str": "Private"}))' "$REPO")
  code=$(api POST "$API/" "$body")
  [[ "$code" == 2* ]] && echo "OK    repository $REPO created ($code)" || fail "create repository $REPO ($code)"
else
  fail "look up repository $REPO ($code)"
fi

code=$(api GET "$API/$REPO/upstream/maven/")
[[ "$code" == "200" ]] || fail "list upstreams ($code)"
existing="$(cat "$OUT")"

add_upstream() {
  local name="$1" priority="$2" url="$3" found body
  found=$(python3 -I -c '
import json, sys
url = sys.argv[1].rstrip("/")
for u in json.loads(sys.argv[2]):
    if u.get("upstream_url", "").rstrip("/") == url:
        print("%s (priority %s, mode %s)" % (u.get("name"), u.get("priority"), u.get("mode")))
        break' "$url" "$existing")
  if [[ -n "$found" ]]; then
    echo "SKIP  $name: $url is already an upstream as $found"
    return
  fi
  body=$(python3 -I -c '
import json, sys
name, priority, url = sys.argv[1:4]
print(json.dumps({"name": name, "priority": int(priority), "upstream_url": url,
                  "mode": "Cache and Proxy", "auth_mode": "None", "verify_ssl": True, "is_active": True}))' \
    "$name" "$priority" "$url")
  code=$(api POST "$API/$REPO/upstream/maven/" "$body")
  [[ "$code" == 2* ]] && echo "OK    upstream $name (priority $priority) created ($code)" || fail "create upstream $name ($code)"
}

add_upstream lightwell-java-remediated 1 "$LIGHTWELL_BASE/remediated/"
add_upstream lightwell-java-validated 2 "$LIGHTWELL_BASE/validated/"
add_upstream maven-central 3 "https://repo1.maven.org/maven2/"

echo
echo "Maven URL: https://dl.cloudsmith.io/basic/$CLOUDSMITH_WORKSPACE/$REPO/maven/"
