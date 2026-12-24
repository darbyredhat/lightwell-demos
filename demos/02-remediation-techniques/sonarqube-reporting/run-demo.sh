#!/usr/bin/env bash
# Runs the SonarQube reporting demo in Podman, one step at a time or all at once:
#   start      start SonarQube Community Build, set the admin password, create the Lightwell gate and
#              the project, and print a token to export as SONAR_TOKEN (first start only)
#   baseline   Trivy scan of payments-service as it is, imported into SonarQube: the gate fails
#   remediate  switch a copy of the app to its Lightwell builds
#   rescan     Trivy scan of the copy without VEX, imported into SonarQube: the gate still fails
#   verify     Trivy scan of the copy with the Lightwell OpenVEX file, imported into SonarQube:
#              the gate passes and SonarQube closes the issues as fixed
#   all        baseline, remediate, rescan, and verify, in order (run start once before)
#
# The app in apps/ is never edited: the steps work on copies in $HOME/.cache/lightwell-sonarqube
# (under $HOME because the Podman machine on macOS can't see /tmp). Maven fills a demo-local
# repository there, and Trivy reads it with --offline-scan, so the scans never call Maven Central
# (which rate-limits repeated scans with HTTP 429).
#
# Usage: demos/02-remediation-techniques/sonarqube-reporting/run-demo.sh start|baseline|remediate|rescan|verify|all
# Requires: podman, mvn, python3, curl, and SONAR_TOKEN for the analysis steps. Prints no secrets
# (start prints the new token once, for you to export).
set -euo pipefail

DEMO="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$DEMO/../../.." && pwd)"
PLUGIN="$REPO_ROOT/tools/lightwell-github-plugin/lightwell-github"
WORK="$HOME/.cache/lightwell-sonarqube"
SONAR_URL="http://localhost:9000"
SONAR_IMAGE="docker.io/library/sonarqube:26.12.0.136340-community"
SONAR_CONTAINER="lightwell-sonarqube"
SONAR_VOLUME="lightwell-sonarqube-data"
SONAR_SCANNER="org.sonarsource.scanner.maven:sonar-maven-plugin:5.9.0.7382"
PROJECT_KEY="lightwell-payments-service"
GATE="Lightwell"
TRIVY_IMAGE="docker.io/aquasec/trivy:0.74.0"
TRIVY_CACHE="lightwell-trivy-cache"
# SELinux (RHEL, Fedora) needs :Z to relabel bind mounts; macOS and Windows Podman machines don't.
if [[ "$(uname -s)" == "Linux" ]]; then Z=",Z"; else Z=""; fi

require_token() {
  if [[ -z "${SONAR_TOKEN:-}" ]]; then
    echo "Export SONAR_TOKEN first (printed by the start step; see setup.md)." >&2
    exit 1
  fi
}

sonar_api() {  # sonar_api METHOD PATH [CURL_ARGS...]: SonarQube Web API call with SONAR_TOKEN
  local method="$1" path="$2"; shift 2
  curl -sf -u "$SONAR_TOKEN:" -X "$method" "$SONAR_URL/api/$path" "$@"
}

mvn_local() {  # mvn into the demo-local Maven repository
  mvn -B -q -Dmaven.repo.local="$WORK/m2" "$@"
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
  python3 -I - "$target/$name.json" "$label" <<'PY'
import json, sys
report, label = sys.argv[1:]
vulns = [v for r in json.load(open(report)).get("Results", []) for v in (r.get("Vulnerabilities") or [])]
print(f"   {label}: {len(vulns)} findings in total")
with open(report[:-len(".json")] + ".count", "w") as handle:
    handle.write(str(len(vulns)))
PY
}

lightwell_packages() {  # group:artifact list of the libraries Lightwell remediates (from the plugin's matches)
  local packages
  packages=$(python3 -I -c 'import json, sys; print(",".join(m["groupId"] + ":" + m["artifactId"] for m in json.load(open(sys.argv[1]))["matches"] if m.get("apply", True)))' "$WORK/out/matches.json")
  [[ -n "$packages" ]] || { echo "No Lightwell matches in $WORK/out/matches.json; run the baseline step." >&2; exit 1; }
  echo "$packages"
}

