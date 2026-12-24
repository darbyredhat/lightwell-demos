#!/usr/bin/env bash
# The on-camera steps of the Trivy scanning demo, in the workspace prep.sh made ($HOME/.cache/lightwell-trivy-scanning).
# Each step prints a command in bold, waits for Enter (in a terminal), then runs it. Comments print dimmed.
#
# Core (about 7 minutes):
#   baseline      Trivy finds the risk in the app as it is; its fix is an upgrade
#   upstream-fix  Trivy's fix for SnakeYAML (2.0) breaks the build
#   lightwell     Lightwell builds in the pom; dependency tree, build, and the app running
#   rescan        Trivy still flags the Lightwell builds
#   vex           Lightwell's advisory as OpenVEX clears exactly the fixed CVEs, with --show-suppressed evidence
#   precision     the same VEX on the upstream versions clears nothing; an ignore file hides them blindly
# Extras:
#   sbom          a CycloneDX SBOM of the Lightwell copy, scanned with the VEX
#   coverage      the findings left, by library, and the libraries Lightwell's VEX covers
#   all           every step, in order, without pauses (rehearsal)
#
# "trivy" runs docker.io/aquasec/trivy:0.74.0 in Podman with the workspace as its working directory, the demo
# Maven repository mounted, and no database updates (prep.sh refreshes it). It reads the workspace's trivy.yaml
# (vulnerabilities only, offline scan). "mvn" runs Maven with the Nexus demo's settings.xml (mirror
# acmebank_java_repo) and the demo Maven repository.
#
# Usage: demos/03-scanning/trivy/demo.sh STEP [--no-pause]
# Requires: podman, mvn, java 17, jq, curl, and NEXUS_URL, NEXUS_USER, NEXUS_PASSWORD (nexusenv). Prints no secrets.
set -euo pipefail

DEMO="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$DEMO/../../.." && pwd)"
SETTINGS="$REPO_ROOT/demos/01-artifact-repositories/nexus-trivy/settings.xml"
WORK="$HOME/.cache/lightwell-trivy-scanning"
TRIVY_IMAGE="docker.io/aquasec/trivy:0.74.0"
TRIVY_CACHE="lightwell-trivy-cache"
VEX="vex/lightwell.openvex.json"
if [[ "$(uname -s)" == "Linux" ]]; then Z=",Z"; else Z=""; fi

if [[ -t 1 && -z "${NO_COLOR:-}" ]]; then BOLD=$'\e[1m'; DIM=$'\e[2m'; RESET=$'\e[0m'; else BOLD=""; DIM=""; RESET=""; fi
PAUSE=0
[[ -t 0 && -t 1 ]] && PAUSE=1

trivy() {
  podman run --rm \
    -e TRIVY_QUIET=true -e TRIVY_SKIP_VERSION_CHECK=true -e TRIVY_SKIP_DB_UPDATE=true \
    -v "$TRIVY_CACHE:/root/.cache/trivy" \
    -v "$WORK/m2:/root/.m2/repository:ro$Z" \
    -v "$WORK:/ws:rw$Z" -w /ws \
    "$TRIVY_IMAGE" "$@"
}

mvn() {
  command mvn -B -s "$SETTINGS" -Dmaven.repo.local="$WORK/m2" "$@"
}

say() { printf '\n%s# %s%s\n' "$DIM" "$*" "$RESET"; }

show() {  # show COMMAND: print it, wait for Enter when pausing
  printf '\n%s$ %s%s' "$BOLD" "$1" "$RESET"
  if [[ "$PAUSE" == "1" ]]; then read -r -s </dev/tty; fi
  printf '\n'
}

run() {  # run COMMAND: show it, then run it; stops the step if it fails
  show "$1"
  eval "$1"
}

run_expect_fail() {  # run_expect_fail COMMAND: for commands whose failure is the point (diff, a broken build)
  show "$1"
  eval "$1" || true
}

