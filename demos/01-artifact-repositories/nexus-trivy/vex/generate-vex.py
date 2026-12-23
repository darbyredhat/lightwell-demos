#!/usr/bin/env python3
"""Write an OpenVEX document from Red Hat Lightwell's OSV advisories, for Trivy's --vex.

Each Lightwell advisory (RHLW-...) names a Lightwell build, for example woodstox-core
6.0.3.rhlw-00001, and the upstream CVE and GHSA IDs it fixes. Scanners compare version numbers,
so they still flag the build (6.0.3.rhlw-00001 sorts below the upstream fix 6.4.0). This script
turns each advisory into OpenVEX statements with status "fixed" for that exact build, which Trivy
uses to drop those findings.

Sources:
  feed     (default) the public Lightwell demo OSV feed on packages.redhat.com
  osv.dev  the same advisories from api.osv.dev (ecosystem "Red Hat Lightwell:Maven")

The output keeps its timestamp when the statements haven't changed, so reruns don't create diffs.

Usage: python3 demos/01-artifact-repositories/nexus-trivy/vex/generate-vex.py [--source osv.dev] [--out FILE]
"""

from __future__ import annotations

import argparse
import hashlib
import json
import sys
import tempfile
from datetime import datetime, timezone
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[4]
sys.path.insert(0, str(REPO_ROOT / "tools" / "lightwell-github-plugin" / "lightwell-github"))
import osv_cves  # noqa: E402  (shared OSV helpers from the GitHub plugin)

OSV_DEV_URL = "https://api.osv.dev/v1/vulns/"
DEFAULT_OUT = Path(__file__).resolve().parent / "lightwell.openvex.json"


def load_advisories(source: str) -> list[dict]:
    """Lightwell advisories, always fetched fresh (a temporary cache, not the plugin's)."""
    with tempfile.TemporaryDirectory() as cache:
        records = osv_cves.fetch_osv_records(osv_cves.DEFAULT_OSV_URL, cache_dir=Path(cache))
    if source == "osv.dev":
        records = [json.loads(osv_cves._http_get(OSV_DEV_URL + r["id"])) for r in records if r.get("id")]
    return sorted(records, key=lambda r: r.get("id", ""))


def purl_for(affected: dict, version: str) -> str:
    package = affected.get("package") or {}
    base = package.get("purl") or "pkg:maven/" + package.get("name", "").replace(":", "/", 1)
    return f"{base.split('@', 1)[0]}@{version}"


def statements_for(advisory: dict, source: str) -> list[dict]:
    rhlw_id = advisory["id"]
    upstream = sorted(set(osv_cves.advisory_aliases(advisory)))
    url = (OSV_DEV_URL + rhlw_id) if source == "osv.dev" else f"{osv_cves.DEFAULT_OSV_URL}/{rhlw_id}.json"
    statements = []
    for affected in advisory.get("affected") or []:
        fixed_versions = sorted({ev["fixed"] for rng in affected.get("ranges") or [] for ev in rng.get("events") or [] if ev.get("fixed")})
        for version in fixed_versions:
            purl = purl_for(affected, version)
            # One statement per upstream ID, because a scanner may report either the CVE or the GHSA.
            for vuln_id in upstream:
                statements.append({
                    "vulnerability": {"name": vuln_id, "aliases": [a for a in upstream if a != vuln_id] + [rhlw_id]},
                    "products": [{"@id": purl, "identifiers": {"purl": purl}}],
                    "status": "fixed",
                    "status_notes": f"Fixed in the Red Hat Lightwell build {version} (advisory {rhlw_id}: {url}).",
                })
    return statements


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--source", choices=["feed", "osv.dev"], default="feed")
    parser.add_argument("--out", type=Path, default=DEFAULT_OUT)
    args = parser.parse_args()

    advisories = load_advisories(args.source)
    if not advisories:
        print("No Lightwell advisories found; leaving the VEX file unchanged.", file=sys.stderr)
        return 1
    statements = [s for a in advisories for s in statements_for(a, args.source)]
    digest = hashlib.sha256(json.dumps(statements, sort_keys=True).encode()).hexdigest()[:16]

    timestamp = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    if args.out.is_file():
        previous = json.loads(args.out.read_text(encoding="utf-8"))
        if previous.get("statements") == statements:
            timestamp = previous.get("timestamp", timestamp)
    document = {
        "@context": "https://openvex.dev/ns/v0.2.0",
        "@id": f"urn:lightwell-demos:vex:{digest}",
        "author": "lightwell-demos generate-vex.py, from Red Hat Lightwell OSV advisories",
        "role": "Document Creator",
        "timestamp": timestamp,
        "version": 1,
        "tooling": f"generate-vex.py (source: {args.source})",
        "statements": statements,
    }
    args.out.write_text(json.dumps(document, indent=2) + "\n", encoding="utf-8")
    builds = sorted({s["products"][0]["@id"] for s in statements})
    print(f"Wrote {args.out.name}: {len(statements)} statements from {len(advisories)} advisories ({args.source})")
    for purl in builds:
        ids = sorted({s["vulnerability"]["name"] for s in statements if s["products"][0]["@id"] == purl})
        print(f"  {purl}: {', '.join(ids)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