analyze() {  # analyze TARGET_DIR NAME: convert NAME.json, run the SonarQube scanner, print the gate
  local target="$1" name="$2" packages
  packages=$(lightwell_packages)
  echo "== Converting the findings for SonarQube (libraries Lightwell remediates: $packages)"
  python3 -I "$DEMO/scripts/trivy-to-sonar.py" "$target/$name.json" "$target/pom.xml" "$target/sonar-issues.json" \
    --packages "$packages" --matches "$WORK/out/matches.json"
  echo "== mvn sonar:sonar (project $PROJECT_KEY, gate $GATE)"
  # SONAR_TOKEN is read from the environment by the scanner, so it never appears on the command line.
  # java:S5443 on DemoHttpServer is excluded: Files.createTempFile makes owner-only files, and the
  # gate in this demo is about dependencies (see README, Part 1).
  mvn_local -f "$target/pom.xml" compile "$SONAR_SCANNER:sonar" \
    -Dsonar.host.url="$SONAR_URL" \
    -Dsonar.projectKey="$PROJECT_KEY" \
    -Dsonar.externalIssuesReportPaths=sonar-issues.json \
    -Dsonar.qualitygate.wait=true \
    -Dsonar.issue.ignore.multicriteria=e1 \
    -Dsonar.issue.ignore.multicriteria.e1.ruleKey=java:S5443 \
    -Dsonar.issue.ignore.multicriteria.e1.resourceKey='**/DemoHttpServer.java' \
    >"$target/sonar.log" 2>&1 || true
  if grep -q 'EXECUTION FAILURE\|BUILD FAILURE' "$target/sonar.log" && ! grep -q 'QUALITY GATE STATUS: FAILED' "$target/sonar.log"; then
    echo "   The analysis failed; see $target/sonar.log" >&2
    exit 1
  fi
  sonar_api GET "qualitygates/project_status?projectKey=$PROJECT_KEY" | python3 -I -c '
import json, sys
status = json.load(sys.stdin)["projectStatus"]
word = {"OK": "PASSED", "ERROR": "FAILED"}.get(status["status"], status["status"])
issues = next((c["actualValue"] for c in status["conditions"] if c["metricKey"] == "software_quality_security_issues"), "?")
print(f"   Quality gate {word}: {issues} security issues")'
  echo "   $SONAR_URL/dashboard?id=$PROJECT_KEY"
}

copy_app() {  # copy_app NAME: fresh copy of apps/payments-service in $WORK/NAME
  rm -rf "${WORK:?}/$1"
  mkdir -p "$WORK/$1"
  (cd "$REPO_ROOT/apps/payments-service" && tar -cf - --exclude target --exclude .idea --exclude .github .) | (cd "$WORK/$1" && tar -xf -)
}

create_project() {  # the project, with the Lightwell gate
  sonar_api POST projects/create -d project="$PROJECT_KEY" -d name=payments-service >/dev/null
  sonar_api POST qualitygates/select -d gateName="$GATE" -d projectKey="$PROJECT_KEY" >/dev/null
  echo "OK    project $PROJECT_KEY with gate $GATE"
}

step_start() {
  podman volume exists "$TRIVY_CACHE" || podman volume create "$TRIVY_CACHE" >/dev/null
  if podman container exists "$SONAR_CONTAINER"; then
    podman start "$SONAR_CONTAINER" >/dev/null
  else
    podman volume exists "$SONAR_VOLUME" || podman volume create "$SONAR_VOLUME" >/dev/null
    # The bootstrap checks need vm.max_map_count raised in the Podman VM; they matter only in production.
    podman run -d --name "$SONAR_CONTAINER" -p 9000:9000 \
      -e SONAR_ES_BOOTSTRAP_CHECKS_DISABLE=true \
      -v "$SONAR_VOLUME:/opt/sonarqube/data" \
      "$SONAR_IMAGE" >/dev/null
  fi
  echo "== Waiting for SonarQube at $SONAR_URL"
  local status=""
  for _ in $(seq 1 60); do
    status=$(curl -s "$SONAR_URL/api/system/status" | python3 -I -c 'import json, sys; print(json.load(sys.stdin)["status"])' 2>/dev/null || true)
    [[ "$status" == "UP" ]] && break
    sleep 5
  done
  [[ "$status" == "UP" ]] || { echo "SonarQube didn't start; see: podman logs $SONAR_CONTAINER" >&2; exit 1; }
  echo "OK    SonarQube up ($SONAR_IMAGE)"

  if ! curl -sf -u admin:admin "$SONAR_URL/api/authentication/validate" | grep -q '"valid":true'; then
    echo "OK    admin password already changed; nothing else to set up"
    echo "      If SONAR_TOKEN is lost, create one in SonarQube: My Account > Security > Generate Tokens."
    return
  fi

  echo "Set a new SonarQube admin password (12+ characters with upper and lower case, a digit, and a symbol)."
  echo "Input is hidden. You use it to sign in to $SONAR_URL; it isn't saved anywhere."
  local password
  read -rs password
  curl -sf -u admin:admin -X POST "$SONAR_URL/api/users/change_password" \
    --data-urlencode login=admin --data-urlencode previousPassword=admin --data-urlencode "password=$password" \
    || { echo "SonarQube rejected the password; run start again." >&2; exit 1; }
  echo "OK    admin password set"

  SONAR_TOKEN=$(curl -sf -u "admin:$password" -X POST "$SONAR_URL/api/user_tokens/generate" -d name=lightwell-demo \
    | python3 -I -c 'import json, sys; print(json.load(sys.stdin)["token"])')
  unset password

  sonar_api POST qualitygates/create -d name="$GATE" >/dev/null
  # Overall code, not new code: the first analysis has no new-code period to compare against.
  sonar_api POST qualitygates/create_condition -d gateName="$GATE" \
    -d metric=software_quality_security_issues -d op=GT -d error=0 >/dev/null
  echo "OK    gate $GATE: fails on any security issue"
  create_project

  echo
  echo "Export this token in your demo terminal (shown once; it isn't saved anywhere):"
  echo "  export SONAR_TOKEN=$SONAR_TOKEN"
}

