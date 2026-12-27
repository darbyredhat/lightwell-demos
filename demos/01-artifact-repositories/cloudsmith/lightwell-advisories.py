#!/usr/bin/env python3
"""Exempt Lightwell builds from the parser firewall when they are Red Hat's and their CVEs are fixed.

Cloudsmith's scanner compares version numbers, so it flags a Lightwell build such as woodstox-core
6.0.3.rhlw-00001 with the upstream CVEs it fixes, and the firewall quarantines it. For each
Lightwell build in the repository, this script checks two things:

  1. The bytes are Red Hat's: cosign verifies Red Hat's signed SLSA provenance for the build (Red Hat
     PNC Provenance Signing Key 1, pnc-provenance-signing-key-1.pub), and the jar's SHA-256 in that
     provenance must equal the SHA-256 Cloudsmith stores for its copy.
  2. Red Hat says the CVEs are fixed: every vulnerability Cloudsmith reports on the build must be in
     Red Hat's Lightwell advisories (RHLW-..., OSV format) for that exact build.

  both pass   ->  tag the build lightwell-advisory and release it from quarantine
                  (the firewall's query skips that tag)
  either fails -> remove the tag; the firewall keeps blocking the build

It is the Cloudsmith counterpart of the Nexus demo's generate-vex.py. Cloudsmith's trial has no
policy as code, so the check runs here; rerun it whenever scans or advisories change.

Sources for the advisories:
  feed     (default) the public Lightwell demo OSV feed on packages.redhat.com
  osv.dev  the same advisories from api.osv.dev (ecosystem "Red Hat Lightwell:Maven")

Usage: python3 demos/01-artifact-repositories/cloudsmith/lightwell-advisories.py [--source osv.dev] [--dry-run]
Requires cosign, CLOUDSMITH_API_KEY and CLOUDSMITH_WORKSPACE (run cloudsmithenv). Prints no secrets.
For production, set LIGHTWELL_FEED=https://packages.redhat.com/lightwell/java/remediated and LW_USER / TOKEN.
"""

from __future__ import annotations

import argparse
import base64
import json
import os
import shutil
import subprocess
import sys
import tempfile
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

DEMO = Path(__file__).resolve().parent
REPO_ROOT = DEMO.parents[2]
sys.path.insert(0, str(REPO_ROOT / "tools" / "lightwell-github-plugin" / "lightwell-github"))
import osv_cves  # noqa: E402  (shared OSV helpers from the GitHub plugin)

API = "https://api.cloudsmith.io/v1"
OSV_DEV_URL = "https://api.osv.dev/v1/vulns/"
TAG = "lightwell-advisory"
FEED = os.environ.get("LIGHTWELL_FEED", "https://packages.redhat.com/lightwell/public-lightwell-demo/java/remediated")
KEY = DEMO / "pnc-provenance-signing-key-1.pub"


def cloudsmith(method: str, path: str, body: dict | None = None, query: dict | None = None):
    url = f"{API}/{path}" + ("?" + urllib.parse.urlencode(query) if query else "")
    request = urllib.request.Request(url, method=method, data=json.dumps(body).encode() if body is not None else None)
    request.add_header("X-Api-Key", os.environ["CLOUDSMITH_API_KEY"])
    request.add_header("Content-Type", "application/json")
    with urllib.request.urlopen(request, timeout=30) as response:
        raw = response.read()
    return json.loads(raw) if raw else None


def feed_get(url: str, out: Path) -> None:
    request = urllib.request.Request(url)
    if os.environ.get("LW_USER") and os.environ.get("TOKEN"):
        token = base64.b64encode(f"{os.environ['LW_USER']}:{os.environ['TOKEN']}".encode()).decode()
        request.add_header("Authorization", f"Basic {token}")
    with urllib.request.urlopen(request, timeout=60) as response:
        out.write_bytes(response.read())


def load_advisories(source: str) -> list[dict]:
    with tempfile.TemporaryDirectory() as cache:
        records = osv_cves.fetch_osv_records(osv_cves.DEFAULT_OSV_URL, cache_dir=Path(cache))
    if source == "osv.dev":
        records = [json.loads(osv_cves._http_get(OSV_DEV_URL + r["id"])) for r in records if r.get("id")]
    return records


def advisories_by_build(records: list[dict]) -> dict[tuple[str, str, str], tuple[set[str], list[str]]]:
    """(group, artifact, version) -> (upstream IDs fixed, RHLW advisory IDs)."""
    builds: dict[tuple[str, str, str], tuple[set[str], list[str]]] = {}
    for advisory in records:
        upstream = set(osv_cves.advisory_aliases(advisory))
        for affected in advisory.get("affected") or []:
            group, _, artifact = (affected.get("package") or {}).get("name", "").partition(":")
            for rng in affected.get("ranges") or []:
                for event in rng.get("events") or []:
                    if event.get("fixed"):
                        ids, sources = builds.setdefault((group, artifact, event["fixed"]), (set(), []))
                        ids.update(upstream)
                        sources.append(advisory["id"])
    return builds


