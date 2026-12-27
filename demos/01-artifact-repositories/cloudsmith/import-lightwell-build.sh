#!/usr/bin/env bash
# Workaround: Cloudsmith proxies some Lightwell builds from the Lightwell upstream but never caches them
# (found 2026-12-26: woodstox-core 6.0.3.rhlw-00001 and json 20220320.0.0.rhlw-00003; both lack the
# .sha512 files that json 20220320.0.0.rhlw-00007, which caches fine, has). An uncached package isn't
# scanned or covered by policies, so this script copies the build into acmebank-java-repo instead:
# it downloads the jar and pom from the public Lightwell feed, checks them against the feed's
# .sha256 files, verifies the jar against Red Hat's signed SLSA provenance with cosign
# (pnc-provenance-signing-key-1.pub), and uploads them unchanged. Skips a build that is already in
# the repository.
#
# Usage: demos/01-artifact-repositories/cloudsmith/import-lightwell-build.sh [group:artifact:version ...]
#        (default: woodstox-core 6.0.3.rhlw-00001 and json 20220320.0.0.rhlw-00003)
# Requires CLOUDSMITH_API_KEY and CLOUDSMITH_WORKSPACE (run cloudsmithenv). Prints no secrets.
set -euo pipefail

: "${CLOUDSMITH_API_KEY:?Set CLOUDSMITH_API_KEY (run cloudsmithenv)}"
: "${CLOUDSMITH_WORKSPACE:?Set CLOUDSMITH_WORKSPACE (run cloudsmithenv)}"
REPO="${CLOUDSMITH_REPO:-acmebank-java-repo}"
FEED="https://packages.redhat.com/lightwell/public-lightwell-demo/java/remediated"
API="https://api.cloudsmith.io/v1"
KEY="$(cd "$(dirname "$0")" && pwd)/pnc-provenance-signing-key-1.pub"
WORK="$(mktemp -d)"
command -v cosign >/dev/null || { echo "cosign is required (brew install cosign)" >&2; exit 1; }
trap 'rm -rf "$WORK"' EXIT

[[ $# -gt 0 ]] || set -- com.fasterxml.woodstox:woodstox-core:6.0.3.rhlw-00001 org.json:json:20220320.0.0.rhlw-00003

json_field() { python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1]))[sys.argv[2]])' "$1" "$2"; }

# Downloads one file from the feed and checks it against the feed's .sha256.
download() {
  local url="$1" out="$2" expected actual
  curl -sf -o "$out" "$url" || { echo "FAIL  download $url"; exit 1; }
  expected=$(curl -sf "$url.sha256" | awk '{print $1}') || { echo "FAIL  download $url.sha256"; exit 1; }
  actual=$(shasum -a 256 "$out" | awk '{print $1}')
  [[ "$expected" == "$actual" ]] || { echo "FAIL  checksum $(basename "$out"): feed says $expected, got $actual"; exit 1; }
  echo "OK    $(basename "$out") matches the feed's SHA-256"
}

# Uploads one file to Cloudsmith's file store and prints its identifier.
upload_file() {
  local file="$1" body code
  body=$(python3 -I -c 'import json, sys; print(json.dumps({"filename": sys.argv[1], "md5_checksum": sys.argv[2]}))' \
    "$(basename "$file")" "$(md5 -q "$file")")
  code=$(curl -s -o "$WORK/file.json" -w '%{http_code}' -X POST -H "X-Api-Key: $CLOUDSMITH_API_KEY" \
    -H 'Content-Type: application/json' "$API/files/$CLOUDSMITH_WORKSPACE/$REPO/" -d "$body")
  [[ "$code" == 2* ]] || { echo "FAIL  request upload for $(basename "$file") ($code): $(head -c 300 "$WORK/file.json")" >&2; exit 1; }
  python3 -I -c '
import json, sys
d = json.load(open(sys.argv[1]))
with open(sys.argv[2], "w") as f:
    for k, v in (d.get("upload_fields") or {}).items():
        f.write("--form-string\n%s=%s\n" % (k, v))' "$WORK/file.json" "$WORK/fields.args"
  if [[ -s "$WORK/fields.args" ]]; then
    local args=()
    while IFS= read -r line; do args+=("$line"); done < "$WORK/fields.args"
    code=$(curl -s -o /dev/null -w '%{http_code}' -X POST "${args[@]}" -F "file=@$file" "$(json_field "$WORK/file.json" upload_url)")
  else
    code=$(curl -s -o /dev/null -w '%{http_code}' -X PUT -H "X-Api-Key: $CLOUDSMITH_API_KEY" \
      --upload-file "$file" "$(json_field "$WORK/file.json" upload_url)")
  fi
  [[ "$code" == 2* ]] || { echo "FAIL  upload $(basename "$file") ($code)" >&2; exit 1; }
  json_field "$WORK/file.json" identifier
}

