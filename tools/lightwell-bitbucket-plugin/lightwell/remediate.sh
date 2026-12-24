#!/usr/bin/env bash
# Scans the target app's poms against the Lightwell catalog and, unless DRY_RUN is true, pushes the
# version bumps to lightwell/remediations and opens or updates a pull request.
# Runs in the plugin repo's Bitbucket pipeline. Needs TARGET_REPO, DRY_RUN, LIGHTWELL_TOKEN.
set -euo pipefail

: "${LIGHTWELL_TOKEN:?Set the secured repository variable LIGHTWELL_TOKEN (API token with repository and pull request scopes)}"
: "${TARGET_REPO:?TARGET_REPO not set}"
if ! [[ "$TARGET_REPO" =~ ^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$ ]]; then
  echo "TARGET_REPO must be workspace/repo (got: $TARGET_REPO)" >&2
  exit 1
fi

PLUGIN="$(cd "$(dirname "$0")" && pwd)"
BRANCH="lightwell/remediations"
OUT=/tmp/lightwell-out
APP=/tmp/app
# Git reads the token from the environment through this helper, so it never appears in a URL or a log.
GIT_AUTH=(-c credential.helper= -c 'credential.helper=!f() { echo username=x-bitbucket-api-token-auth; echo "password=$LIGHTWELL_TOKEN"; }; f')

git "${GIT_AUTH[@]}" clone -q "https://bitbucket.org/$TARGET_REPO.git" "$APP"
cd "$APP"
git config user.name "lightwell-bot"
git config user.email "lightwell-bot@users.noreply.bitbucket.org"

python3 "$PLUGIN/pull_catalog.py" --catalog "$PLUGIN/catalog.json"
python3 "$PLUGIN/scan_poms.py" --root . --catalog "$PLUGIN/catalog.json" --out-dir "$OUT"
# The shared report ends with GitHub-specific next steps (PR, badge); the pull request description has its own.
python3 -c "import sys; p = sys.argv[1]; t = open(p).read(); open(p, 'w').write(t.split('\n## What happens next', 1)[0] + '\n')" "$OUT/report.md"
MATCH_COUNT=$(python3 -c "import json; print(sum(1 for m in json.load(open('$OUT/matches.json'))['matches'] if m.get('apply', True)))")
cat "$OUT/report.md"
echo
echo "Target: $TARGET_REPO"
echo "Available library updates: $MATCH_COUNT"

if [[ "${DRY_RUN:-false}" == "true" ]]; then
  echo "Dry run: skipping the pull request."
  echo "Matches: $MATCH_COUNT"
  exit 0
fi
if [[ "$MATCH_COUNT" == "0" ]]; then
  echo "No Lightwell remediations available for $TARGET_REPO."
  exit 0
fi

TITLE=$(python3 - "$OUT/matches.json" <<'PY'
import json, sys
matches = [m for m in json.load(open(sys.argv[1]))["matches"] if m.get("apply", True)]
if len(matches) == 1:
    m = matches[0]
    print(f"chore(deps): remediate {m['artifactId']} to {m['toVersion']} (Lightwell)")
else:
    print(f"chore(deps): remediate {len(matches)} dependencies to Lightwell builds")
PY
)

PIPELINE_URL="https://bitbucket.org/${BITBUCKET_REPO_FULL_NAME:-}/pipelines/results/${BITBUCKET_BUILD_NUMBER:-}"
{
  echo "## Summary"
  echo
  echo "Lightwell found **$MATCH_COUNT** matching library update(s) and opened this pull request automatically."
  echo
  echo "Opened by plugin: https://bitbucket.org/${BITBUCKET_REPO_FULL_NAME:-} (pipeline: $PIPELINE_URL)"
  echo
  echo "Branch \`$BRANCH\` is owned by the Lightwell bot (pushed with \`--force-with-lease\`)."
  echo
  echo "Bumps below include **CVEs fixed** and **CVSS** from Lightwell OSV (sorted by highest severity)."
  echo
  echo "**Merge** to accept the update, or **decline** to reject it."
  echo
  cat "$OUT/report.md"
  echo
  echo "## Test plan"
  echo
  echo "- [ ] Review pom.xml version bumps and CVE/CVSS table"
  echo "- [ ] Check that the pull request pipeline (mvn verify) passes"
  echo "- [ ] Confirm Lightwell artifacts resolve in CI"
} > /tmp/pr-body.md

# Track the remote branch, if any, so --force-with-lease compares against its current tip.
git "${GIT_AUTH[@]}" fetch -q origin "+refs/heads/$BRANCH:refs/remotes/origin/$BRANCH" 2>/dev/null || true
git switch -q -C "$BRANCH"
python3 "$PLUGIN/apply_bumps.py" --root . --matches "$OUT/matches.json"

python3 -c "import json; print('\n'.join(m['pom'] for m in json.load(open('$OUT/matches.json'))['matches']))" |
  while read -r pom; do git add "$pom"; done
if git diff --cached --quiet; then
  echo "No pom changes to commit."
  exit 0
fi
git commit -q -m "$TITLE"
git "${GIT_AUTH[@]}" push -q --force-with-lease origin "$BRANCH"

python3 "$PLUGIN/open_pr.py" --repo "$TARGET_REPO" --branch "$BRANCH" --title "$TITLE" --body-file /tmp/pr-body.md
