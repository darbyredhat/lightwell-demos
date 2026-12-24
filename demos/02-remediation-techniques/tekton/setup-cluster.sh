#!/usr/bin/env bash
# Sets up the Tekton demo on the OpenShift cluster you're logged in to with oc. Rerun it for each new
# cluster (demo.redhat.com clusters expire); it is safe to rerun on the same cluster.
#   1. Installs the OpenShift Pipelines operator if the cluster doesn't have it (needs cluster-admin).
#   2. Creates the project lightwell-demo and the Secrets lightwell-github-token and github-webhook-secret.
#      The token is read without echo and never written to a file; the webhook secret is generated.
#   3. Applies the Tasks, Pipelines, Triggers, Route, and the maven-cache volume in tekton/.
#   4. Points the GitHub webhook on OWNER/lightwell-demo-payments-tekton at the Route (creates or updates it).
#   5. Makes tekton/mvn-verify a required check on main with a repository ruleset (creates or updates it).
#
# Usage: demos/02-remediation-techniques/tekton/setup-cluster.sh OWNER
#   ROTATE_TOKEN=1 to replace the GitHub token already stored on the cluster.
# Requires: oc (logged in as cluster-admin, or Pipelines already installed), gh (logged in as OWNER),
#           python3, openssl, curl.
set -euo pipefail

OWNER="${1:?Usage: $0 OWNER (your GitHub user or org)}"
DEMO="$(cd "$(dirname "$0")" && pwd)"
APP_REPO="$OWNER/lightwell-demo-payments-tekton"
NS="lightwell-demo"
PLUGIN_REPO="https://github.com/darbyredhat/lightwell-demos.git"
PLUGIN_TAG="demo-tekton-v1"   # keep in step with plugin-revision in tekton/pipelines/lightwell-remediate.yaml
RULESET="lightwell-demo-required-check"

oc whoami >/dev/null 2>&1 || { echo "Log in to the cluster first: oc login ..." >&2; exit 1; }
gh auth status >/dev/null 2>&1 || { echo "Log in first: gh auth login" >&2; exit 1; }
gh repo view "$APP_REPO" >/dev/null 2>&1 || { echo "$APP_REPO not found; run create-demo-repo.sh first." >&2; exit 1; }
git ls-remote --exit-code --tags "$PLUGIN_REPO" "refs/tags/$PLUGIN_TAG" >/dev/null 2>&1 ||
  { echo "Tag $PLUGIN_TAG not found in $PLUGIN_REPO; push it first (see setup.md, step 0)." >&2; exit 1; }
CONSOLE_URL=$(oc whoami --show-console)
echo "OK    logged in to $(oc whoami --show-server) as $(oc whoami)"

# 1. OpenShift Pipelines
wait_for() {  # wait_for DESCRIPTION COMMAND...: retries every 10 seconds for up to 15 minutes
  local description="$1"; shift
  for _ in $(seq 90); do
    if "$@" >/dev/null 2>&1; then return 0; fi
    sleep 10
  done
  echo "FAIL  timed out waiting for $description" >&2
  exit 1
}
if oc get crd pipelines.tekton.dev >/dev/null 2>&1; then
  echo "SKIP  OpenShift Pipelines already installed"
else
  if ! oc auth can-i create subscriptions.operators.coreos.com -n openshift-operators >/dev/null 2>&1; then
    echo "OpenShift Pipelines isn't installed and you can't install operators; ask a cluster-admin to install it." >&2
    exit 1
  fi
  oc apply -f - >/dev/null <<'YAML'
apiVersion: operators.coreos.com/v1alpha1
kind: Subscription
metadata:
  name: openshift-pipelines-operator-rh
  namespace: openshift-operators
spec:
  channel: latest
  name: openshift-pipelines-operator-rh
  source: redhat-operators
  sourceNamespace: openshift-marketplace
YAML
  echo "OK    OpenShift Pipelines operator subscribed; waiting for it to install (5 to 10 minutes)"
fi
wait_for "Tekton Pipelines" oc get crd pipelines.tekton.dev
wait_for "Tekton Triggers" oc get clusterinterceptor github
wait_for "the EventListener cluster roles" oc get clusterrole tekton-triggers-eventlistener-clusterroles
echo "OK    OpenShift Pipelines ready"

# 2. Project and Secrets
if oc get project "$NS" >/dev/null 2>&1; then
  echo "SKIP  project $NS exists"
else
  oc new-project "$NS" --skip-config-write >/dev/null
  echo "OK    created project $NS"
fi

if oc get secret lightwell-github-token -n "$NS" >/dev/null 2>&1 && [[ "${ROTATE_TOKEN:-0}" != "1" ]]; then
  echo "SKIP  secret lightwell-github-token exists (ROTATE_TOKEN=1 to replace it)"
