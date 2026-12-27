#!/usr/bin/env bash
# Read-only checks before presenting the Cloudsmith demo. Prints OK or FAIL per check; exits 1 if any check fails.
# Requires CLOUDSMITH_USER, CLOUDSMITH_API_KEY, CLOUDSMITH_WORKSPACE (cloudsmithenv). Prints no secrets.
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
REPO="${CLOUDSMITH_REPO:-acmebank-java-repo}"
FEED="https://packages.redhat.com/lightwell/public-lightwell-demo/java"
FAILED=0

ok()   { echo "OK    $1"; }
fail() { echo "FAIL  $1"; FAILED=1; }

for var in CLOUDSMITH_USER CLOUDSMITH_API_KEY CLOUDSMITH_WORKSPACE; do
  if [[ -n "${!var:-}" ]]; then ok "$var set"; else fail "$var set"; fi
done
if command -v mvn >/dev/null; then ok "mvn installed"; else fail "mvn installed"; fi
if command -v cosign >/dev/null; then ok "cosign installed"; else fail "cosign installed (brew install cosign)"; fi
if grep -q '<woodstox.version>6.0.3</woodstox.version>' "$REPO_ROOT/apps/payments-service/pom.xml"; then
  ok "app pom has woodstox 6.0.3"
else
  fail "app pom has woodstox 6.0.3 (restore apps/payments-service/pom.xml)"
fi

if [[ -z "${CLOUDSMITH_API_KEY:-}" || -z "${CLOUDSMITH_WORKSPACE:-}" ]]; then
  echo "Skipping Cloudsmith checks: run cloudsmithenv first."
  exit 1
fi

api() { curl -s -H "X-Api-Key: $CLOUDSMITH_API_KEY" "$@"; }

code=$(api -o /dev/null -w '%{http_code}' "https://api.cloudsmith.io/v1/repos/$CLOUDSMITH_WORKSPACE/$REPO/")
if [[ "$code" == "200" ]]; then ok "API key works; repository $REPO exists"; else fail "API key works; repository $REPO exists ($code; see setup.md)"; exit 1; fi

if api "https://api.cloudsmith.io/v1/repos/$CLOUDSMITH_WORKSPACE/$REPO/upstream/maven/" | python3 -I -c '
import json, sys
names = {u["name"]: u for u in json.load(sys.stdin) if u.get("is_active")}
need = ["lightwell-java-remediated", "lightwell-java-validated", "maven-central"]
sys.exit(0 if all(n in names and names[n]["mode"] == "Cache and Proxy" for n in need) else 1)'; then
  ok "upstreams: lightwell-java-remediated, lightwell-java-validated, maven-central (Cache and Proxy)"
else
  fail "upstreams present and active (run setup-repos.sh)"
fi

# The parser builds the demo uses: cached, not quarantined, not tagged.
state=$(api -G "https://api.cloudsmith.io/v1/packages/$CLOUDSMITH_WORKSPACE/$REPO/" \
  --data-urlencode 'query=name:^woodstox-core$ OR name:^json$' --data-urlencode "page_size=50" | python3 -I -c '
import json, sys
rows = {(p["name"], p["version"]): p for p in json.load(sys.stdin)}
for key in [("woodstox-core", "6.0.3"), ("woodstox-core", "6.0.3.rhlw-00001"), ("json", "20220320"), ("json", "20220320.0.0.rhlw-00003"), ("json", "20220320.0.0.rhlw-00007")]:
    p = rows.get(key)
    if p is None:
        print("missing", *key); continue
    tags = {t for ts in (p.get("tags") or {}).values() for t in ts}
    print(p.get("status_str"), "tagged" if "lightwell-advisory" in tags else "untagged", *key)')
while read -r status tagged name version; do
  label="$name $version cached in Cloudsmith, available, untagged"
  if [[ "$status" == "missing" ]]; then
    if [[ "$version" == "6.0.3.rhlw-00001" || "$version" == "20220320.0.0.rhlw-00003" ]]; then fail "$label (run import-lightwell-build.sh)"; else fail "$label (run run-demo.sh warm)"; fi
  elif [[ "$status" != "Completed" || "$tagged" != "untagged" ]]; then
    fail "$label ($status, $tagged; run reset.sh)"
  else
    ok "$label"
  fi
done <<< "$state"

firewall=$("$(dirname "$0")/firewall.sh" status)
if [[ "$firewall" == *": off"* ]]; then ok "firewall off (Part 2 turns it on)"; else fail "firewall off (run reset.sh)"; fi

if [[ -d "$HOME/.cache/lightwell-cloudsmith/m2/org/springframework" ]]; then
  ok "local Maven repository warm"
else
  fail "local Maven repository warm (run run-demo.sh warm)"
fi

for path in com/fasterxml/woodstox/woodstox-core/6.0.3.rhlw-00001/woodstox-core-6.0.3.rhlw-00001.pom \
            org/json/json/20220320.0.0.rhlw-00007/json-20220320.0.0.rhlw-00007.pom; do
  code=$(curl -s -o /dev/null -w '%{http_code}' "$FEED/remediated/$path")
  if [[ "$code" == "200" ]]; then ok "Lightwell feed has $(basename "$path" .pom)"; else fail "Lightwell feed has $(basename "$path" .pom) ($code; the public feed changed)"; fi
done

# Part 4 depends on these advisories; the public feed has renamed advisories before.
if python3 -I - "$REPO_ROOT" <<'PY2'
import sys, tempfile
from pathlib import Path
sys.path.insert(0, sys.argv[1] + "/tools/lightwell-github-plugin/lightwell-github")
import osv_cves
with tempfile.TemporaryDirectory() as cache:
    records = {r.get("id"): r for r in osv_cves.fetch_osv_records(osv_cves.DEFAULT_OSV_URL, cache_dir=Path(cache))}
need = {"RHLW-2026-403d1e66c95ef9bb": ("6.0.3.rhlw-00001", "CVE-2022-40152"),
        "RHLW-2026-d89997f37c9b5a5d": ("20220320.0.0.rhlw-00007", "CVE-2026-59171"),
        "RHLW-2026-1da18ff8e343fdf8": ("20220320.0.0.rhlw-00003", "CVE-2022-45688")}
for rid, (fixed, cve) in need.items():
    r = records.get(rid)
    events = {e.get("fixed") for a in (r or {}).get("affected", []) for g in a.get("ranges", []) for e in g.get("events", [])}
    if not r or fixed not in events or cve not in osv_cves.advisory_aliases(r):
        sys.exit(1)
PY2
then ok "Lightwell advisories for woodstox rhlw-00001 and json rhlw-00003 and rhlw-00007"; else fail "Lightwell advisories for woodstox rhlw-00001 and json rhlw-00003 and rhlw-00007 (the public OSV feed changed)"; fi

api "https://api.cloudsmith.io/v1/quota/$CLOUDSMITH_WORKSPACE/" | python3 -I -c '
import json, sys
d = json.load(sys.stdin)["usage"]["display"]
print("INFO  storage %s of %s plan limit; bandwidth %s of %s" % (d["storage"]["used"], d["storage"]["plan_limit"],
      d["bandwidth"]["used"], d["bandwidth"]["plan_limit"]))' 2>/dev/null || echo "INFO  quota not available"

exit "$FAILED"