import_build() {
  local group artifact version path base found jar_id pom_id body code slug status
  IFS=: read -r group artifact version <<< "$1"
  base="$artifact-$version"
  path="${group//.//}/$artifact/$version/$base"

  found=$(curl -s -G -H "X-Api-Key: $CLOUDSMITH_API_KEY" "$API/packages/$CLOUDSMITH_WORKSPACE/$REPO/" \
    --data-urlencode "query=filename:$base.jar" | python3 -I -c 'import json, sys; print(len(json.load(sys.stdin)))')
  if [[ "$found" != "0" ]]; then
    echo "SKIP  $group:$artifact:$version (already in $REPO)"
    return
  fi

  download "$FEED/$path.jar" "$WORK/$base.jar"
  download "$FEED/$path.pom" "$WORK/$base.pom"
  curl -sf -o "$WORK/$base.provenance.sigstore.json" "$FEED/$path.provenance.sigstore.json" ||
    { echo "FAIL  download $base.provenance.sigstore.json"; exit 1; }
  if cosign verify-blob-attestation --type https://slsa.dev/provenance/v1 --key "$KEY" \
      --bundle "$WORK/$base.provenance.sigstore.json" "$WORK/$base.jar" >/dev/null 2>&1; then
    echo "OK    $base.jar matches Red Hat's signed provenance (cosign verified)"
  else
    echo "FAIL  $base.jar doesn't match Red Hat's signed provenance; not uploading"
    exit 1
  fi
  jar_id=$(upload_file "$WORK/$base.jar")
  pom_id=$(upload_file "$WORK/$base.pom")

  body=$(python3 -I -c '
import json, sys
jar, pom, group, artifact, version = sys.argv[1:6]
print(json.dumps({"package_file": jar, "pom_file": pom, "group_id": group, "artifact_id": artifact, "version": version}))' \
    "$jar_id" "$pom_id" "$group" "$artifact" "$version")
  code=$(curl -s -o "$WORK/pkg.json" -w '%{http_code}' -X POST -H "X-Api-Key: $CLOUDSMITH_API_KEY" \
    -H 'Content-Type: application/json' "$API/packages/$CLOUDSMITH_WORKSPACE/$REPO/upload/maven/" -d "$body")
  [[ "$code" == 2* ]] || { echo "FAIL  create package $base ($code): $(head -c 300 "$WORK/pkg.json")"; exit 1; }
  slug=$(json_field "$WORK/pkg.json" slug_perm)

  for _ in $(seq 1 30); do
    curl -s -o "$WORK/pkg.json" -H "X-Api-Key: $CLOUDSMITH_API_KEY" "$API/packages/$CLOUDSMITH_WORKSPACE/$REPO/$slug/"
    status=$(json_field "$WORK/pkg.json" status_str)
    [[ "$status" == "Completed" || "$status" == "Failed" ]] && break
    sleep 5
  done
  [[ "$status" == "Completed" ]] || { echo "FAIL  $base import status: $status ($(json_field "$WORK/pkg.json" status_reason))"; exit 1; }
  echo "OK    $group:$artifact:$version imported into $REPO ($slug)"
}

for coords in "$@"; do import_build "$coords"; done
