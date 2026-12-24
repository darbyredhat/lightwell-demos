#!/usr/bin/env bash
# Creates the two Bitbucket plugin demo repos in your Bitbucket Cloud workspace (run once), in the project
# LWD ("Lightwell Demos", created if missing), both private:
#   WORKSPACE/lightwell-demo-plugin            the plugin (tools/lightwell-bitbucket-plugin, plus the GitHub
#                                              plugin's scanner, CVE lookup, pom edits and catalog)
#   WORKSPACE/lightwell-demo-payments-service  the app (apps/payments-service with a Bitbucket pipeline), tagged demo-start
# Enables Pipelines on both and stores LIGHTWELL_TOKEN on the plugin as a secured repository variable. The pipeline
# token comes from LIGHTWELL_TOKEN in the environment, or is read without echo; it's never written to a file.
#
# Usage: demos/02-remediation-techniques/bitbucket-plugin/create-demo-repos.sh WORKSPACE
# Requires: git, curl, python3, and BITBUCKET_API_TOKEN (the setup token; see setup.md, bbenv). Prints no secrets.
set -euo pipefail

WORKSPACE="${1:?Usage: $0 WORKSPACE (your Bitbucket workspace ID, for example darbyredhat)}"
REPO_ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
PROJECT_KEY="LWD"
PLUGIN_REPO="$WORKSPACE/lightwell-demo-plugin"
APP_REPO="$WORKSPACE/lightwell-demo-payments-service"
API="https://api.bitbucket.org/2.0"

: "${BITBUCKET_API_TOKEN:?Run bbenv first (see setup.md)}"
# curl reads the auth header from a config file (process substitution), so the token never appears in argv.
bb_api() {  # bb_api METHOD PATH [JSON_BODY]: prints the response; on HTTP errors, prints it to stderr and fails
  local method="$1" path="$2" body="${3:-}"
  local data=() response
  [[ -n "$body" ]] && data=(-H "Content-Type: application/json" --data "$body")
  if ! response=$(curl -sS --fail-with-body -X "$method" "$API/$path" \
      -K <(printf 'header = "Authorization: Bearer %s"\n' "$BITBUCKET_API_TOKEN") \
      -H "Accept: application/json" ${data[@]+"${data[@]}"}); then
    echo "Bitbucket API $method $path failed: $response" >&2
    return 1
  fi
  printf '%s\n' "$response"
}
GIT_AUTH=(-c credential.helper= -c 'credential.helper=!f() { echo username=x-bitbucket-api-token-auth; echo "password=$BITBUCKET_API_TOKEN"; }; f')

bb_api GET "workspaces/$WORKSPACE" >/dev/null || { echo "Can't read workspace $WORKSPACE: check the workspace ID and the token's scopes (setup.md)." >&2; exit 1; }
for repo in "$PLUGIN_REPO" "$APP_REPO"; do
  if bb_api GET "repositories/$repo" >/dev/null 2>&1; then
    echo "$repo already exists. To start over, use reset.sh; to recreate, delete it on Bitbucket first." >&2
    exit 1
  fi
done

if bb_api GET "workspaces/$WORKSPACE/projects/$PROJECT_KEY" >/dev/null 2>&1; then
  echo "OK    project $PROJECT_KEY exists"
else
  bb_api POST "workspaces/$WORKSPACE/projects" "{\"name\": \"Lightwell Demos\", \"key\": \"$PROJECT_KEY\", \"is_private\": true}" >/dev/null
  echo "OK    created project $PROJECT_KEY (Lightwell Demos)"
fi

WORK="$(mktemp -d /tmp/lw-bitbucket.XXXXXX)"
trap 'rm -rf "$WORK"' EXIT

