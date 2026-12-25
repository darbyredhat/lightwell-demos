#!/usr/bin/env bash
# Stage "Scan" of lightwell-remediate: pulls the current Lightwell catalog, scans app/ for dependencies
# with Lightwell builds, and writes out/report.md, out/matches.json, out/match-count.txt, and (when there
# are matches) out/pr-title.txt and out/pr-body.md for the next stages.
# Same scripts as the GitHub plugin and Tekton demos (tools/lightwell-github-plugin/lightwell-github).
set -euo pipefail

PLUGIN=/opt/lightwell/plugin
OUT="$WORKSPACE/out"
CATALOG="$OUT/catalog.json"

cp "$PLUGIN/catalog.json" "$CATALOG"
python3 "$PLUGIN/pull_catalog.py" --catalog "$CATALOG"
cd "$WORKSPACE/app"
# The full report (diffs and the CVE table) goes to out/report.md and the pull request body; the
# console shows a short summary the audience can read at a glance.
python3 "$PLUGIN/scan_poms.py" --root . --catalog "$CATALOG" --out-dir "$OUT" > "$OUT/scan.log"
# The shared report ends with GitHub Actions next steps (badge); the pull request body has its own.
python3 -c "import sys; p = sys.argv[1]; t = open(p).read(); open(p, 'w').write(t.split('\n## What happens next', 1)[0] + '\n')" "$OUT/report.md"
MATCH_COUNT=$(python3 -c "import json, sys; print(sum(1 for m in json.load(open(sys.argv[1]))['matches'] if m.get('apply', True)))" "$OUT/matches.json")
printf '%s' "$MATCH_COUNT" > "$OUT/match-count.txt"
echo "Target: $TARGET_REPO"
echo
python3 "/opt/lightwell/scripts/summary.py" "$OUT/matches.json"
echo
echo "Available library updates: $MATCH_COUNT (full report in the pull request)"

if [[ "$DRY_RUN" == "true" ]]; then
  echo "Dry run: skipping the push and the pull request."
  echo "Matches: $MATCH_COUNT"
  exit 0
fi
if [[ "$MATCH_COUNT" == "0" ]]; then
  echo "No Lightwell remediations available for $TARGET_REPO."
  exit 0
fi

python3 - "$OUT/matches.json" > "$OUT/pr-title.txt" <<'PY'
import json, sys
matches = [m for m in json.load(open(sys.argv[1]))["matches"] if m.get("apply", True)]
if len(matches) == 1:
    m = matches[0]
    print(f"chore(deps): remediate {m['artifactId']} to {m['toVersion']} (Lightwell)", end="")
else:
    print(f"chore(deps): remediate {len(matches)} dependencies to Lightwell builds", end="")
PY

{
  echo "## Summary"
  echo
  echo "Lightwell found **$MATCH_COUNT** matching library update(s) and opened this PR automatically."
  echo
  echo "Opened by Jenkins: [lightwell-remediate #$BUILD_NUMBER]($BUILD_URL)"
  echo
  echo "Branch \`lightwell/remediations\` is owned by the Lightwell bot (pushed with \`--force-with-lease\`)."
  echo
  echo "Bumps below include **CVEs fixed** and **CVSS** from Lightwell OSV (sorted by highest severity)."
  echo
  echo "**Merge** to accept the update, or **close** to reject it."
  echo
  cat "$OUT/report.md"
  echo
  echo "## Test plan"
  echo
  echo "- [ ] Review pom.xml version bumps and CVE/CVSS table"
  echo "- [ ] Check that \`jenkins/mvn-verify\` passes (Jenkins runs \`mvn verify\` from the app's Jenkinsfile)"
  echo "- [ ] Confirm Lightwell artifacts resolve through the company repository"
} > "$OUT/pr-body.md"
