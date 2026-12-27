#!/usr/bin/env bash
# The demo's dependency firewall: a Cloudsmith vulnerability policy, "Untrusted-input parsers".
# It quarantines Woodstox and org.json builds with a vulnerability of Medium or above, except builds
# tagged lightwell-advisory (see lightwell-advisories.py). It covers only these two parsers, so the
# app's other findings (Spring, Jackson, build plugins) don't block the build in this demo.
#
#   on      create the policy (or update it) and evaluate it against the packages already cached
#   off     delete the policy (packages it quarantined stay quarantined; reset.sh releases them)
#   status  show the policy and the state of every Woodstox and org.json package
#
# Usage: demos/01-artifact-repositories/cloudsmith/firewall.sh on|off|status
# Requires CLOUDSMITH_API_KEY and CLOUDSMITH_WORKSPACE (run cloudsmithenv). Prints no secrets.
set -euo pipefail

: "${CLOUDSMITH_API_KEY:?Set CLOUDSMITH_API_KEY (run cloudsmithenv)}"
: "${CLOUDSMITH_WORKSPACE:?Set CLOUDSMITH_WORKSPACE (run cloudsmithenv)}"
REPO="${CLOUDSMITH_REPO:-acmebank-java-repo}"
API="https://api.cloudsmith.io/v1"
NAME="Untrusted-input parsers"
QUERY="(name:^woodstox-core\$ OR name:^json\$) AND NOT tag:lightwell-advisory"
OUT="$(mktemp)"
trap 'rm -f "$OUT"' EXIT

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

policy_slug() {
  local code
  code=$(api GET "$API/orgs/$CLOUDSMITH_WORKSPACE/vulnerability-policy/")
  [[ "$code" == "200" ]] || fail "list policies ($code)"
  python3 -I -c '
import json, sys
for p in json.load(open(sys.argv[1])):
    if p["name"] == sys.argv[2]: print(p["slug_perm"]); break' "$OUT" "$NAME"
}

packages() {
  local code
  code=$(curl -s -o "$OUT" -w '%{http_code}' -G -H "X-Api-Key: $CLOUDSMITH_API_KEY" "$API/packages/$CLOUDSMITH_WORKSPACE/$REPO/" \
    --data-urlencode 'query=name:^woodstox-core$ OR name:^json$' --data-urlencode "page_size=50")
  [[ "$code" == "200" ]] || fail "list packages ($code)"
  python3 -I -c '
import json, sys
for p in sorted(json.load(open(sys.argv[1])), key=lambda p: (p["name"], p["version"])):
    tags = sorted({t for ts in (p.get("tags") or {}).values() for t in ts if t == "lightwell-advisory"})
    print("  %-14s %-26s %-12s %s" % (p["name"], p["version"], p.get("status_str"), " ".join(tags)))' "$OUT"
}

# Once (2026-12-26), Maven still downloaded quarantined packages for a few minutes after the policy
# was evaluated, although curl got 403. So "on" asks Maven itself, and waits until it is refused.
wait_until_maven_blocked() {
  local m2="$HOME/.cache/lightwell-cloudsmith/m2" artifact="com.fasterxml.woodstox:woodstox-core:6.0.3.rhlw-00001"
  if [[ -z "${CLOUDSMITH_USER:-}" || ! -d "$m2" ]]; then
    echo "SKIP  Maven check (needs CLOUDSMITH_USER and run-demo.sh warm)"
    return
  fi
  for i in $(seq 1 20); do
    rm -rf "$m2/com/fasterxml/woodstox/woodstox-core/6.0.3.rhlw-00001"
    if ! mvn -B -q -s "$(dirname "$0")/settings.xml" -Dmaven.repo.local="$m2" dependency:get \
        -Dartifact="$artifact" -Dtransitive=false >"$OUT" 2>&1 && grep -q "403" "$OUT"; then
      echo "OK    Maven gets 403 for woodstox-core 6.0.3.rhlw-00001: the firewall is enforcing"
      return
    fi
    [[ "$i" == 1 ]] && echo "WAIT  Maven can still download woodstox-core 6.0.3.rhlw-00001; checking every 15 seconds"
    sleep 15
  done
  echo "FAIL  Maven could still download woodstox-core 6.0.3.rhlw-00001 after 5 minutes"
  exit 1
}

case "${1:-}" in
  on)
    body=$(python3 -I -c '
import json, sys
print(json.dumps({"name": sys.argv[1], "package_query_string": sys.argv[2], "min_severity": "Medium",
                  "on_violation_quarantine": True, "allow_unknown_severity": True,
                  "description": "Libraries that parse untrusted input (XML, JSON) must have no known vulnerability of Medium or above. Lightwell builds whose findings are all fixed per Red Hat advisories are tagged lightwell-advisory."}))' \
      "$NAME" "$QUERY")
    slug=$(policy_slug)
    if [[ -n "$slug" ]]; then
      code=$(api PATCH "$API/orgs/$CLOUDSMITH_WORKSPACE/vulnerability-policy/$slug/" "$body")
      [[ "$code" == 2* ]] || fail "update policy ($code)"
      echo "OK    policy \"$NAME\" updated"
    else
      code=$(api POST "$API/orgs/$CLOUDSMITH_WORKSPACE/vulnerability-policy/" "$body")
      [[ "$code" == 2* ]] || fail "create policy ($code)"
      slug=$(python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1]))["slug_perm"])' "$OUT")
      echo "OK    policy \"$NAME\" created"
    fi
    code=$(api POST "$API/orgs/$CLOUDSMITH_WORKSPACE/vulnerability-policy/$slug/evaluation/" '{}')
    [[ "$code" == 2* ]] || fail "start evaluation ($code)"
    evaluation=$(python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1]))["slug_perm"])' "$OUT")
    for _ in $(seq 1 60); do
      api GET "$API/orgs/$CLOUDSMITH_WORKSPACE/vulnerability-policy/$slug/evaluation/$evaluation/" >/dev/null
      status=$(python3 -I -c 'import json, sys; print(json.load(open(sys.argv[1])).get("status"))' "$OUT")
      [[ "$status" == "Complete" || "$status" == "Errored" || "$status" == "Cancelled" ]] && break
      sleep 2
    done
    [[ "$status" == "Complete" ]] || fail "evaluation status $status"
    echo "OK    evaluated against the cached packages ($(python3 -I -c 'import json, sys; d = json.load(open(sys.argv[1])); print("%s evaluated, %s violations" % (d.get("evaluation_count"), d.get("violation_count")))' "$OUT"))"
    packages
    wait_until_maven_blocked
    ;;
  off)
    slug=$(policy_slug)
    if [[ -z "$slug" ]]; then echo "SKIP  policy \"$NAME\" (not found)"; exit 0; fi
    code=$(api DELETE "$API/orgs/$CLOUDSMITH_WORKSPACE/vulnerability-policy/$slug/")
    [[ "$code" == 2* ]] || fail "delete policy ($code)"
    echo "OK    policy \"$NAME\" deleted"
    ;;
  status)
    if [[ -n "$(policy_slug)" ]]; then echo "Policy \"$NAME\": on"; else echo "Policy \"$NAME\": off"; fi
    packages
    ;;
  *) echo "Usage: $0 on|off|status" >&2; exit 2 ;;
esac
