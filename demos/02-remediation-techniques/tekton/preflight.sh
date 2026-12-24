#!/usr/bin/env bash
# Read-only checks before presenting the Tekton demo. Prints OK or FAIL per check; exits 1 if any check fails.
#
# Usage: demos/02-remediation-techniques/tekton/preflight.sh OWNER
# Requires: oc (logged in to the demo cluster), gh (logged in as OWNER), tkn, curl, git.
# Doesn't check the Lightwell catalog against the public feed: do the dry run in the README's checklist.
set -uo pipefail

OWNER="${1:?Usage: $0 OWNER (your GitHub user or org)}"
APP_REPO="$OWNER/lightwell-demo-payments-tekton"
NS="lightwell-demo"
PLUGIN_REPO="https://github.com/darbyredhat/lightwell-demos.git"
PLUGIN_TAG="demo-tekton-v1"
RULESET="lightwell-demo-required-check"
FAILED=0

ok()   { echo "OK    $1"; }
fail() { echo "FAIL  $1"; FAILED=1; }

if command -v tkn >/dev/null 2>&1; then ok "tkn installed"; else fail "tkn installed (brew install tektoncd-cli)"; fi
if gh auth status >/dev/null 2>&1; then ok "gh logged in"; else fail "gh logged in (gh auth login)"; exit 1; fi
if oc whoami >/dev/null 2>&1; then
  ok "oc logged in to $(oc whoami --show-server)"
else
  fail "oc logged in (oc login; a new cluster also needs setup-cluster.sh)"; exit 1
fi
if oc get project "$NS" >/dev/null 2>&1; then ok "project $NS"; else fail "project $NS (run setup-cluster.sh)"; exit 1; fi

for secret in lightwell-github-token github-webhook-secret; do
  if oc get secret "$secret" -n "$NS" >/dev/null 2>&1; then ok "secret $secret"; else fail "secret $secret (run setup-cluster.sh)"; fi
done

missing=""
for task in lightwell-git-clone lightwell-scan-and-bump lightwell-open-pr github-set-status mvn-verify; do
  oc get task.tekton.dev "$task" -n "$NS" >/dev/null 2>&1 || missing="$missing $task"
done
for pipeline in lightwell-remediate pr-verify; do
  oc get pipeline.tekton.dev "$pipeline" -n "$NS" >/dev/null 2>&1 || missing="$missing $pipeline"
done
if [[ -z "$missing" ]]; then ok "Tasks and Pipelines"; else fail "Tasks and Pipelines (missing:$missing; run setup-cluster.sh)"; fi

if oc get pvc maven-cache -n "$NS" >/dev/null 2>&1; then ok "volume maven-cache"; else fail "volume maven-cache (run setup-cluster.sh)"; fi

if git ls-remote --exit-code --tags "$PLUGIN_REPO" "refs/tags/$PLUGIN_TAG" >/dev/null 2>&1; then
  ok "Lightwell scripts tag $PLUGIN_TAG"
else
  fail "Lightwell scripts tag $PLUGIN_TAG (push it; see setup.md, step 0)"
fi

ready=$(oc get eventlistener github-listener -n "$NS" -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null)
if [[ "$ready" == "True" ]]; then ok "EventListener ready"; else fail "EventListener ready (run setup-cluster.sh)"; fi

host=$(oc get route lightwell-listener -n "$NS" -o jsonpath='{.spec.host}' 2>/dev/null)
code=$(curl -ks -o /dev/null -w '%{http_code}' --max-time 20 "https://$host" 2>/dev/null)
if [[ -n "$host" && "$code" != "000" && "$code" != "503" ]]; then ok "Route answers"; else fail "Route answers (https://$host returned ${code:-nothing})"; fi

hook=$(gh api "repos/$APP_REPO/hooks" --jq '[.[] | select(.config.url | test("lightwell-listener"))][0] | "\(.config.url) \(.last_response.code)"' 2>/dev/null)
hook_url=${hook%% *}
hook_code=${hook##* }
if [[ -n "$host" && "$hook_url" == "https://$host" ]]; then ok "webhook points at the Route"; else fail "webhook points at the Route (run setup-cluster.sh)"; fi
if [[ "$hook_code" =~ ^2 || "$hook_code" == "null" ]]; then
  ok "webhook last delivery (${hook_code/null/none yet})"
else
  fail "webhook last delivery (HTTP ${hook_code:-?}; see the repo's Settings > Webhooks > Recent Deliveries)"
fi

enforcement=$(gh api "repos/$APP_REPO/rulesets" --jq ".[] | select(.name == \"$RULESET\") | .enforcement" 2>/dev/null)
if [[ "$enforcement" == "active" ]]; then
  ok "tekton/mvn-verify required on main"
else
  fail "tekton/mvn-verify required on main (ruleset ${enforcement:-missing}; run setup-cluster.sh)"
fi

open=$(gh pr list -R "$APP_REPO" --state open --json number --jq 'length')
if [[ "$open" == "0" ]]; then ok "no open PRs"; else fail "no open PRs (${open:-?} open; run reset.sh)"; fi

if gh api "repos/$APP_REPO/git/ref/heads/lightwell/remediations" >/dev/null 2>&1; then
  fail "no lightwell/remediations branch (run reset.sh)"
else
  ok "no lightwell/remediations branch"
fi

start=$(gh api "repos/$APP_REPO/git/ref/tags/demo-start" --jq .object.sha 2>/dev/null)
main=$(gh api "repos/$APP_REPO/git/ref/heads/main" --jq .object.sha 2>/dev/null)
if [[ -n "$start" && "$start" == "$main" ]]; then ok "main at demo-start"; else fail "main at demo-start (run reset.sh)"; fi

exit "$FAILED"