else
  echo "Paste a classic GitHub token with repo scope (see setup.md). Input is hidden."
  read -rs TOKEN_INPUT
  [[ -n "$TOKEN_INPUT" ]] || { echo "No token entered." >&2; exit 1; }
  scopes=$(printf 'Authorization: Bearer %s' "$TOKEN_INPUT" | curl -fsS -o /dev/null -D - -H @- https://api.github.com/user |
    tr -d '\r' | awk -F': ' 'tolower($1) == "x-oauth-scopes" {print $2}') || { echo "GitHub rejected the token." >&2; exit 1; }
  if ! tr ',' '\n' <<<"$scopes" | tr -d ' ' | grep -qx repo; then
    echo "The token needs repo scope (it has: ${scopes:-none}). Use a classic token; see setup.md." >&2
    exit 1
  fi
  printf '%s' "$TOKEN_INPUT" |
    oc create secret generic lightwell-github-token -n "$NS" --from-file=token=/dev/stdin --dry-run=client -o yaml |
    oc apply -f - >/dev/null
  unset TOKEN_INPUT
  echo "OK    secret lightwell-github-token set (repo scope)"
fi

if oc get secret github-webhook-secret -n "$NS" >/dev/null 2>&1; then
  echo "SKIP  secret github-webhook-secret exists"
else
  openssl rand -hex 20 | tr -d '\n' |
    oc create secret generic github-webhook-secret -n "$NS" --from-file=secretToken=/dev/stdin --dry-run=client -o yaml |
    oc apply -f - >/dev/null
  echo "OK    secret github-webhook-secret generated"
fi

# 3. Tekton resources
for file in "$DEMO"/tekton/maven-cache.yaml "$DEMO"/tekton/tasks/*.yaml "$DEMO"/tekton/pipelines/*.yaml "$DEMO"/tekton/triggers/*.yaml; do
  sed -e "s|OWNER|$OWNER|g" -e "s|CONSOLE_URL|$CONSOLE_URL|g" -e "s|NAMESPACE|$NS|g" "$file" | oc apply -n "$NS" -f - >/dev/null
done
echo "OK    applied Tasks, Pipelines, Triggers, Route, and the maven-cache volume"
wait_for "the EventListener deployment" oc get deployment el-github-listener -n "$NS"
oc rollout status deployment/el-github-listener -n "$NS" --timeout=300s >/dev/null
echo "OK    EventListener running"

# 4. GitHub webhook
HOST=$(oc get route lightwell-listener -n "$NS" -o jsonpath='{.spec.host}')
HOOK_URL="https://$HOST"
INSECURE_SSL=0
if ! curl -sS -o /dev/null --max-time 20 "$HOOK_URL" 2>/dev/null; then
  if curl -ksS -o /dev/null --max-time 20 "$HOOK_URL" 2>/dev/null; then
    INSECURE_SSL=1
    echo "WARN  the Route's certificate isn't trusted publicly; the webhook skips TLS verification"
  else
    echo "FAIL  $HOOK_URL doesn't answer; check the Route and the EventListener pod" >&2
    exit 1
  fi
fi

HOOK_ID=$(gh api "repos/$APP_REPO/hooks" --jq '[.[] | select(.config.url | test("lightwell-listener"))][0].id // empty')
export HOOK_URL INSECURE_SSL
WEBHOOK_SECRET=$(oc get secret github-webhook-secret -n "$NS" -o jsonpath='{.data.secretToken}' | base64 -d)
export WEBHOOK_SECRET
hook_json() {  # The secret goes through stdin, not the command line.
  python3 -c 'import json, os, sys
body = {"active": True, "events": ["pull_request"], "config": {
    "url": os.environ["HOOK_URL"], "content_type": "json",
    "secret": os.environ["WEBHOOK_SECRET"], "insecure_ssl": os.environ["INSECURE_SSL"]}}
if sys.argv[1] == "create":
    body["name"] = "web"
print(json.dumps(body))' "$1"
}
if [[ -n "$HOOK_ID" ]]; then
  hook_json update | gh api -X PATCH "repos/$APP_REPO/hooks/$HOOK_ID" --input - >/dev/null
  echo "OK    webhook updated: $HOOK_URL"
else
  hook_json create | gh api -X POST "repos/$APP_REPO/hooks" --input - >/dev/null
  echo "OK    webhook created: $HOOK_URL"
fi
unset WEBHOOK_SECRET

# 5. Required check on main. No bypass, so the Merge button stays blocked until tekton/mvn-verify passes;
# reset.sh turns the ruleset off briefly to move main back to demo-start.
RULESET_ID=$(gh api "repos/$APP_REPO/rulesets" --jq ".[] | select(.name == \"$RULESET\") | .id")
ruleset_json() {
  cat <<JSON
{"name": "$RULESET", "target": "branch", "enforcement": "active",
 "conditions": {"ref_name": {"include": ["~DEFAULT_BRANCH"], "exclude": []}},
 "rules": [{"type": "required_status_checks", "parameters": {
   "strict_required_status_checks_policy": false,
   "required_status_checks": [{"context": "tekton/mvn-verify"}]}}]}
JSON
}
if [[ -n "$RULESET_ID" ]]; then
  ruleset_json | gh api -X PUT "repos/$APP_REPO/rulesets/$RULESET_ID" --input - >/dev/null
  echo "OK    ruleset $RULESET updated: tekton/mvn-verify required on main"
else
  ruleset_json | gh api -X POST "repos/$APP_REPO/rulesets" --input - >/dev/null
  echo "OK    ruleset $RULESET created: tekton/mvn-verify required on main"
fi

echo
echo "Pipelines: $CONSOLE_URL/pipelines/ns/$NS"
echo "Next: demos/02-remediation-techniques/tekton/preflight.sh $OWNER"
