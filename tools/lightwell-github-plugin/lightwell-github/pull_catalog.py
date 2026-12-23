#!/usr/bin/env python3
"""Replace the local catalog.json with the latest one from lightwell-demos.

Each plugin run calls this first, so the GitHub and GitLab plugins always use the catalog
on lightwell-demos main, instead of their own copies. If the download fails or doesn't look
like a catalog, the local copy is kept and a warning is printed, so the run still works.
Set LIGHTWELL_CATALOG_URL to pull from somewhere else.
"""

from __future__ import annotations

import argparse
import json
import os
import urllib.request

DEFAULT_URL = (
    "https://raw.githubusercontent.com/darbyredhat/lightwell-demos/main/"
    "tools/lightwell-github-plugin/lightwell-github/catalog.json"
)


def is_catalog(data: object) -> bool:
    """True if data has the shape scan_poms.py expects: repositories and remediations."""
    if not isinstance(data, dict):
        return False
    remediations = data.get("remediations")
    if not isinstance(remediations, list) or not remediations:
        return False
    keys = ("groupId", "artifactId", "fromVersion", "toVersion")
    return isinstance(data.get("repositories"), dict) and all(
        isinstance(r, dict) and all(r.get(k) for k in keys) for r in remediations
    )


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--catalog", required=True, help="Local catalog.json to replace")
    parser.add_argument("--url", default=os.environ.get("LIGHTWELL_CATALOG_URL") or DEFAULT_URL)
    args = parser.parse_args()

    try:
        with urllib.request.urlopen(args.url, timeout=30) as response:
            data = json.load(response)
    except (OSError, ValueError) as error:
        print(f"WARNING: could not pull the catalog from {args.url} ({error}); using the local copy.")
        return 0
    if not is_catalog(data):
        print(f"WARNING: {args.url} doesn't look like a catalog; using the local copy.")
        return 0

    with open(args.catalog, "w", encoding="utf-8") as handle:
        json.dump(data, handle, indent=2)
        handle.write("\n")
    builds = ", ".join(f"{r['artifactId']} {r['toVersion']}" for r in data["remediations"])
    print(f"Catalog pulled from {args.url}: {len(data['remediations'])} builds ({builds})")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
