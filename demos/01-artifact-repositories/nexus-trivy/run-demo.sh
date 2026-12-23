#!/usr/bin/env bash
# Runs the Nexus + Trivy demo in Podman, one step at a time or all at once:
#   start      start Nexus (start-nexus.sh) and check its Lightwell repositories (setup-repos.sh if missing)
#   baseline   Trivy scan of payments-service as it is (Maven Central versions)
#   remediate  switch a copy of the app to its Lightwell builds and build it through Nexus
#   verify     Trivy scan of the remediated copy, without and then with the Lightwell OpenVEX file
#   all        all four, in order
#
# The app in apps/ is never edited: the steps work on copies in $HOME/.cache/lightwell-nexus-trivy
# (under $HOME because the Podman machine on macOS can't see /tmp). Maven resolves everything through
# Nexus into a demo-local repository there, and Trivy reads it with --offline-scan, so the scans never
# call Maven Central (which rate-limits repeated scans with HTTP 429).
#
# Usage: demos/01-artifact-repositories/nexus-trivy/run-demo.sh start|baseline|remediate|verify|all [--fresh-vex]
#   --fresh-vex  (verify) regenerate vex/lightwell.openvex.json from Lightwell's OSV feed first
# Requires: podman, mvn, python3, curl, and NEXUS_URL, NEXUS_USER, NEXUS_PASSWORD (nexusenv). Prints no secrets.
set -euo pipefail

DEMO="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$DEMO/../../.." && pwd)"
PLUGIN="$REPO_ROOT/tools/lightwell-github-plugin/lightwell-github"
WORK="$HOME/.cache/lightwell-nexus-trivy"
TRIVY_IMAGE="docker.io/aquasec/trivy:0.74.0"
TRIVY_CACHE="lightwell-trivy-cache"
# SELinux (RHEL, Fedora) needs :Z to relabel bind mounts; macOS and Windows Podman machines don't.
if [[ "$(uname -s)" == "Linux" ]]; then Z=",Z"; else Z=""; fi

require_nexus_env() {
  if [[ -z "${NEXUS_URL:-}" || -z "${NEXUS_USER:-}" || -z "${NEXUS_PASSWORD:-}" ]]; then
    echo "Run nexusenv first (see setup.md)." >&2
    exit 1
  fi
}

mvn_nexus() {  # mvn through acmebank_java_repo, into the demo-local Maven repository
  mvn -B -q -s "$DEMO/settings.xml" -Dmaven.repo.local="$WORK/m2" "$@"
}

trivy() {  # trivy TARGET_DIR ARGS...: runs Trivy on TARGET_DIR mounted at /work
  local target="$1"; shift
  podman run --rm \
    -v "$TRIVY_CACHE:/root/.cache/trivy" \
    -v "$WORK/m2:/root/.m2/repository:ro$Z" \
    -v "$DEMO/vex:/vex:ro$Z" \
    -v "$target:/work:rw$Z" \
    "$TRIVY_IMAGE" "$@"
}

scan() {  # scan TARGET_DIR NAME LABEL [EXTRA_TRIVY_ARGS...]: NAME.json and NAME.txt reports, then a summary
  local target="$1" name="$2" label="$3"; shift 3
  echo "== Trivy $TRIVY_IMAGE: $label"
  echo "   trivy fs --offline-scan --scanners vuln${*:+ $*} /work"
  trivy "$target" fs --quiet --skip-version-check --offline-scan --scanners vuln "$@" --format json --output "/work/$name.json" /work
  trivy "$target" convert --quiet --format table --output "/work/$name.txt" "/work/$name.json"
  python3 - "$target/$name.json" "$WORK/out/matches.json" "$label" <<'PY'
import json, sys
report, matches, label = sys.argv[1:]
vulns = [v for r in json.load(open(report)).get("Results", []) for v in (r.get("Vulnerabilities") or [])]
covered = {f"{m['groupId']}:{m['artifactId']}" for m in json.load(open(matches))["matches"] if m.get("apply", True)}
rows = [v for v in vulns if v["PkgName"] in covered]
print(f"   {label}: {len(vulns)} findings in total; {len(rows)} in the libraries Lightwell covers" + (":" if rows else "."))
for v in sorted(rows, key=lambda v: (v["PkgName"], v["VulnerabilityID"])):
    print(f"     {v['PkgName']:38} {v['InstalledVersion']:26} {v['VulnerabilityID']:16} {v.get('Severity', ''):8} fixed upstream in {v.get('FixedVersion', '-')}")
with open(report[:-len(".json")] + ".count", "w") as handle:
    handle.write(f"{len(vulns)} {len(rows)}")
PY
  echo "   Full Trivy table: $target/$name.txt"
}

