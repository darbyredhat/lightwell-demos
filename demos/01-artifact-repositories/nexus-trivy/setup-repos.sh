#!/usr/bin/env bash
# Creates or updates the Lightwell repositories on Sonatype Nexus Repository, with the same names
# and order as the Artifactory and Xray demo's Artifactory setup:
#   lightwell-java-remediated, lightwell-java-validated  (Maven proxy)
#   maven-central       (Maven proxy; Nexus creates it by default, reused unchanged)
#   lightwell-java      (group: remediated, then validated)
#   acmebank_java_repo  (group: lightwell-java, then maven-central)
#
# Usage: demos/01-artifact-repositories/nexus-trivy/setup-repos.sh             (public demo feeds, no Lightwell credentials)
#        MODE=prod demos/01-artifact-repositories/nexus-trivy/setup-repos.sh   (production feeds; needs LW_USER and TOKEN)
# Requires NEXUS_URL, NEXUS_USER, NEXUS_PASSWORD. Prints no secrets.
set -euo pipefail

: "${NEXUS_URL:?Set NEXUS_URL (run nexusenv)}"
: "${NEXUS_USER:?Set NEXUS_USER (run nexusenv)}"
: "${NEXUS_PASSWORD:?Set NEXUS_PASSWORD (run nexusenv)}"
MODE="${MODE:-public}"

case "$MODE" in
  public)
    LIGHTWELL_BASE="https://packages.redhat.com/lightwell/public-lightwell-demo/java"
    REMOTE_USER=""
    REMOTE_PASSWORD=""
    ;;
  prod)
    : "${LW_USER:?Set LW_USER (Lightwell registry service account) for MODE=prod}"
    : "${TOKEN:?Set TOKEN (Lightwell registry service account token) for MODE=prod}"
    LIGHTWELL_BASE="https://packages.redhat.com/lightwell/java"
    REMOTE_USER="$LW_USER"
    REMOTE_PASSWORD="$TOKEN"
    ;;
  *)
    echo "MODE must be public or prod (got $MODE)" >&2
    exit 2
    ;;
esac

API="$NEXUS_URL/service/rest/v1/repositories"

proxy_json() {
  python3 -I -c '
import json, sys
name, url, user, password = sys.argv[1:5]
auth = {"type": "username", "username": user, "password": password} if user else None
print(json.dumps({
    "name": name, "online": True,
    "storage": {"blobStoreName": "default", "strictContentTypeValidation": True},
    "proxy": {"remoteUrl": url, "contentMaxAge": 1440, "metadataMaxAge": 10},
    "negativeCache": {"enabled": True, "timeToLive": 10},
    "httpClient": {"blocked": False, "autoBlock": True, "authentication": auth},
    "maven": {"versionPolicy": "RELEASE", "layoutPolicy": "STRICT", "contentDisposition": "INLINE"},
}))' "$@"
}

group_json() {
  python3 -I -c '
import json, sys
name, members = sys.argv[1], sys.argv[2:]
print(json.dumps({
    "name": name, "online": True,
    "storage": {"blobStoreName": "default", "strictContentTypeValidation": True},
    "group": {"memberNames": members},
}))' "$@"
}

# POST creates a repository; PUT updates an existing one.
apply_repo() {
  local type="$1" name="$2" body="$3" method url code
  code=$(curl -s -o /dev/null -w '%{http_code}' -u "$NEXUS_USER:$NEXUS_PASSWORD" "$API/maven/$type/$name")
  if [[ "$code" == "200" ]]; then method=PUT; url="$API/maven/$type/$name"; else method=POST; url="$API/maven/$type"; fi
  code=$(curl -s -o /tmp/lw-nexus-setup.out -w '%{http_code}' -u "$NEXUS_USER:$NEXUS_PASSWORD" \
    -X "$method" -H 'Content-Type: application/json' "$url" -d "$body")
  if [[ "$code" == 2* ]]; then
    echo "OK    $method $name ($code)"
  else
    echo "FAIL  $method $name ($code): $(head -c 300 /tmp/lw-nexus-setup.out)"
    exit 1
  fi
}

echo "== Mode: $MODE ($LIGHTWELL_BASE)"

