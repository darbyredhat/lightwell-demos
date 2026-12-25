#!/usr/bin/env bash
# Installs the Lightwell Transform agent skill for GitHub Copilot (run once, and again to update):
#   ~/.copilot/skills/lightwell-transform   the skill, pinned to SKILL_COMMIT
#   ~/.copilot/skills/lightwell-transform/catalog.json   generated from this repo's shared catalog
#   ~/lightwell-copilot-demo   the empty folder you open in VS Code; the skill clones the app into it
#
# Usage: demos/02-remediation-techniques/github-copilot/install-skill.sh
# Requires: git, python3.
set -euo pipefail

SKILL_REPO="https://github.com/rstroop/lightwell-transform.git"
SKILL_COMMIT="89172be"
SKILL_DIR="$HOME/.copilot/skills/lightwell-transform"
WORKSPACE="$HOME/lightwell-copilot-demo"
DEMO="$(cd "$(dirname "$0")" && pwd)"

if [[ -d "$SKILL_DIR/.git" ]]; then
  git -C "$SKILL_DIR" fetch -q origin
  echo "OK    skill already cloned at $SKILL_DIR"
else
  git clone -q "$SKILL_REPO" "$SKILL_DIR"
  echo "OK    cloned the skill to $SKILL_DIR"
fi
git -C "$SKILL_DIR" checkout -q --detach "$SKILL_COMMIT"
echo "OK    skill at commit $SKILL_COMMIT"

python3 "$DEMO/generate-catalog.py" "$SKILL_DIR/catalog.json"

mkdir -p "$WORKSPACE"
echo "OK    workspace folder $WORKSPACE"
