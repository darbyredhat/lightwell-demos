#!/usr/bin/env bash
# Prepares the Trivy scanning demo off camera, so every on-camera step takes seconds. Safe to rerun.
#   1. Starts Nexus and checks its Lightwell repositories (the Nexus + Trivy demo's scripts).
#   2. Makes three copies of payments-service in $HOME/.cache/lightwell-trivy-scanning:
#        baseline/      as it is (Maven Central versions)
#        upstream-fix/  SnakeYAML at 2.0, Trivy's fix for CVE-2022-1471 (it doesn't compile: the point of that step)
#        lightwell/     Lightwell builds: woodstox-core and org.json at the same versions, json-path at the
#                       nearest version Lightwell services (2.7.0 to 2.8.0.rhlw-00001)
#   3. Resolves all three through Nexus into a demo-local Maven repository and packages lightwell/.
#   4. Copies the VEX file, trivy.yaml, and story.jq into the workspace.
#   5. Pulls Trivy and refreshes its vulnerability database.
#
# The app in apps/ is never edited. Usage: demos/03-scanning/trivy/prep.sh
# Requires: podman, mvn, python3, curl, and NEXUS_URL, NEXUS_USER, NEXUS_PASSWORD (nexusenv). Prints no secrets.
set -euo pipefail

DEMO="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$DEMO/../../.." && pwd)"
NEXUS_DEMO="$REPO_ROOT/demos/01-artifact-repositories/nexus-trivy"
PLUGIN="$REPO_ROOT/tools/lightwell-github-plugin/lightwell-github"
WORK="$HOME/.cache/lightwell-trivy-scanning"
TRIVY_IMAGE="docker.io/aquasec/trivy:0.74.0"
TRIVY_CACHE="lightwell-trivy-cache"
UPSTREAM_SNAKEYAML="2.0"
if [[ "$(uname -s)" == "Linux" ]]; then Z=",Z"; else Z=""; fi

if [[ -z "${NEXUS_URL:-}" || -z "${NEXUS_USER:-}" || -z "${NEXUS_PASSWORD:-}" ]]; then
  echo "Run nexusenv first (see setup.md)." >&2
  exit 1
fi

mvn_nexus() {
  mvn -B -q -s "$NEXUS_DEMO/settings.xml" -Dmaven.repo.local="$WORK/m2" "$@"
}

copy_app() {  # copy_app NAME: fresh copy of apps/payments-service in $WORK/NAME
  rm -rf "${WORK:?}/$1"
  mkdir -p "$WORK/$1"
  (cd "$REPO_ROOT/apps/payments-service" && tar -cf - --exclude target --exclude .idea --exclude .github .) | (cd "$WORK/$1" && tar -xf -)
}

echo "== Nexus"
"$NEXUS_DEMO/start-nexus.sh"
if curl -sf -u "$NEXUS_USER:$NEXUS_PASSWORD" "$NEXUS_URL/service/rest/v1/repositories" | grep -q '"acmebank_java_repo"'; then
  echo "   Lightwell repositories present (acmebank_java_repo)"
else
  "$NEXUS_DEMO/setup-repos.sh"
fi

echo "== App copies in $WORK"
mkdir -p "$WORK"
rm -rf "$WORK/reports"
copy_app baseline
copy_app upstream-fix
perl -pi -e "s#<snakeyaml.version>1.30</snakeyaml.version>#<snakeyaml.version>$UPSTREAM_SNAKEYAML</snakeyaml.version>#" "$WORK/upstream-fix/pom.xml"
copy_app lightwell
cp "$PLUGIN/catalog.json" "$WORK/catalog.json"
python3 "$PLUGIN/pull_catalog.py" --catalog "$WORK/catalog.json" >/dev/null
python3 "$PLUGIN/scan_poms.py" --root "$WORK/lightwell" --catalog "$WORK/catalog.json" --out-dir "$WORK/out" >/dev/null
python3 "$PLUGIN/apply_bumps.py" --root "$WORK/lightwell" --matches "$WORK/out/matches.json" | grep -v '^Skip' | sed 's/^/   /'
# apply_bumps.py leaves "serviced at another version" matches to a person; this demo takes json-path's.
json_path=$(python3 -I -c 'import json, sys; print(next(m["toVersion"] for m in json.load(open(sys.argv[1]))["matches"] if m["artifactId"] == "json-path"))' "$WORK/out/matches.json")
perl -pi -e "s#<json-path.version>2.7.0</json-path.version>#<json-path.version>$json_path</json-path.version>#" "$WORK/lightwell/pom.xml"
echo "   Updated pom.xml: com.jayway.jsonpath:json-path 2.7.0 -> $json_path (nearest serviced version)"
mkdir -p "$WORK/vex"
cp "$NEXUS_DEMO/vex/lightwell.openvex.json" "$WORK/vex/lightwell.openvex.json"
cp "$DEMO/workspace/trivy.yaml" "$DEMO/workspace/story.jq" "$WORK/"

echo "== Resolving and building through Nexus (demo Maven repository $WORK/m2)"
mvn_nexus -f "$WORK/baseline/pom.xml" dependency:resolve
mvn_nexus -f "$WORK/upstream-fix/pom.xml" dependency:resolve dependency:resolve-plugins >/dev/null
mvn_nexus -f "$WORK/lightwell/pom.xml" verify dependency:resolve dependency:tree -Dincludes=com.fasterxml.woodstox,org.json,com.jayway.jsonpath >/dev/null
echo "   Resolved all three copies; lightwell/target/payments-service.jar is ready to start"

echo "== Trivy $TRIVY_IMAGE and its vulnerability database"
podman image exists "$TRIVY_IMAGE" || podman pull -q "$TRIVY_IMAGE" >/dev/null
podman volume exists "$TRIVY_CACHE" || podman volume create "$TRIVY_CACHE" >/dev/null
podman run --rm \
  -v "$TRIVY_CACHE:/root/.cache/trivy" \
  -v "$WORK/m2:/root/.m2/repository:ro$Z" \
  -v "$WORK:/ws:rw$Z" -w /ws \
  "$TRIVY_IMAGE" fs --quiet --skip-version-check --format json --output /tmp/warm.json baseline
echo "   Database refreshed"

echo "== Ready to record (run preflight.sh, then demo.sh one step at a time)"