step_baseline() {
  require_token
  mkdir -p "$WORK"
  copy_app baseline
  echo "== Resolving payments-service dependencies into $WORK/m2"
  mvn_local -f "$WORK/baseline/pom.xml" dependency:resolve
  cp "$PLUGIN/catalog.json" "$WORK/catalog.json"
  python3 "$PLUGIN/pull_catalog.py" --catalog "$WORK/catalog.json" >/dev/null
  python3 "$PLUGIN/scan_poms.py" --root "$WORK/baseline" --catalog "$WORK/catalog.json" --out-dir "$WORK/out" >/dev/null
  scan "$WORK/baseline" trivy "baseline (Maven Central versions)"
  analyze "$WORK/baseline" trivy
}

step_remediate() {
  [[ -f "$WORK/out/matches.json" ]] || { echo "Run the baseline step first." >&2; exit 1; }
  copy_app remediated
  echo "== Switching the copy to its Lightwell builds (same versions, .rhlw- suffix)"
  python3 "$PLUGIN/apply_bumps.py" --root "$WORK/remediated" --matches "$WORK/out/matches.json" | grep -v '^Skip informational'
  diff -u "$WORK/baseline/pom.xml" "$WORK/remediated/pom.xml" | grep -E '^[-+] ' || true
  mvn_local -f "$WORK/remediated/pom.xml" dependency:resolve
  echo "   No Java code changed: only the versions in pom.xml."
}

step_rescan() {
  require_token
  [[ -f "$WORK/remediated/pom.xml" ]] || { echo "Run the remediate step first." >&2; exit 1; }
  scan "$WORK/remediated" trivy-no-vex "remediated, without VEX"
  analyze "$WORK/remediated" trivy-no-vex
  echo "   The Lightwell builds are still flagged: scanners compare version numbers, and 6.0.3.rhlw-00001"
  echo "   sorts below the upstream fix 6.4.0. The fix is backported, so only VEX data can say it's fixed."
}

show_vex_statement() {  # the VEX statement for the Woodstox CVE, as the audience sees it
  echo "== Red Hat's advisory as OpenVEX ($DEMO/vex/lightwell.openvex.json), one of its statements:"
  python3 -I - "$DEMO/vex/lightwell.openvex.json" <<'PY'
import json, sys
statement = next(s for s in json.load(open(sys.argv[1]))["statements"] if s["vulnerability"]["name"] == "CVE-2022-40152")
print(f"   vulnerability  {statement['vulnerability']['name']}")
print(f"   product        {statement['products'][0]['@id']}")
print(f"   status         {statement['status']}")
print(f"   advisory       {statement['vulnerability']['aliases'][-1]}")
PY
}

step_verify() {
  require_token
  [[ -f "$WORK/remediated/trivy-no-vex.count" ]] || { echo "Run the rescan step first." >&2; exit 1; }
  show_vex_statement
  scan "$WORK/remediated" trivy-vex "remediated, with Lightwell OpenVEX" --vex /vex/lightwell.openvex.json
  analyze "$WORK/remediated" trivy-vex
  local fixed
  fixed=$(sonar_api GET "issues/search?componentKeys=$PROJECT_KEY&issueStatuses=FIXED&ps=1" | python3 -I -c 'import json, sys; print(json.load(sys.stdin)["total"])')
  echo "   $fixed issues closed as Fixed: $SONAR_URL/project/issues?id=$PROJECT_KEY&issueStatuses=FIXED"
  echo "== Trivy findings in total: baseline $(cat "$WORK/baseline/trivy.count"), remediated without VEX $(cat "$WORK/remediated/trivy-no-vex.count"), with VEX $(cat "$WORK/remediated/trivy-vex.count")"
  echo "   The gate tracks only the libraries Lightwell remediates here. The rest are in libraries with no"
  echo "   Lightwell build on the public demo feed (spring, jackson, snakeyaml)."
}

case "${1:-}" in
  start) step_start ;;
  baseline) step_baseline ;;
  remediate) step_remediate ;;
  rescan) step_rescan ;;
  verify) step_verify ;;
  all) step_baseline; step_remediate; step_rescan; step_verify ;;
  *) echo "Usage: $0 start|baseline|remediate|rescan|verify|all" >&2; exit 1 ;;
esac