# Nexus blocks proxy URLs that resolve to private addresses (SSRF protection). On the Red Hat
# network or VPN, packages.redhat.com does, so allow that one domain and keep the protection on.
SSRF="$NEXUS_URL/service/rest/v1/security/ssrf-protection"
ssrf_body=$(curl -s -u "$NEXUS_USER:$NEXUS_PASSWORD" "$SSRF" | python3 -I -c '
import json, sys
s = json.load(sys.stdin)
if "packages.redhat.com" in s["allowedDomains"]:
    sys.exit(0)
s["allowedDomains"].append("packages.redhat.com")
print(json.dumps(s))')
if [[ -z "$ssrf_body" ]]; then
  echo "SKIP  SSRF protection already allows packages.redhat.com"
else
  code=$(curl -s -o /dev/null -w '%{http_code}' -u "$NEXUS_USER:$NEXUS_PASSWORD" -X PUT -H 'Content-Type: application/json' "$SSRF" -d "$ssrf_body")
  if [[ "$code" == 2* ]]; then echo "OK    SSRF protection allows packages.redhat.com ($code)"; else echo "FAIL  SSRF protection update ($code)"; exit 1; fi
fi

apply_repo proxy lightwell-java-remediated "$(proxy_json lightwell-java-remediated "$LIGHTWELL_BASE/remediated/" "$REMOTE_USER" "$REMOTE_PASSWORD")"
apply_repo proxy lightwell-java-validated "$(proxy_json lightwell-java-validated "$LIGHTWELL_BASE/validated/" "$REMOTE_USER" "$REMOTE_PASSWORD")"
# Reuse an existing maven-central without changing it (Nexus creates it on first start).
if [[ "$(curl -s -o /dev/null -w '%{http_code}' -u "$NEXUS_USER:$NEXUS_PASSWORD" "$API/maven/proxy/maven-central")" == "200" ]]; then
  echo "SKIP  maven-central (already exists; left unchanged)"
else
  apply_repo proxy maven-central "$(proxy_json maven-central "https://repo1.maven.org/maven2/" "" "")"
fi
apply_repo group lightwell-java "$(group_json lightwell-java lightwell-java-remediated lightwell-java-validated)"
apply_repo group acmebank_java_repo "$(group_json acmebank_java_repo lightwell-java maven-central)"
rm -f /tmp/lw-nexus-setup.out

# Nexus serves nothing until the presenter accepts the Community Edition EULA. Report it; don't accept it.
eula=$(curl -s -u "$NEXUS_USER:$NEXUS_PASSWORD" "$NEXUS_URL/service/rest/v1/system/eula" |
  python3 -I -c 'import json, sys; print(json.load(sys.stdin)["accepted"])' 2>/dev/null || true)
if [[ "$eula" != "True" ]]; then
  echo "WARN  Community Edition EULA not accepted: downloads return 403 until you sign in at $NEXUS_URL and accept it"
  echo "      Then rerun this script to cache the demo files."
  exit 0
fi

# A Nexus proxy only lists files it has cached, so fetch the ones the demo shows in Browse:
# both Woodstox builds, and the Lightwell build's SBOM, provenance, signatures, sources and javadoc.
echo "== Caching the demo files through acmebank_java_repo"
WOODSTOX="$NEXUS_URL/repository/acmebank_java_repo/com/fasterxml/woodstox/woodstox-core"
files=(6.0.3/woodstox-core-6.0.3.pom 6.0.3/woodstox-core-6.0.3.jar)
for suffix in .pom .pom.asc .jar .jar.asc -sources.jar -sources.jar.asc -javadoc.jar -javadoc.jar.asc \
    .cyclonedx.json .cyclonedx.json.asc .provenance.sigstore.json .provenance.sigstore.json.asc; do
  files+=("6.0.3.rhlw-00001/woodstox-core-6.0.3.rhlw-00001$suffix")
done
for file in "${files[@]}"; do
  code=$(curl -s -o /dev/null -w '%{http_code}' -u "$NEXUS_USER:$NEXUS_PASSWORD" "$WOODSTOX/$file")
  if [[ "$code" == "200" ]]; then echo "OK    ${file#*/}"; else echo "FAIL  ${file#*/} ($code)"; exit 1; fi
done

echo "== Saved settings"
for name in lightwell-java-remediated lightwell-java-validated maven-central; do
  curl -s -u "$NEXUS_USER:$NEXUS_PASSWORD" "$API/maven/proxy/$name" | python3 -I -c '
import json, sys
r = json.load(sys.stdin)
print("   %-27s proxy  url=%s auth=%s" % (r["name"], r["proxy"]["remoteUrl"], "set" if r["httpClient"].get("authentication") else "none"))'
done
for name in lightwell-java acmebank_java_repo; do
  curl -s -u "$NEXUS_USER:$NEXUS_PASSWORD" "$API/maven/group/$name" | python3 -I -c '
import json, sys
r = json.load(sys.stdin)
print("   %-27s group  members=%s" % (r["name"], r["group"]["memberNames"]))'
done
