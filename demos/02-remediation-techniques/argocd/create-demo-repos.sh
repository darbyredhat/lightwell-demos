#!/usr/bin/env bash
# Creates the Argo CD demo's two repos under your GitHub account (run once):
#   OWNER/lightwell-demo-payments-argocd  the app (from apps/payments-service) plus a Containerfile, public,
#                                         no .github directory, tagged demo-start
#   OWNER/lightwell-demo-payments-gitops  what Argo CD deploys (from gitops/), public, tagged demo-start;
#                                         newTag is the app's demo-start commit (the baseline image)
# The cluster side (pipelines, Argo CD, webhooks, token) is set up by ansible/argocd.yml, for each new cluster.
#
# Usage: demos/02-remediation-techniques/argocd/create-demo-repos.sh OWNER
# Requires: gh (logged in as OWNER), git.
set -euo pipefail

OWNER="${1:?Usage: $0 OWNER (your GitHub user or org)}"
DEMO="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$DEMO/../../.." && pwd)"
APP_REPO="$OWNER/lightwell-demo-payments-argocd"
GITOPS_REPO="$OWNER/lightwell-demo-payments-gitops"

gh auth status >/dev/null 2>&1 || { echo "Log in first: gh auth login" >&2; exit 1; }
for repo in "$APP_REPO" "$GITOPS_REPO"; do
  if gh repo view "$repo" >/dev/null 2>&1; then
    echo "$repo already exists. To start over, use the playbook's reset; to recreate, delete both repos on GitHub first." >&2
    exit 1
  fi
done

WORK="$(mktemp -d /tmp/lw-argocd-repos.XXXXXX)"
trap 'rm -rf "$WORK"' EXIT

# App repo
mkdir "$WORK/app"
(cd "$REPO_ROOT/apps/payments-service" && tar -cf - --exclude target --exclude .idea --exclude .github .) | (cd "$WORK/app" && tar -xf -)
cp "$DEMO/app/Containerfile" "$WORK/app/Containerfile"
# The GitHub plugin demo's badge and GitHub workflows don't apply here.
sed -i.bak \
  -e '/^\[!\[Lightwell library updates\]/d' \
  -e 's|^In the GitHub plugin demo repo, .*|In the Argo CD demo repo, OpenShift Pipelines runs `mvn verify` on each pull request (the `tekton/mvn-verify` check) and, after each merge to `main`, builds the image from `Containerfile` and commits its tag to `lightwell-demo-payments-gitops`, which Argo CD deploys. The repo has no GitHub workflows.|' \
  "$WORK/app/README.md" && rm -f "$WORK/app/README.md.bak"
git -C "$WORK/app" init -q -b main
git -C "$WORK/app" add -A
git -C "$WORK/app" commit -q -m "Initial demo copy from lightwell-demos"
git -C "$WORK/app" tag demo-start
BASELINE_TAG=$(git -C "$WORK/app" rev-parse --short=7 HEAD)

gh repo create "$APP_REPO" --public --description "Demo app for Lightwell with OpenShift Pipelines and Argo CD (from lightwell-demos)" >/dev/null
echo "OK    created https://github.com/$APP_REPO"
gh label create lightwell -R "$APP_REPO" --description "Lightwell remediation proposals" --color "0E4429" >/dev/null
echo "OK    created label lightwell"
git -C "$WORK/app" remote add origin "https://github.com/$APP_REPO.git"
git -C "$WORK/app" push -q origin main demo-start
echo "OK    pushed main, tagged demo-start ($BASELINE_TAG)"

# GitOps repo
mkdir "$WORK/gitops"
cp "$DEMO"/gitops/* "$WORK/gitops/"
sed -i.bak "s|BASELINE_TAG|$BASELINE_TAG|" "$WORK/gitops/kustomization.yaml" && rm -f "$WORK/gitops/kustomization.yaml.bak"
git -C "$WORK/gitops" init -q -b main
git -C "$WORK/gitops" add -A
git -C "$WORK/gitops" commit -q -m "Deploy payments-service $BASELINE_TAG (demo-start)"
git -C "$WORK/gitops" tag demo-start

gh repo create "$GITOPS_REPO" --public --description "What Argo CD deploys for the Lightwell Argo CD demo (from lightwell-demos)" >/dev/null
echo "OK    created https://github.com/$GITOPS_REPO"
git -C "$WORK/gitops" remote add origin "https://github.com/$GITOPS_REPO.git"
git -C "$WORK/gitops" push -q origin main demo-start
echo "OK    pushed main, tagged demo-start (deploys payments-service:$BASELINE_TAG)"
echo
echo "Next: log in to your cluster with oc, then run: GITHUB_OWNER=$OWNER ansible-playbook ansible/argocd.yml"
