# Sonatype Nexus Repository and Trivy

**First time?** Do [setup.md](setup.md) once. Run every command from the repo root.

**Presenting on OpenShift?** Use [openshift/openshift.md](openshift/openshift.md) instead of Podman: an Ansible playbook sets it up, and the steps run as an OpenShift Pipeline.

- **Length:** about 15 minutes.
- **Audience:** technical.
- **Story:** Trivy finds the CVEs in an app's libraries. Lightwell plugs into Nexus Repository as a trusted upstream, so the fix is a version change and the build resolves the Lightwell builds through the company repository. Trivy still flags them, because it compares version numbers; Lightwell's advisories, turned into an OpenVEX file, tell Trivy they're fixed. The same story as the Artifactory and Xray demo, for teams on Nexus and Trivy.
- **Credentials:** your local Nexus login only (`NEXUS_URL`, `NEXUS_USER`, `NEXUS_PASSWORD`, loaded with `nexusenv`). No Lightwell credentials (public demo feeds) and no SaaS accounts.
- **Runs locally in Podman:** Nexus Repository Community Edition at `http://localhost:8081`, and Trivy from the pinned image `docker.io/aquasec/trivy:0.74.0`.
- **App:** [apps/payments-service](../../../apps/payments-service/), built with [settings.xml](settings.xml), whose Maven mirror sends every download through `acmebank_java_repo`. [run-demo.sh](run-demo.sh) works on copies of the app; the files in `apps/` never change.
- **Last verified:** 2026-12-23, Nexus 3.99.2, Trivy 0.74.0.

| Part | Time | What the audience sees |
|---|---|---|
| 1. Lightwell as a trusted upstream | 3 min | Proxies, groups, and their order in Nexus |
| 2. Baseline scan | 3 min | Trivy: 78 findings, including Woodstox and org.json |
| 3. Remediate through Nexus | 3 min | Two version changes; the build resolves the Lightwell builds through Nexus and passes |
| 4. Verify with OpenVEX | 4 min | Trivy still flags the Lightwell builds; with Lightwell's VEX file, those 4 CVEs are gone |
| 5. Wrap-up | 2 min | Recap slide |

```
payments-service ──mvn──> Nexus acmebank_java_repo ──> lightwell-java (remediated, validated) ──> packages.redhat.com
                                                   └─> maven-central
Trivy fs (offline) ──reads──> the Maven repository Nexus filled  +  --vex vex/lightwell.openvex.json
                                                                       ^ generate-vex.py <── Lightwell OSV advisories (RHLW-...)
```

---

## Before the demo

