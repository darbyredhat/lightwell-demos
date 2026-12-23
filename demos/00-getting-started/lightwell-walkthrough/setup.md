# Lightwell walkthrough setup (once per presenter)

No Lightwell credentials are needed; the scan and provenance check use the public demo feeds. The optional tier check in Part 1 goes through Artifactory, so it needs the JFrog variables from [Artifactory and Xray setup.md](../../01-artifact-repositories/artifactory-xray/setup.md).

1. Tools (see [docs/setup.md](../../../docs/setup.md) for versions):
   - `python3` (3.10 or later), for the plugin's scanner.
   - `cosign`, for provenance verification: `brew install cosign`.
   - `curl`.
2. A Red Hat login for `console.redhat.com` with access to the production Lightwell repositories. Open them once to check access:
   - `https://console.redhat.com/lightwell` (Lightwell home)
   - `https://console.redhat.com/lightwell/java-remediated`
   - `https://console.redhat.com/lightwell/java-validated`
3. Dry run, from the repo root:
   ```sh
   demos/00-getting-started/lightwell-walkthrough/preflight.sh
   python3 tools/lightwell-github-plugin/lightwell-github/scan_poms.py --root apps/payments-service --catalog tools/lightwell-github-plugin/lightwell-github/catalog.json --out-dir /tmp/lw-scan
   demos/00-getting-started/lightwell-walkthrough/verify-provenance.sh com/fasterxml/woodstox woodstox-core 6.0.3.rhlw-00001
   ```
   Expect all `OK`, `3 match(es)`, and both `PASS` lines. Then run the Reset command in [README.md](README.md).
4. Optional: a second monitor for the script, and VS Code for the Markdown preview of the scan report.
