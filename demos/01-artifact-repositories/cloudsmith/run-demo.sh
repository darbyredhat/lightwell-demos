#!/usr/bin/env bash
# Runs the Cloudsmith demo's builds, one step at a time:
#   warm       (before the demo, firewall off) build both versions once, so Cloudsmith and the local
#              Maven repository hold everything and the demo builds take seconds
#   upstream   build payments-service as it is (upstream versions) through Cloudsmith
#   lightwell  switch a copy of the app to its Lightwell builds and build it through Cloudsmith
#   exempt     check the Lightwell builds against Red Hat's advisories (lightwell-advisories.py)
#
# The app in apps/ is never edited: the steps work on copies in $HOME/.cache/lightwell-cloudsmith.
# Before each build, Woodstox and org.json are removed from the demo-local Maven repository, so Maven
# asks Cloudsmith for them every time and the firewall decides.
#
# Usage: demos/01-artifact-repositories/cloudsmith/run-demo.sh warm|upstream|lightwell|exempt
# Requires: mvn, python3, curl, and CLOUDSMITH_USER, CLOUDSMITH_API_KEY, CLOUDSMITH_WORKSPACE (cloudsmithenv).
set -euo pipefail

DEMO="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$DEMO/../../.." && pwd)"
PLUGIN="$REPO_ROOT/tools/lightwell-github-plugin/lightwell-github"
WORK="$HOME/.cache/lightwell-cloudsmith"

if [[ -z "${CLOUDSMITH_USER:-}" || -z "${CLOUDSMITH_API_KEY:-}" || -z "${CLOUDSMITH_WORKSPACE:-}" ]]; then
  echo "Run cloudsmithenv first (see setup.md)." >&2
  exit 1
fi

copy_app() {  # copy_app NAME: fresh copy of apps/payments-service in $WORK/NAME
  rm -rf "${WORK:?}/$1"
  mkdir -p "$WORK/$1"
  (cd "$REPO_ROOT/apps/payments-service" && tar -cf - --exclude target --exclude .idea --exclude .github .) | (cd "$WORK/$1" && tar -xf -)
}

switch_to_lightwell() {  # rewrite the copy's pom to its Lightwell builds, as the GitHub plugin does
  cp "$PLUGIN/catalog.json" "$WORK/catalog.json"
  python3 "$PLUGIN/pull_catalog.py" --catalog "$WORK/catalog.json" >/dev/null
  python3 "$PLUGIN/scan_poms.py" --root "$WORK/lightwell" --catalog "$WORK/catalog.json" --out-dir "$WORK/out" >/dev/null
  python3 "$PLUGIN/apply_bumps.py" --root "$WORK/lightwell" --matches "$WORK/out/matches.json" | grep -v '^Skip informational' || true
}

build() {  # build NAME: mvn verify through Cloudsmith; prints the firewall's answer if it blocks
  local name="$1" log="$WORK/$1.log"
  rm -rf "$WORK/m2/com/fasterxml/woodstox/woodstox-core" "$WORK/m2/org/json/json"
  echo "== mvn verify through Cloudsmith (https://dl.cloudsmith.io/.../$CLOUDSMITH_WORKSPACE/acmebank-java-repo/maven/)"
  if mvn -B -ntp -s "$DEMO/settings.xml" -Dmaven.repo.local="$WORK/m2" -f "$WORK/$name/pom.xml" verify >"$log" 2>&1; then
    echo "   BUILD SUCCESS: $(grep -E 'Tests run: [0-9]+, Failures' "$log" | tail -1 | sed 's/^\[INFO\] //')"
    local woodstox json
    woodstox=$(sed -n 's:.*<woodstox.version>\(.*\)</woodstox.version>.*:\1:p' "$WORK/$name/pom.xml" | head -1)
    json=$(sed -n 's:.*<json.version>\(.*\)</json.version>.*:\1:p' "$WORK/$name/pom.xml" | head -1)
    echo "   resolved from Cloudsmith: woodstox-core $woodstox, json $json"
    return 0
  fi
  python3 -I - "$log" <<'PY'
import re, sys
log = open(sys.argv[1]).read()
m = re.search(r"Could not transfer artifact (\S+) from/to (\S+).*?status=(\d+), title=([^,]+), detail=([^,\]]+)", log)
if m:
    print(f"   BUILD FAILURE: {m.group(2)} returned {m.group(3)} for {m.group(1)}")
    print(f"   {m.group(4)}: {m.group(5).strip()}")
else:
    print("   BUILD FAILURE (not a firewall block):")
    print("\n".join(["   " + l for l in log.splitlines() if l.startswith("[ERROR]")][:5]))
PY
  echo "   Full log: $log"
  return 1
}

case "${1:-}" in
  warm)
    copy_app upstream
    build upstream
    copy_app lightwell
    switch_to_lightwell >/dev/null
    build lightwell
    ;;
  upstream)
    copy_app upstream
    echo "== payments-service as it is: woodstox-core 6.0.3, json 20220320 (upstream versions, not patched)"
    build upstream || true
    ;;
  lightwell)
    copy_app lightwell
    echo "== Switching a copy to its Lightwell builds (same versions, .rhlw- suffix)"
    switch_to_lightwell
    # The pom's profile repeats the version properties; show the main block only.
    diff -u "$REPO_ROOT/apps/payments-service/pom.xml" "$WORK/lightwell/pom.xml" | grep -E '^[-+] ' | head -4 || true
    build lightwell || true
    ;;
  exempt)
    python3 "$DEMO/lightwell-advisories.py"
    ;;
  *) echo "Usage: $0 warm|upstream|lightwell|exempt" >&2; exit 2 ;;
esac
