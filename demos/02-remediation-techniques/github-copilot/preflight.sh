#!/usr/bin/env bash
# Read-only checks before presenting the GitHub Copilot demo. Prints OK or FAIL per check; exits 1 if any check fails.
#
# Usage: demos/02-remediation-techniques/github-copilot/preflight.sh OWNER
# Requires: gh (logged in as OWNER).
set -uo pipefail

OWNER="${1:?Usage: $0 OWNER (your GitHub user or org)}"
APP_NAME="lightwell-demo-payments-copilot"
APP_REPO="$OWNER/$APP_NAME"
BRANCH="lightwell-remediation-updates"
SKILL_DIR="$HOME/.copilot/skills/lightwell-transform"
SKILL_COMMIT="89172be"
WORKSPACE="$HOME/lightwell-copilot-demo"
WOODSTOX_POM="https://packages.redhat.com/lightwell/public-lightwell-demo/java/remediated/com/fasterxml/woodstox/woodstox-core/6.0.3.rhlw-00001/woodstox-core-6.0.3.rhlw-00001.pom"
FAILED=0

ok()   { echo "OK    $1"; }
fail() { echo "FAIL  $1"; FAILED=1; }

for tool in code python3 git gh; do
  if command -v "$tool" >/dev/null 2>&1; then ok "$tool installed"; else fail "$tool installed (see setup.md)"; fi
done

if [[ -n "$(git config --global user.name)" && -n "$(git config --global user.email)" ]]; then
  ok "global git user.name and user.email set"
else
  fail "global git user.name and user.email set (the skill's commit step stops without them)"
fi

if gh auth status >/dev/null 2>&1; then ok "gh logged in"; else fail "gh logged in (gh auth login)"; exit 1; fi
if gh repo view "$APP_REPO" >/dev/null 2>&1; then ok "$APP_REPO exists"; else fail "$APP_REPO exists (run create-demo-repo.sh)"; exit 1; fi

if [[ -f "$SKILL_DIR/SKILL.md" ]]; then ok "skill installed at $SKILL_DIR"; else fail "skill installed (run install-skill.sh)"; fi
head=$(git -C "$SKILL_DIR" rev-parse --short=7 HEAD 2>/dev/null)
if [[ "$head" == "$SKILL_COMMIT" ]]; then ok "skill at commit $SKILL_COMMIT"; else fail "skill at commit $SKILL_COMMIT (${head:-none}; run install-skill.sh)"; fi

catalog="$SKILL_DIR/catalog.json"
if [[ -f "$catalog" ]] && python3 -c "import json,sys; json.load(open(sys.argv[1]))['offerings']" "$catalog" 2>/dev/null; then
  ok "catalog.json valid"
else
  fail "catalog.json valid (run reset.sh)"
fi
if [[ -n "$(find "$catalog" -mmin -2880 2>/dev/null)" ]]; then
  ok "catalog.json under 48 hours old"
else
  fail "catalog.json under 48 hours old (run reset.sh; the skill warns about an older catalog)"
fi

code=$(curl -s -o /dev/null -w '%{http_code}' "$WOODSTOX_POM")
if [[ "$code" == "200" ]]; then ok "woodstox-core 6.0.3.rhlw-00001 on the public feed"; else fail "woodstox-core 6.0.3.rhlw-00001 on the public feed (HTTP $code)"; fi

if [[ -d "$WORKSPACE" ]]; then ok "workspace folder $WORKSPACE"; else fail "workspace folder $WORKSPACE (run install-skill.sh)"; fi
if [[ ! -e "$WORKSPACE/lightwell-clones/$APP_NAME" ]]; then ok "no local clone from an earlier run"; else fail "no local clone from an earlier run (run reset.sh)"; fi

open=$(gh pr list -R "$APP_REPO" --state open --json number --jq 'length')
if [[ "$open" == "0" ]]; then ok "no open PRs"; else fail "no open PRs (${open:-?} open; run reset.sh)"; fi

if gh api "repos/$APP_REPO/git/ref/heads/$BRANCH" >/dev/null 2>&1; then
  fail "no $BRANCH branch (run reset.sh)"
else
  ok "no $BRANCH branch"
fi

start=$(gh api "repos/$APP_REPO/git/ref/tags/demo-start" --jq .object.sha 2>/dev/null)
main=$(gh api "repos/$APP_REPO/git/ref/heads/main" --jq .object.sha 2>/dev/null)
if [[ -n "$start" && "$start" == "$main" ]]; then ok "main at demo-start"; else fail "main at demo-start (run reset.sh)"; fi

exit "$FAILED"