story() {  # story REPORT: the total and the findings in the Lightwell libraries
  run "jq -rf story.jq $1 | column -t -s \$'\\t'"
}

free_port() {  # the first free port from 8080
  local port
  for port in $(seq 8080 8099); do
    if ! (exec 3<>"/dev/tcp/127.0.0.1/$port") 2>/dev/null; then echo "$port"; return; fi
  done
  echo "No free port between 8080 and 8099." >&2
  exit 1
}

stop_app() {
  local pid_file="$WORK/reports/app.pid"
  if [[ -f "$pid_file" ]]; then
    kill "$(cat "$pid_file")" 2>/dev/null || true
    rm -f "$pid_file"
  fi
}

step_baseline() {
  say "Trivy scans payments-service as it is:"
  run "trivy fs --format json --output reports/baseline.json baseline"
  story reports/baseline.json
  say "Trivy's fix is an upgrade: woodstox-core 14 releases ahead, org.json 12, json-path to 2.9.0."
}

step_upstream_fix() {
  say "What an upgrade costs. Trivy's fix for SnakeYAML:"
  run "jq -r '.Results[].Vulnerabilities[]? | select(.VulnerabilityID == \"CVE-2022-1471\") | [.PkgName, .InstalledVersion, .VulnerabilityID, .Severity, \"fixed in \" + .FixedVersion] | @tsv' reports/baseline.json"
  run_expect_fail "diff baseline/pom.xml upstream-fix/pom.xml | grep -E '^[<>] ' | tr -s ' ' | sort -u"
  run_expect_fail "mvn -f upstream-fix/pom.xml compile | grep -E -m2 'java:|BUILD' | sed 's#^.*/payments/##'"
  say "Trivy's fix doesn't compile: SnakeYAML 2.0 removed the API this app calls."
  say "Spring is the same story: its 5.3 CVEs are fixed in Spring 6.2 and 7.0, with Spring Boot 3 and the Jakarta namespace."
}

step_lightwell() {
  say "The Lightwell path: Red Hat backports the fixes into the versions the app runs."
  run_expect_fail "diff baseline/pom.xml lightwell/pom.xml | grep -E '^[<>] ' | tr -s ' ' | sort -u"
  say "woodstox-core and org.json: same versions. json-path: 2.8.0, the nearest version Lightwell services."
  run "mvn -f lightwell/pom.xml dependency:tree -Dincludes=com.fasterxml.woodstox,org.json,com.jayway.jsonpath | grep -E 'woodstox|org.json|jsonpath'"
  run "mvn -f lightwell/pom.xml verify | grep -E 'Tests run:|BUILD' | tail -2"
  say "And the app runs:"
  local port
  port=$(free_port)
  run "PORT=$port java -jar lightwell/target/payments-service.jar > reports/app.log 2>&1 &"
  echo $! > "$WORK/reports/app.pid"
  for _ in $(seq 1 60); do
    curl -s -o /dev/null "localhost:$port/health" && break
    sleep 0.5
  done
  run "curl -s -w '\n' localhost:$port/health"
  run "curl -s -w '\n' localhost:$port/api/smoke"
  stop_app
  say "Stopped the app. No code changes, no major upgrade."
}

step_rescan() {
  say "Trivy scans the Lightwell copy:"
  run "trivy fs --format json --output reports/lightwell.json lightwell"
  story reports/lightwell.json
  say "Still flagged: Trivy compares version numbers, and 6.0.3.rhlw-00001 sorts below 6.4.0."
  say "Only advisory data can tell it the fix was backported."
}

