#!/usr/bin/env bash
# Read-only checks before presenting the Argo CD demo. Prints OK or FAIL per check; exits 1 if any check fails.
#
# Usage: demos/02-remediation-techniques/argocd/preflight.sh OWNER
# Requires: oc (logged in to the demo cluster), gh (logged in as OWNER), curl, git.
# Doesn't check the Lightwell catalog against the public feed: do the dry run in the README's checklist.
set -uo pipefail

OWNER="${1:?Usage: $0 OWNER (your GitHub user or org)}"
APP_REPO="$OWNER/lightwell-demo-payments-argocd"
GITOPS_REPO="$OWNER/lightwell-demo-payments-gitops"
NS="lightwell-argocd"
APP="lightwell-payments-service"
PLUGIN_REPO="https://github.com/darbyredhat/lightwell-demos.git"
PLUGIN_TAG="demo-tekton-v1"
RULESET="lightwell-demo-required-check"
FAILED=0

ok()   { echo "OK    $1"; }
fail() { echo "FAIL  $1"; FAILED=1; }

if gh auth status >/dev/null 2>&1; then ok "gh logged in"; else fail "gh logged in (gh auth login)"; exit 1; fi
if oc whoami >/dev/null 2>&1; then
  ok "oc logged in to $(oc whoami --show-server)"
else
  fail "oc logged in (oc login; a new cluster also needs ansible/argocd.yml)"; exit 1
fi
if oc get project "$NS" >/dev/null 2>&1; then ok "project $NS"; else fail "project $NS (run ansible/argocd.yml)"; exit 1; fi

for secret in lightwell-github-token github-webhook-secret; do
  if oc get secret "$secret" -n "$NS" >/dev/null 2>&1; then ok "secret $secret"; else fail "secret $secret (run ansible/argocd.yml)"; fi
done

missing=""
for task in lightwell-git-clone lightwell-scan-and-bump lightwell-open-pr github-set-status mvn-verify lightwell-build-image lightwell-update-gitops; do
  oc get task.tekton.dev "$task" -n "$NS" >/dev/null 2>&1 || missing="$missing $task"
done
for pipeline in lightwell-remediate pr-verify build-and-deploy; do
  oc get pipeline.tekton.dev "$pipeline" -n "$NS" >/dev/null 2>&1 || missing="$missing $pipeline"
done
if [[ -z "$missing" ]]; then ok "Tasks and Pipelines"; else fail "Tasks and Pipelines (missing:$missing; run ansible/argocd.yml)"; fi

if oc get pvc maven-cache -n "$NS" >/dev/null 2>&1; then ok "volume maven-cache"; else fail "volume maven-cache (run ansible/argocd.yml)"; fi

if git ls-remote --exit-code --tags "$PLUGIN_REPO" "refs/tags/$PLUGIN_TAG" >/dev/null 2>&1; then
  ok "Lightwell scripts tag $PLUGIN_TAG"
else
  fail "Lightwell scripts tag $PLUGIN_TAG (see the Tekton demo's setup.md, step 0)"
fi

ready=$(oc get eventlistener github-listener -n "$NS" -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null)
if [[ "$ready" == "True" ]]; then ok "EventListener ready"; else fail "EventListener ready (run ansible/argocd.yml)"; fi

# GitHub: both repos at demo-start, nothing left over from the last run.
app_start=$(gh api "repos/$APP_REPO/git/ref/tags/demo-start" --jq .object.sha 2>/dev/null)
app_main=$(gh api "repos/$APP_REPO/git/ref/heads/main" --jq .object.sha 2>/dev/null)
if [[ -n "$app_start" && "$app_start" == "$app_main" ]]; then ok "app main at demo-start"; else fail "app main at demo-start (ansible-playbook ansible/argocd.yml --tags reset)"; fi
gitops_start=$(gh api "repos/$GITOPS_REPO/git/ref/tags/demo-start" --jq .object.sha 2>/dev/null)
gitops_main=$(gh api "repos/$GITOPS_REPO/git/ref/heads/main" --jq .object.sha 2>/dev/null)
if [[ -n "$gitops_start" && "$gitops_start" == "$gitops_main" ]]; then ok "GitOps main at demo-start"; else fail "GitOps main at demo-start (--tags reset)"; fi

