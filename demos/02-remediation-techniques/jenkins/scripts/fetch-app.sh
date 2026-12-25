#!/usr/bin/env bash
# Stage "Fetch app" of lightwell-remediate: clones TARGET_REPO (owner/name) from GitHub into app/
# and clears out/ from the previous build. Runs in the Jenkins job workspace.
set -euo pipefail

if ! [[ "$TARGET_REPO" =~ ^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$ ]]; then
  echo "TARGET_REPO must be owner/name (got: $TARGET_REPO)" >&2
  exit 1
fi
rm -rf app out
mkdir out
git clone -q --depth 1 "https://github.com/$TARGET_REPO.git" app
echo "Cloned $TARGET_REPO at $(git -C app rev-parse --short HEAD)"