copy_app() {  # copy_app NAME: fresh copy of apps/payments-service in $WORK/NAME
  rm -rf "${WORK:?}/$1"
  mkdir -p "$WORK/$1"
  (cd "$REPO_ROOT/apps/payments-service" && tar -cf - --exclude target --exclude .idea --exclude .github .) | (cd "$WORK/$1" && tar -xf -)
}

step_start() {
  require_nexus_env
  "$DEMO/start-nexus.sh"
  if curl -sf -u "$NEXUS_USER:$NEXUS_PASSWORD" "$NEXUS_URL/service/rest/v1/repositories" | grep -q '"acmebank_java_repo"'; then
    echo "== Lightwell repositories present (acmebank_java_repo)"
  else
    "$DEMO/setup-repos.sh"
  fi
  podman volume exists "$TRIVY_CACHE" || podman volume create "$TRIVY_CACHE" >/dev/null
}

step_baseline() {
  require_nexus_env
  mkdir -p "$WORK"
  copy_app baseline
  echo "== Resolving payments-service dependencies through Nexus ($NEXUS_URL/repository/acmebank_java_repo)"
  mvn_nexus -f "$WORK/baseline/pom.xml" dependency:resolve
  cp "$PLUGIN/catalog.json" "$WORK/catalog.json"
  python3 "$PLUGIN/pull_catalog.py" --catalog "$WORK/catalog.json" >/dev/null
  python3 "$PLUGIN/scan_poms.py" --root "$WORK/baseline" --catalog "$WORK/catalog.json" --out-dir "$WORK/out" >/dev/null
  scan "$WORK/baseline" trivy "baseline (Maven Central versions)"
}

step_remediate() {
  require_nexus_env
  [[ -f "$WORK/out/matches.json" ]] || { echo "Run the baseline step first." >&2; exit 1; }
  copy_app remediated
  echo "== Switching the copy to its Lightwell builds (same versions, .rhlw- suffix)"
  python3 "$PLUGIN/apply_bumps.py" --root "$WORK/remediated" --matches "$WORK/out/matches.json" | grep -v '^Skip informational'
  diff -u "$WORK/baseline/pom.xml" "$WORK/remediated/pom.xml" | grep -E '^[-+] ' || true
  echo "== Building and testing it through Nexus (mvn verify)"
  mvn_nexus -f "$WORK/remediated/pom.xml" verify
  mvn_nexus -f "$WORK/remediated/pom.xml" dependency:resolve
  echo "   Build passed. The Lightwell jars came from Nexus:"
  python3 - "$WORK/out/matches.json" "$WORK/m2" <<'PY'
import json, sys, pathlib
for m in json.load(open(sys.argv[1]))["matches"]:
    if m.get("apply", True):
        jar = pathlib.Path(sys.argv[2], *m["groupId"].split("."), m["artifactId"], m["toVersion"], f"{m['artifactId']}-{m['toVersion']}.jar")
        print(f"     {m['groupId']}:{m['artifactId']}:{m['toVersion']}  {'present' if jar.is_file() else 'MISSING'} in the demo Maven repository")
PY
}

step_verify() {
  [[ -f "$WORK/remediated/pom.xml" ]] || { echo "Run the remediate step first." >&2; exit 1; }
  if [[ "${FRESH_VEX:-0}" == "1" ]]; then
    python3 "$DEMO/vex/generate-vex.py"
  fi
  scan "$WORK/remediated" trivy-no-vex "remediated, without VEX"
  local without with
  without=$(cut -d' ' -f1 "$WORK/remediated/trivy-no-vex.count")
  echo "   The Lightwell builds are still flagged: scanners compare version numbers, and 6.0.3.rhlw-00001"
  echo "   sorts below the upstream fix 6.4.0. The fix is backported, so only VEX data can say it's fixed."
  scan "$WORK/remediated" trivy-vex "remediated, with Lightwell OpenVEX" --vex /vex/lightwell.openvex.json
  with=$(cut -d' ' -f1 "$WORK/remediated/trivy-vex.count")
  echo "== Findings: baseline $(cut -d' ' -f1 "$WORK/baseline/trivy.count"), remediated without VEX $without, with VEX $with"
}

FRESH_VEX=0
STEP="${1:-}"
[[ "${2:-}" == "--fresh-vex" ]] && FRESH_VEX=1
case "$STEP" in
  start) step_start ;;
  baseline) step_baseline ;;
  remediate) step_remediate ;;
  verify) step_verify ;;
  all) step_start; step_baseline; step_remediate; step_verify ;;
  *) echo "Usage: $0 start|baseline|remediate|verify|all [--fresh-vex]" >&2; exit 1 ;;
esac