def verify_provenance(group: str, artifact: str, version: str, cloudsmith_sha256: str) -> tuple[bool, str]:
    """Checks Red Hat's signed provenance for the build and that Cloudsmith's jar is the signed one."""
    name = f"{artifact}-{version}"
    base = f"{FEED}/{group.replace('.', '/')}/{artifact}/{version}/{name}"
    with tempfile.TemporaryDirectory() as work:
        jar, bundle = Path(work) / f"{name}.jar", Path(work) / f"{name}.provenance.sigstore.json"
        try:
            feed_get(f"{base}.jar", jar)
            feed_get(f"{base}.provenance.sigstore.json", bundle)
        except urllib.error.HTTPError as err:
            return False, f"provenance not available from the Lightwell feed ({err.code})"
        result = subprocess.run(
            ["cosign", "verify-blob-attestation", "--type", "https://slsa.dev/provenance/v1",
             "--key", str(KEY), "--bundle", str(bundle), str(jar)],
            capture_output=True, text=True)
        if result.returncode != 0:
            return False, "Red Hat's provenance signature did not verify: " + (result.stderr.strip().splitlines() or ["?"])[-1]
        statement = json.loads(base64.b64decode(json.loads(bundle.read_text())["dsseEnvelope"]["payload"]))
    signed = next((s["digest"].get("sha256") for s in statement.get("subject", []) if s.get("name") == f"{name}.jar"), None)
    if signed != cloudsmith_sha256:
        return False, f"Cloudsmith's jar ({cloudsmith_sha256[:12]}) isn't the one Red Hat signed ({(signed or '?')[:12]})"
    return True, f"signed by Red Hat (cosign verified); Cloudsmith's jar matches, sha256 {signed[:12]}"


def reported_ids(repo_path: str, slug: str) -> set[str] | None:
    """IDs Cloudsmith's latest scan reports for the package, or None if it hasn't been scanned."""
    scans = cloudsmith("GET", f"vulnerabilities/{repo_path}/{slug}/")
    if not scans:
        return None
    detail = cloudsmith("GET", f"vulnerabilities/{repo_path}/{slug}/{scans[0]['identifier']}/")
    return {r["vulnerability_id"] for scan in detail.get("scans") or [] for r in scan.get("results") or []}


def set_tag(repo_path: str, package: dict, tagged: bool, dry_run: bool) -> None:
    if dry_run:
        return
    if tagged:
        cloudsmith("POST", f"packages/{repo_path}/{package['slug_perm']}/tag/", {"action": "Remove", "tags": [TAG]})
        print(f"      removed tag {TAG}")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--source", choices=["feed", "osv.dev"], default="feed")
    parser.add_argument("--dry-run", action="store_true", help="report the decisions without tagging or releasing")
    args = parser.parse_args()
    for var in ("CLOUDSMITH_API_KEY", "CLOUDSMITH_WORKSPACE"):
        if not os.environ.get(var):
            print(f"Set {var} (run cloudsmithenv)", file=sys.stderr)
            return 2
    if not shutil.which("cosign"):
        print("cosign is required (brew install cosign)", file=sys.stderr)
        return 2
    repo_path = f"{os.environ['CLOUDSMITH_WORKSPACE']}/{os.environ.get('CLOUDSMITH_REPO', 'acmebank-java-repo')}"

    builds = advisories_by_build(load_advisories(args.source))
    print(f"Red Hat Lightwell advisories ({args.source}): {len(builds)} builds")
    checked = 0
    for (group, artifact, version), (fixed, sources) in sorted(builds.items()):
        packages = cloudsmith("GET", f"packages/{repo_path}/", query={"query": f"name:^{artifact}$ AND version:{version}"})
        package = next((p for p in packages or [] if p.get("version") == version), None)
        if package is None:
            continue
        checked += 1
        name = f"{artifact} {version}"
        tagged = TAG in {t for group_tags in (package.get("tags") or {}).values() for t in group_tags}
        reported = reported_ids(repo_path, package["slug_perm"])
        if reported is None:
            print(f"WAIT  {name}: not scanned yet; rerun in a minute")
            continue
        authentic, provenance = verify_provenance(group, artifact, version, package.get("checksum_sha256", ""))
        uncovered = sorted(reported - fixed)
        if not authentic:
            print(f"KEEP  {name}: {provenance}")
            set_tag(repo_path, package, tagged, args.dry_run)
            continue
        if uncovered:
            print(f"KEEP  {name}: Cloudsmith reports {', '.join(uncovered)}, not fixed per {', '.join(sorted(sources))}")
            print(f"      {provenance}")
            set_tag(repo_path, package, tagged, args.dry_run)
            continue
        covered = ", ".join(sorted(reported)) or "none reported"
        print(f"ALLOW {name}: Cloudsmith reports {covered}; all fixed per {', '.join(sorted(sources))}")
        print(f"      {provenance}")
        if args.dry_run:
            continue
        if not tagged:
            cloudsmith("POST", f"packages/{repo_path}/{package['slug_perm']}/tag/", {"action": "Add", "tags": [TAG]})
            print(f"      tagged {TAG}")
        if package.get("status_str") == "Quarantined":
            cloudsmith("POST", f"packages/{repo_path}/{package['slug_perm']}/quarantine/", {"release": True})
            print("      released from quarantine")
    if checked == 0:
        print("No Lightwell builds in the repository yet.")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except urllib.error.HTTPError as err:
        print(f"FAIL  Cloudsmith API {err.code}: {err.read()[:300]!r}", file=sys.stderr)
        raise SystemExit(1)