# Creates a private repo in the project, enables Pipelines, and pushes the folder's main branch to it.
publish() {
  local dir="$1" repo="$2" description="$3"
  bb_api POST "repositories/$repo" "{\"scm\": \"git\", \"is_private\": true, \"project\": {\"key\": \"$PROJECT_KEY\"}, \"description\": \"$description\"}" >/dev/null
  bb_api PUT "repositories/$repo/pipelines_config" '{"enabled": true}' >/dev/null
  git -C "$dir" init -q -b main
  git -C "$dir" add -A
  git -C "$dir" commit -q -m "Initial demo copy from lightwell-demos"
  git -C "$dir" "${GIT_AUTH[@]}" push -q "https://bitbucket.org/$repo.git" main
  echo "OK    created https://bitbucket.org/$repo (private, Pipelines enabled)"
}

# Plugin: the Bitbucket files, plus the GitHub plugin's Python and catalog in lightwell/.
PLUGIN_DIR="$WORK/lightwell-demo-plugin"
mkdir -p "$PLUGIN_DIR"
(cd "$REPO_ROOT/tools/lightwell-bitbucket-plugin" && tar -cf - --exclude __pycache__ bitbucket-pipelines.yml lightwell README.md) | (cd "$PLUGIN_DIR" && tar -xf -)
for file in scan_poms.py osv_cves.py apply_bumps.py pull_catalog.py catalog.json; do
  cp "$REPO_ROOT/tools/lightwell-github-plugin/lightwell-github/$file" "$PLUGIN_DIR/lightwell/"
done
sed -i.bak "s|WORKSPACE/lightwell-demo-|$WORKSPACE/lightwell-demo-|g" "$PLUGIN_DIR/bitbucket-pipelines.yml" && rm -f "$PLUGIN_DIR/bitbucket-pipelines.yml.bak"
publish "$PLUGIN_DIR" "$PLUGIN_REPO" "Lightwell Bitbucket plugin (demo copy from lightwell-demos)"

# App: payments-service without the GitHub workflows and the GitHub plugin demo's badge, with a Bitbucket pipeline.
APP_DIR="$WORK/lightwell-demo-payments-service"
mkdir -p "$APP_DIR"
(cd "$REPO_ROOT/apps/payments-service" && tar -cf - --exclude target --exclude .idea --exclude .github .) | (cd "$APP_DIR" && tar -xf -)
sed -i.bak '/^\[!\[Lightwell library updates\]/d' "$APP_DIR/README.md" && rm -f "$APP_DIR/README.md.bak"
cp "$REPO_ROOT/tools/lightwell-bitbucket-plugin/app-pipelines.yml" "$APP_DIR/bitbucket-pipelines.yml"
publish "$APP_DIR" "$APP_REPO" "Demo app for the Lightwell Bitbucket plugin (from lightwell-demos)"

git -C "$APP_DIR" tag demo-start
git -C "$APP_DIR" "${GIT_AUTH[@]}" push -q "https://bitbucket.org/$APP_REPO.git" demo-start
echo "OK    tagged $APP_REPO main as demo-start"

if [[ -z "${LIGHTWELL_TOKEN:-}" ]]; then
  echo
  echo "Paste the pipeline API token (repository and pull request scopes; see setup.md)."
  echo "Input is hidden. Press Enter on an empty line to skip and set it later."
  read -rs LIGHTWELL_TOKEN
fi
if [[ -n "$LIGHTWELL_TOKEN" ]]; then
  body=$(LIGHTWELL_TOKEN="$LIGHTWELL_TOKEN" python3 -I -c 'import json, os; print(json.dumps({"key": "LIGHTWELL_TOKEN", "value": os.environ["LIGHTWELL_TOKEN"], "secured": True}))')
  # The body goes through stdin, so the token isn't in argv.
  printf '%s' "$body" | curl -sf -X POST "$API/repositories/$PLUGIN_REPO/pipelines_config/variables/" \
    -K <(printf 'header = "Authorization: Bearer %s"\n' "$BITBUCKET_API_TOKEN") \
    -H "Content-Type: application/json" --data @- >/dev/null
  echo "OK    secured variable LIGHTWELL_TOKEN set on $PLUGIN_REPO"
else
  echo "SKIP  variable not set"
fi
unset LIGHTWELL_TOKEN body
