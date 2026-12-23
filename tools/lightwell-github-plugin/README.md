# Lightwell GitHub plugin

A GitHub Actions workflow that scans an app repo for libraries with Lightwell builds and opens a pull request that switches them, listing the CVEs each build fixes (from Red Hat's Lightwell OSV advisories). Used by the [GitHub plugin demo](https://github.com/darbyredhat/lightwell-demos/tree/main/demos/02-remediation-techniques/github-plugin/) and, for its scanner, the [Lightwell walkthrough](https://github.com/darbyredhat/lightwell-demos/tree/main/demos/00-getting-started/lightwell-walkthrough/).

Originally written by Anurag Saran ([anurag-saran/lightwell-github-plugin-demo](https://github.com/anurag-saran/lightwell-github-plugin-demo)); see [CREDITS.md](https://github.com/darbyredhat/lightwell-demos/blob/main/CREDITS.md) for what changed.

## Contents

| Path | Role |
|---|---|
| `lightwell-github/catalog.json` | Lightwell builds the plugin proposes: `fromVersion` (what you run) to `toVersion` (the Lightwell build), plus the feeds |
| `lightwell-github/scan_poms.py` | Scans `pom.xml` files against the catalog; writes `matches.json` and `report.md` with CVEs and CVSS |
| `lightwell-github/osv_cves.py` | Fetches Lightwell OSV advisories and attaches the CVEs to each match |
| `lightwell-github/apply_bumps.py` | Writes the `toVersion` values into the poms (the pull request's change) |
| `lightwell-github/pull_catalog.py` | Replaces `catalog.json` with the latest one from lightwell-demos `main` at the start of each run (see the note below) |
| `lightwell-github/write_badge.py` | Writes the shields.io badge JSON |
| `lightwell-github/sync_catalog.py` | Rebuilds `catalog.json` from the Lightwell feeds (see the note below) |
| `.github/workflows/lightwell-remediate.yml` | The workflow: scan, badge, pull request on the target repo |
| `tests/` | Unit tests |

**One catalog for every plugin:** the workflow, the app's badge sync, and the [GitLab plugin](../lightwell-gitlab-plugin/) each run `pull_catalog.py` first, so they all use this repo's `catalog.json` on `main` (from `raw.githubusercontent.com`). To change the catalog, edit and push it here; the next run of any plugin picks it up. If the download fails, a run warns and uses the plugin's own copy. Set `LIGHTWELL_CATALOG_URL` to pull from elsewhere.

**Catalog note:** this copy lists only builds verified to resolve and build on the public demo feeds (3 entries; 2 are drop-ins for payments-service). Running `sync_catalog.py` regenerates it from the feeds and brings back entries that don't build there, such as httpclient `4.5.12` and spring-core `5.3.18`.

## Run the scanner locally

From the repo root:

```sh
python3 tools/lightwell-github-plugin/lightwell-github/scan_poms.py --root apps/payments-service --catalog tools/lightwell-github-plugin/lightwell-github/catalog.json --out-dir /tmp/lw-scan
```

Add `--no-osv` to skip the CVE lookup (no network).

## Tests

```sh
python3 -m unittest discover -s tools/lightwell-github-plugin/tests -v
```
