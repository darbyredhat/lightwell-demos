#!/usr/bin/env bash
# Creates the two GitLab plugin demo projects in your GitLab group (run once):
#   GROUP/lightwell-demo-plugin            the plugin (tools/lightwell-gitlab-plugin, plus the GitHub
#                                          plugin's scanner, CVE lookup, pom edits and catalog)
#   GROUP/lightwell-demo-payments-service  the app (apps/payments-service with a GitLab pipeline), tagged demo-start
# Both get the group's visibility (private in a private group). Allows force push on the app's main (reset.sh needs it), creates the label
# lightwell, and stores LIGHTWELL_TOKEN on the plugin project; the token is read without echo and
# never written to a file.
#
# Usage: demos/02-remediation-techniques/gitlab-plugin/create-demo-projects.sh GROUP
# Requires: glab (logged in), git, python3.
set -euo pipefail

GROUP="${1:?Usage: $0 GROUP (your GitLab group path, for example lightwell-demos-group)}"
REPO_ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
PLUGIN_PROJECT="$GROUP/lightwell-demo-plugin"
APP_PROJECT="$GROUP/lightwell-demo-payments-service"

enc() { python3 -I -c 'import sys, urllib.parse; print(urllib.parse.quote(sys.argv[1], safe=""))' "$1"; }

glab auth status >/dev/null 2>&1 || { echo "Log in first: glab auth login" >&2; exit 1; }
read -r GROUP_ID VISIBILITY < <(glab api "groups/$(enc "$GROUP")" | python3 -I -c 'import json, sys; g = json.load(sys.stdin); print(g["id"], g["visibility"])')
for project in "$PLUGIN_PROJECT" "$APP_PROJECT"; do
  if glab api "projects/$(enc "$project")" >/dev/null 2>&1; then
    echo "$project already exists. To start over, use reset.sh; to recreate, delete it on GitLab first." >&2
    exit 1
  fi
done

WORK="$(mktemp -d /tmp/lw-demo6.XXXXXX)"
trap 'rm -rf "$WORK"' EXIT

# Creates a project in the group, with the group's visibility, and pushes the folder's main branch to it.
publish() {
  local dir="$1" project="$2" description="$3"
  glab api -X POST projects -f name="$(basename "$project")" -f path="$(basename "$project")" \
    -f namespace_id="$GROUP_ID" -f visibility="$VISIBILITY" -f description="$description" >/dev/null
  git -C "$dir" init -q -b main
  git -C "$dir" add -A
  git -C "$dir" commit -q -m "Initial demo copy from lightwell-demos"
  git -C "$dir" -c credential.helper= -c credential.helper='!glab auth git-credential' \
    push -q "https://gitlab.com/$project.git" main
  echo "OK    created https://gitlab.com/$project ($VISIBILITY)"
}

# Plugin: the GitLab files, plus the GitHub plugin's Python and catalog in lightwell/.
PLUGIN_DIR="$WORK/lightwell-demo-plugin"
mkdir -p "$PLUGIN_DIR"
(cd "$REPO_ROOT/tools/lightwell-gitlab-plugin" && tar -cf - --exclude __pycache__ .gitlab-ci.yml lightwell README.md) | (cd "$PLUGIN_DIR" && tar -xf -)
for file in scan_poms.py osv_cves.py apply_bumps.py pull_catalog.py catalog.json; do
  cp "$REPO_ROOT/tools/lightwell-github-plugin/lightwell-github/$file" "$PLUGIN_DIR/lightwell/"
done
sed -i.bak "s|GROUP/lightwell-demo-|$GROUP/lightwell-demo-|g" "$PLUGIN_DIR/.gitlab-ci.yml" && rm -f "$PLUGIN_DIR/.gitlab-ci.yml.bak"
publish "$PLUGIN_DIR" "$PLUGIN_PROJECT" "Lightwell GitLab plugin (demo copy from lightwell-demos)"

# App: payments-service without the GitHub workflows and the GitHub plugin demo's badge, with a GitLab pipeline.
APP_DIR="$WORK/lightwell-demo-payments-service"
mkdir -p "$APP_DIR"
(cd "$REPO_ROOT/apps/payments-service" && tar -cf - --exclude target --exclude .idea --exclude .github .) | (cd "$APP_DIR" && tar -xf -)
sed -i.bak '/^\[!\[Lightwell library updates\]/d' "$APP_DIR/README.md" && rm -f "$APP_DIR/README.md.bak"
cp "$REPO_ROOT/tools/lightwell-gitlab-plugin/app-ci.yml" "$APP_DIR/.gitlab-ci.yml"
publish "$APP_DIR" "$APP_PROJECT" "Demo app for the Lightwell GitLab plugin (from lightwell-demos)"

git -C "$APP_DIR" tag demo-start
git -C "$APP_DIR" -c credential.helper= -c credential.helper='!glab auth git-credential' \
  push -q "https://gitlab.com/$APP_PROJECT.git" demo-start
echo "OK    tagged $APP_PROJECT main as demo-start"

glab api -X PATCH "projects/$(enc "$APP_PROJECT")/protected_branches/main" -f allow_force_push=true >/dev/null
echo "OK    allowed force push on $APP_PROJECT main (for reset.sh)"

glab api -X POST "projects/$(enc "$APP_PROJECT")/labels" -f name=lightwell -f color='#0E4429' \
  -f description="Lightwell remediation proposals" >/dev/null
echo "OK    created label lightwell on $APP_PROJECT"

echo
echo "Paste a GitLab personal access token with api scope (see setup.md)."
echo "Input is hidden. Press Enter on an empty line to skip and set it later."
read -rs TOKEN_INPUT
if [[ -n "$TOKEN_INPUT" ]]; then
  printf '%s' "$TOKEN_INPUT" | glab variable set LIGHTWELL_TOKEN --masked --hidden -R "$PLUGIN_PROJECT" >/dev/null
  echo "OK    variable LIGHTWELL_TOKEN set on $PLUGIN_PROJECT (masked, hidden)"
else
  echo "SKIP  variable not set"
fi
unset TOKEN_INPUT