- [ ] Repo on the latest known-good tag: `git fetch --tags && git checkout $(git tag -l 'demo-*' | tail -1)`.
- [ ] Nexus variables loaded in the demo terminal: `nexusenv` (set up once in [setup.md](setup.md)).
- [ ] Nexus running and its repositories checked (starts the Podman machine and the container if they're stopped; about 30 seconds):
  ```sh
  demos/01-artifact-repositories/nexus-trivy/run-demo.sh start
  ```
- [ ] Preflight passes (all `OK`):
  ```sh
  demos/01-artifact-repositories/nexus-trivy/preflight.sh
  ```
- [ ] A rehearsal run done today, so the Maven repository and Trivy's database are warm: `run-demo.sh all` (about 90 seconds).
- [ ] Browser signed in to `http://localhost:8081` as `admin`, with tabs open:
  - Settings (gear icon) > Repository > Repositories
  - Browse > `lightwell-java-remediated`
- [ ] [vex/lightwell.openvex.json](vex/lightwell.openvex.json) open in VS Code.

---

## Part 1: Lightwell as a trusted upstream (3 min)

**Show:** the opening slide: open [slides/index.html](slides/index.html) in a browser and press F for full screen. Leave it up for about 30 seconds.

> "In the Lightwell walkthrough, we found Woodstox 6.0.3 and its Lightwell fix. Many teams run Sonatype Nexus as their company repository and Trivy as their scanner. How does the fix reach every developer, and what does the scanner make of it?"

**Show:** Settings > Repository > Repositories.

> "Lightwell plugs into Nexus as proxy repositories. Developers don't change anything."

| Repository | Type | Points to |
|---|---|---|
| `lightwell-java-remediated` | Proxy | `https://packages.redhat.com/lightwell/public-lightwell-demo/java/remediated/` |
| `lightwell-java-validated` | Proxy | `https://packages.redhat.com/lightwell/public-lightwell-demo/java/validated/` |
| `maven-central` | Proxy (Nexus default) | `https://repo1.maven.org/maven2/` |
| `lightwell-java` | Group | remediated, then validated |
| `acmebank_java_repo` | Group (the company repository) | `lightwell-java`, then `maven-central` |

**Show:** open `lightwell-java-remediated`: **Remote Storage** (the feed URL) and **HTTP Authentication** (empty). Then `acmebank_java_repo` > **Member Repositories**, in order.

> "These are the public demo feeds, so no credentials; in production, the Lightwell service account goes on the proxy, once. Nexus checks Lightwell first and falls back to Maven Central, so ordinary dependencies still resolve."

**Presenter notes:**
- This Nexus runs on the laptop. In production it's the company's existing Nexus; the setup is the same two proxies and two groups. The scripts ([start-nexus.sh](start-nexus.sh), [setup-repos.sh](setup-repos.sh)) set it up; [Manual setup](#manual-setup-without-the-scripts) below shows the same steps by hand.
- [settings.xml](settings.xml) has one `<mirror>` (`mirrorOf *`) to `.../repository/acmebank_java_repo`, with the login from `NEXUS_*` variables. The app's pom doesn't change.

---

## Part 2: Baseline scan (3 min)

**Do (terminal):**

```sh
demos/01-artifact-repositories/nexus-trivy/run-demo.sh baseline
```

It resolves the app's libraries through Nexus into a demo Maven repository, then runs Trivy on the app:

```sh
podman run --rm -v "$(pwd):/work:Z" docker.io/aquasec/trivy:0.74.0 fs /work
```

(the script adds `--offline-scan --scanners vuln` and mounts the Maven repository Nexus filled, so Trivy reads poms from there instead of Maven Central).

Expected:

```
baseline (Maven Central versions): 78 findings in total; 4 in the libraries Lightwell covers:
  com.fasterxml.woodstox:woodstox-core   6.0.3      CVE-2022-40152   MEDIUM   fixed upstream in 6.4.0, 5.4.0
  org.json:json                          20220320   CVE-2022-45688   HIGH     fixed upstream in 20230227
  org.json:json                          20220320   CVE-2023-5072    HIGH     fixed upstream in 20231013
  org.json:json                          20220320   CVE-2026-59171   MEDIUM   fixed upstream in 20260719
```

> "Trivy finds 78 known CVEs in this app's libraries. Its advice for Woodstox is to upgrade to 6.4.0: a new version, with whatever else changed. Lightwell has a build of the version we already run."

**Presenter note:** the full Trivy table is in `~/.cache/lightwell-nexus-trivy/baseline/trivy.txt`.

---

## Part 3: Remediate through Nexus (3 min)

**Do:**

```sh
demos/01-artifact-repositories/nexus-trivy/run-demo.sh remediate
```

Expected:

```
-    <json.version>20220320</json.version>
-    <woodstox.version>6.0.3</woodstox.version>
+    <json.version>20220320.0.0.rhlw-00007</json.version>
+    <woodstox.version>6.0.3.rhlw-00001</woodstox.version>
== Building and testing it through Nexus (mvn verify)
   Build passed. The Lightwell jars came from Nexus:
```

> "Two lines: same versions, Lightwell suffix. Maven asks the company repository, Nexus finds them in the Lightwell proxy, and the app's tests pass."

**Show:** Browse > `lightwell-java-remediated` > `com/fasterxml/woodstox/woodstox-core/6.0.3.rhlw-00001/`: the JAR, with its `.cyclonedx.json` (SBOM), `.provenance.sigstore.json` (build provenance), and `.asc` signatures.

**Presenter note:** the version changes come from the same catalog and scripts as the GitHub plugin demo (`scan_poms.py`, `apply_bumps.py`), applied to a copy of the app.

---

## Part 4: Verify with OpenVEX (4 min)

**Do:**

```sh
demos/01-artifact-repositories/nexus-trivy/run-demo.sh verify
```

**Show:** the first scan, without VEX: still 78 findings, now on `6.0.3.rhlw-00001` and `20220320.0.0.rhlw-00007`.

> "Trivy still flags the Lightwell builds. Scanners compare version numbers: 6.0.3.rhlw-00001 sorts below the upstream fix, 6.4.0. Red Hat backported the fix into 6.0.3, and a version number can't say that. That takes VEX data."

**Show:** [vex/lightwell.openvex.json](vex/lightwell.openvex.json). One statement:

```json
{
  "vulnerability": { "name": "CVE-2022-40152", "aliases": ["GHSA-3f7h-mf4q-vrm4", "RHLW-2026-403d1e66c95ef9bb"] },
  "products": [{ "@id": "pkg:maven/com.fasterxml.woodstox/woodstox-core@6.0.3.rhlw-00001" }],
  "status": "fixed"
}
```

> "Red Hat publishes a Lightwell advisory for each build, in OSV format: this build fixes these upstream CVEs. A small script turns those advisories into OpenVEX, the standard format scanners read: CVE-2022-40152 is fixed in exactly this build."

**Show:** the second scan, with `--vex`:

```sh
podman run --rm -v "$(pwd):/work:Z" docker.io/aquasec/trivy:0.74.0 fs --vex /work/lightwell.openvex.json /work
```

Expected: `74 findings in total; 0 in the libraries Lightwell covers.`, then `Findings: baseline 78, remediated without VEX 78, with VEX 74`.

> "With Lightwell's VEX data, Trivy drops the four CVEs the Lightwell builds fix, and nothing else. The other 74 are real, and the report is accurate again."

**Presenter notes:**
- The advisories come from the public Lightwell OSV feed (`packages.redhat.com/api/pulp-content/public-lightwell-demo/osv/java/remediated/`, ecosystem `Red Hat Lightwell:Maven`). osv.dev serves the same `RHLW-` records: `vex/generate-vex.py --source osv.dev`. To regenerate the file before the scan: `run-demo.sh verify --fresh-vex`.
- Status `fixed` is what Trivy (and other OpenVEX readers) filter on, together with `not_affected`. Each statement names one exact build by its package URL, so a later `.rhlw-` build needs its own advisory and statement.
- To show what VEX suppressed, add `--show-suppressed` to the Trivy command; the table then lists them separately with the statement's status.

---

## Part 5: Wrap-up (2 min)

**Show:** the recap slide: press the right arrow in the slideshow (or open [slides/index.html#2](slides/index.html#2)).

> "Nexus serves the Lightwell builds with credentials in one place, a version change picks up the fix, and Lightwell's advisories keep the scanner honest. Artifactory and Xray or Nexus and Trivy, the story is the same."

---

## Manual setup (without the scripts)

The scripts pin the image, keep the admin password in the Keychain, and create the repositories through the REST API. By hand, the same steps are:

```sh
podman run -d -p 8081:8081 --name nexus docker.io/sonatype/nexus3:latest
podman logs -f nexus                                # wait for "Started Sonatype Nexus", then Ctrl+C
podman exec nexus cat /nexus-data/admin.password    # first sign-in password for admin
```

1. Open `http://localhost:8081`, sign in as `admin` with that password, and finish the setup wizard (new password, accept the Community Edition EULA).
2. Settings > Repository > Repositories > **Create repository** > `maven2 (proxy)`: name `lightwell-java-remediated`, remote storage `https://packages.redhat.com/lightwell/public-lightwell-demo/java/remediated/`, version policy **Release**. Repeat for `lightwell-java-validated` (`.../java/validated/`).
3. **Create repository** > `maven2 (group)`: name `lightwell-java`, members remediated, then validated.
4. Nest it in the Maven group the builds use: open `maven-public` (or create `acmebank_java_repo`) and put `lightwell-java` first in **Member repositories**, above `maven-central`.
5. Point Maven at the group with a mirror like [settings.xml](settings.xml).

`:Z` relabels the mounted folder for SELinux on RHEL and Fedora. On macOS and Windows, leave it off (`-v "$(pwd):/work"`); `run-demo.sh` adds it only on Linux. On the Red Hat network or VPN, `packages.redhat.com` resolves to private addresses, which Nexus's SSRF protection blocks; `setup-repos.sh` allows that one domain.

---

## Reset (after each run)

Nothing to reset: `run-demo.sh` works on copies of the app in `~/.cache/lightwell-nexus-trivy`, and each step starts from a fresh copy. Leave Nexus running between runs. To start again from the top, clear the terminal (**Cmd+K**) and set the browser tabs back to Repositories and Browse.

To stop Nexus after the session: `podman stop lightwell-nexus`. To remove everything, see Teardown in [setup.md](setup.md).

## Troubleshooting

| Symptom | Fix |
|---|---|
| `Run nexusenv first` | Nexus variables not set in this terminal: run `nexusenv` |
| Preflight `FAIL Nexus running` | `run-demo.sh start` |
| Preflight `FAIL Community Edition EULA accepted`, or downloads return 403 | Sign in at `http://localhost:8081` and accept the EULA in the setup wizard (see [setup.md](setup.md)) |
| Preflight `FAIL Trivy vulnerability database cached` | Run `run-demo.sh baseline` once while online; the database lives in the Podman volume `lightwell-trivy-cache` |
| Trivy fails with `429 Too Many Requests` from Maven Central | Maven Central rate-limits repeated pom downloads. Use `run-demo.sh`: it fills the Maven repository through Nexus and scans with `--offline-scan` |
| `Error: ... relabel ... operation not supported` | `:Z` used on macOS or Windows; leave it off there |
| With VEX, Woodstox or org.json still listed | The VEX file doesn't name that exact build. Run `vex/generate-vex.py` and check that the build's package URL (for example `pkg:maven/org.json/json@20220320.0.0.rhlw-00007`) is in it |
| `remediate` build fails resolving a `.rhlw-` version | The Lightwell proxies or groups are missing: rerun `setup-repos.sh`, then preflight |
