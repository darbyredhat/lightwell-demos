#!/usr/bin/env python3
"""Writes the Lightwell Transform skill's catalog.json from this repo's shared catalog.

The skill reads the Lightwell console's catalog format:
    {"offerings": [{"name": ..., "components": [{"g": ..., "a": ..., "v": ...}]}]}
This repo's shared catalog (tools/lightwell-github-plugin/lightwell-github/catalog.json) lists the
builds on the public Lightwell demo feeds. Each build goes into the offering for each of its tiers
(remediated, validated).

Usage: demos/02-remediation-techniques/github-copilot/generate-catalog.py OUTPUT_PATH
"""
import json
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[3]
SOURCE = REPO_ROOT / "tools/lightwell-github-plugin/lightwell-github/catalog.json"
OFFERING_PREFIX = "public-lightwell-demo/java/"


def build_offerings(remediations):
    offerings = {}
    for entry in remediations:
        component = {"g": entry["groupId"], "a": entry["artifactId"], "v": entry["toVersion"]}
        for tier in entry["tier"].split("+"):
            offerings.setdefault(OFFERING_PREFIX + tier, []).append(component)
    return [{"name": name, "components": components} for name, components in sorted(offerings.items())]


def main():
    if len(sys.argv) != 2:
        sys.exit(f"Usage: {sys.argv[0]} OUTPUT_PATH")
    output = Path(sys.argv[1]).expanduser()
    remediations = json.loads(SOURCE.read_text(encoding="utf-8"))["remediations"]
    catalog = {"offerings": build_offerings(remediations)}
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(catalog, indent=2) + "\n", encoding="utf-8")
    count = sum(len(o["components"]) for o in catalog["offerings"])
    print(f"OK    wrote {output} ({count} components in {len(catalog['offerings'])} offerings)")


if __name__ == "__main__":
    main()
