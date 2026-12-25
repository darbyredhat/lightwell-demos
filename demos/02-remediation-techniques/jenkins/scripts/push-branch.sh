#!/usr/bin/env bash
# Stage "Push branch" of lightwell-remediate: applies the version bumps from out/matches.json to app/,
# commits them as lightwell-bot, and pushes lightwell/remediations with --force-with-lease.
# Writes out/pushed when it pushed something. Needs GITHUB_TOKEN (repo scope).
set -euo pipefail

PLUGIN=/opt/lightwell/plugin
OUT="$WORKSPACE/out"
BRANCH="lightwell/remediations"
TITLE=$(cat "$OUT/pr-title.txt")
cd "$WORKSPACE/app"

git config user.name "lightwell-bot"
git config user.email "lightwell-bot@users.noreply.github.com"
# The token goes in an HTTP header through environment config, so it is never written to disk or argv.
export GIT_CONFIG_COUNT=1
export GIT_CONFIG_KEY_0="http.https://github.com/.extraheader"
GIT_CONFIG_VALUE_0="AUTHORIZATION: basic $(printf 'x-access-token:%s' "$GITHUB_TOKEN" | base64 -w0)"
export GIT_CONFIG_VALUE_0

# Fetch the remote branch, if any, so the push can lease against its current tip. The lease names the
# expected tip explicitly: a --depth 1 clone maps only main to a remote-tracking ref, so a bare
# --force-with-lease would refuse the push ("stale info") once the branch exists.
git fetch -q origin "+refs/heads/$BRANCH:refs/remotes/origin/$BRANCH" 2>/dev/null || true
EXPECTED=$(git rev-parse -q --verify "refs/remotes/origin/$BRANCH" || true)
git switch -q -C "$BRANCH"
python3 "$PLUGIN/apply_bumps.py" --root . --matches "$OUT/matches.json"

python3 -c "import json, sys; print('\n'.join(m['pom'] for m in json.load(open(sys.argv[1]))['matches']))" "$OUT/matches.json" |
  while read -r pom; do git add "$pom"; done
if git diff --cached --quiet; then
  echo "No pom changes to commit."
  exit 0
fi
git commit -q -m "$TITLE"
# An empty expected value means the branch must not exist yet.
git push -q --force-with-lease="refs/heads/$BRANCH:$EXPECTED" origin "$BRANCH"
touch "$OUT/pushed"
git show --stat --format='%h %s' HEAD
echo "Pushed $BRANCH: $TITLE"