baseline=${app_start:0:7}
deployed_tag=$(gh api "repos/$GITOPS_REPO/contents/kustomization.yaml?ref=demo-start" --jq .content 2>/dev/null | base64 -d 2>/dev/null | sed -n 's/^ *newTag: *//p')
if [[ -n "$baseline" && "$deployed_tag" == "$baseline" ]]; then
  ok "GitOps demo-start deploys the app's demo-start ($baseline)"
else
  fail "GitOps demo-start deploys the app's demo-start (newTag ${deployed_tag:-?}, expected ${baseline:-?})"
fi

open=$(gh pr list -R "$APP_REPO" --state open --json number --jq 'length')
if [[ "$open" == "0" ]]; then ok "no open PRs"; else fail "no open PRs (${open:-?} open; --tags reset)"; fi
if gh api "repos/$APP_REPO/git/ref/heads/lightwell/remediations" >/dev/null 2>&1; then
  fail "no lightwell/remediations branch (--tags reset)"
else
  ok "no lightwell/remediations branch"
fi

enforcement=$(gh api "repos/$APP_REPO/rulesets" --jq ".[] | select(.name == \"$RULESET\") | .enforcement" 2>/dev/null)
if [[ "$enforcement" == "active" ]]; then
  ok "tekton/mvn-verify required on main"
else
  fail "tekton/mvn-verify required on main (ruleset ${enforcement:-missing}; run ansible/argocd.yml)"
fi

# Webhooks: app repo to the EventListener, GitOps repo to Argo CD.
listener_host=$(oc get route lightwell-listener -n "$NS" -o jsonpath='{.spec.host}' 2>/dev/null)
argocd_host=$(oc get route openshift-gitops-server -n openshift-gitops -o jsonpath='{.spec.host}' 2>/dev/null)
check_hook() {  # check_hook REPO EXPECTED_URL DESCRIPTION
  local hook url code
  hook=$(gh api "repos/$1/hooks" --jq "[.[] | select(.config.url == \"$2\")][0] | \"\(.config.url) \(.last_response.code)\"" 2>/dev/null)
  url=${hook%% *}
  code=${hook##* }
  if [[ "$url" == "$2" ]]; then ok "$3 webhook points at the cluster"; else fail "$3 webhook points at $2 (run ansible/argocd.yml)"; return; fi
  if [[ "$code" =~ ^2 || "$code" == "null" ]]; then
    ok "$3 webhook last delivery (${code/null/none yet})"
  else
    fail "$3 webhook last delivery (HTTP ${code:-?}; see $1 Settings > Webhooks > Recent Deliveries)"
  fi
}
check_hook "$APP_REPO" "https://$listener_host" "app repo"
check_hook "$GITOPS_REPO" "https://$argocd_host/api/webhook" "GitOps repo"

# Argo CD and the running app.
image=$(oc get istag "payments-service:$baseline" -n "$NS" -o name 2>/dev/null)
if [[ -n "$image" ]]; then ok "baseline image payments-service:$baseline"; else fail "baseline image payments-service:$baseline (run ansible/argocd.yml)"; fi

status=$(oc get application.argoproj.io "$APP" -n openshift-gitops -o jsonpath='{.status.sync.status} {.status.health.status} {.status.sync.revision}' 2>/dev/null)
read -r sync health revision <<<"$status"
if [[ "$sync" == "Synced" && "$health" == "Healthy" && "$revision" == "$gitops_start" ]]; then
  ok "Argo CD $APP Synced and Healthy at demo-start"
else
  fail "Argo CD $APP Synced and Healthy at demo-start (got: ${status:-nothing}; --tags reset)"
fi

app_host=$(oc get route payments-service -n "$NS" -o jsonpath='{.spec.host}' 2>/dev/null)
libraries=$(curl -ks --max-time 20 "https://$app_host/api/libraries" 2>/dev/null)
if [[ "$libraries" == *'"com.fasterxml.woodstox:woodstox-core":"6.0.3"'* ]]; then
  ok "app reports woodstox-core 6.0.3 (https://$app_host/api/libraries)"
else
  fail "app reports woodstox-core 6.0.3 (got: ${libraries:-no answer from https://$app_host/api/libraries})"
fi

exit "$FAILED"