step_vex() {
  say "Red Hat publishes an advisory for every Lightwell build. As OpenVEX, the woodstox-core statement:"
  run "jq '.statements[] | select(.vulnerability.name == \"CVE-2022-40152\") | {vulnerability, products: [.products[].\"@id\"], status}' $VEX"
  local advisory
  advisory=$(jq -r '.statements[] | select(.vulnerability.name == "CVE-2022-40152") | .vulnerability.aliases[] | select(startswith("RHLW-"))' "$WORK/$VEX" | head -1)
  say "The same advisory on osv.dev: https://osv.dev/vulnerability/$advisory"
  say "Lightwell's advisories, as OpenVEX, plug into Trivy today:"
  run "trivy fs --vex $VEX --show-suppressed lightwell | sed -n '/^Total:/p; /^Suppressed/,\$p'"
  say "Every finding in the Lightwell libraries is cleared. On whose authority? The statement's notes:"
  run "jq -r '.statements[] | select(.vulnerability.name == \"CVE-2022-40152\") | .status_notes' $VEX"
}

step_precision() {
  say "Can the VEX hide real risk? The same file on the upstream versions (the baseline copy):"
  run "trivy fs --vex $VEX --show-suppressed baseline | grep -E '^(Total|Suppressed)'"
  say "Nothing suppressed: each statement names the exact Lightwell build."
  printf '%s\n' CVE-2022-40152 CVE-2022-45688 CVE-2023-5072 CVE-2026-59171 CVE-2023-51074 > "$WORK/reports/trivyignore"
  say "Compare an ignore file listing the same CVEs, which anyone can write:"
  run "trivy fs --ignorefile reports/trivyignore baseline | grep -E '^Total'"
  say "It hides the CVEs on the vulnerable versions, with no evidence behind it."
}

step_sbom() {
  say "The same answer from an SBOM, the way supply-chain pipelines work:"
  run "trivy fs --format cyclonedx --output reports/lightwell.cdx.json lightwell"
  run "jq -r '.components[].purl // empty | select(test(\"rhlw\"))' reports/lightwell.cdx.json"
  run "trivy sbom --vex $VEX --show-suppressed reports/lightwell.cdx.json | grep -E '^(Total|Suppressed)'"
  say "Hand over the SBOM and Red Hat's VEX: anyone gets the same result with their own Trivy."
}

step_coverage() {
  say "The findings left on the Lightwell copy, by library:"
  run "trivy fs --vex $VEX --format json --output reports/lightwell-vex.json lightwell"
  run "jq -r '.Results[].Vulnerabilities[]?.PkgName' reports/lightwell-vex.json | sort | uniq -c | sort -rn"
  say "The libraries Lightwell's VEX covers on the public demo feed:"
  run "jq -r '.statements[].products[].\"@id\"' $VEX | sed 's/@.*//' | sort -u"
  say "The Spring builds need Lightwell modules not yet on the demo feed; the rest have no Lightwell build there yet."
  say "As Lightwell covers more, the same scan clears more."
}

STEP="${1:-}"
[[ "${2:-}" == "--no-pause" || "$STEP" == "all" ]] && PAUSE=0
if [[ -z "${NEXUS_URL:-}" || -z "${NEXUS_USER:-}" || -z "${NEXUS_PASSWORD:-}" ]]; then
  echo "Run nexusenv first (see setup.md)." >&2
  exit 1
fi
[[ -f "$WORK/lightwell/target/payments-service.jar" && -f "$WORK/trivy.yaml" ]] || { echo "Run prep.sh first." >&2; exit 1; }
cd "$WORK"
mkdir -p reports
trap stop_app EXIT
needs_baseline() { [[ -f reports/baseline.json ]] || trivy fs --format json --output reports/baseline.json baseline; }
case "$STEP" in
  baseline) step_baseline ;;
  upstream-fix) needs_baseline; step_upstream_fix ;;
  lightwell) step_lightwell ;;
  rescan) step_rescan ;;
  vex) step_vex ;;
  precision) step_precision ;;
  sbom) step_sbom ;;
  coverage) step_coverage ;;
  all)
    step_baseline; step_upstream_fix; step_lightwell; step_rescan; step_vex; step_precision
    step_sbom; step_coverage
    ;;
  *) echo "Usage: $0 baseline|upstream-fix|lightwell|rescan|vex|precision|sbom|coverage|all [--no-pause]" >&2; exit 1 ;;
esac
