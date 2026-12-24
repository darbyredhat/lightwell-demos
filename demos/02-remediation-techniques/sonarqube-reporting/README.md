# SonarQube reporting with Lightwell

**First time?** Do [setup.md](setup.md) once. Run every command from the repo root.

**Presenting on OpenShift?** Use [openshift/openshift.md](openshift/openshift.md) instead of Podman: an Ansible playbook sets it up, and the steps run as an OpenShift Pipeline.

- **Length:** about 13 minutes.
- **Audience:** AppSec leads and platform engineers who own the release gate.
- **Story:** Most Java teams already gate releases on SonarQube. SonarQube Community Build has no dependency scanning, so Trivy scans the app and its findings are imported into SonarQube: the quality gate fails. The app moves to Lightwell builds and the gate *still* fails, because scanners compare version numbers. Trivy scans again with Red Hat's Lightwell advisories as OpenVEX, SonarQube closes the issues as fixed, and the gate passes, with no Java code changes.
- **Credentials:** a SonarQube token you create on first start (`SONAR_TOKEN`). No Lightwell credentials (public demo feeds).
- **Runs on:** your laptop, in Podman: SonarQube Community Build 26.12 and Trivy 0.74.0. The app in [apps/payments-service](../../../apps/payments-service/) isn't edited; the steps work on copies in `~/.cache/lightwell-sonarqube`.
- **References:** SonarQube [external issues (Generic Issue Import)](https://docs.sonarsource.com/sonarqube-server/latest/analyzing-source-code/importing-external-issues/generic-issue-import-format/), [Trivy VEX support](https://trivy.dev/latest/docs/supply-chain/vex/), and the [Nexus + Trivy demo](../../01-artifact-repositories/nexus-trivy/README.md), which shares the VEX file.
- **Last verified:** 2026-12-24 (SonarQube 26.12.0.136340-community, sonar-maven-plugin 5.9.0.7382, Trivy 0.74.0): Trivy totals 83, 83, 79. Trivy's database changes daily, so the totals drift; the 4 issues in the gate don't.

| Part | Time | What the audience sees |
|---|---|---|
| 1. The setup | 2 min | The SonarQube project, the Lightwell gate and what it tracks, why Trivy feeds SonarQube |
| 2. Baseline: red gate | 3 min | Trivy finds the CVEs; 4 security issues on `pom.xml` in SonarQube, each naming its Lightwell build; gate failed |
| 3. Apply Lightwell builds | 1.5 min | Two version changes in the pom, no code changes |
| 4. Rescan: still red | 2 min | The Lightwell builds still fail the gate: scanners compare version numbers |
| 5. Rescan with OpenVEX: green gate | 3 min | One of Red Hat's VEX statements; the gate passes; the same issues closed as Fixed |
| 6. Wrap-up | 1.5 min | Recap slide; how it compares with the other remediation demos |

---

## Before the demo

- [ ] `SONAR_TOKEN` exported in the demo terminal (see [setup.md](setup.md)).
- [ ] The Nexus demo's container stopped (`podman stop lightwell-nexus`), or the Podman machine at 4 GB. Preflight checks this.
- [ ] SonarQube running, reset done, and preflight passes (all `OK`):
  ```sh
  demos/02-remediation-techniques/sonarqube-reporting/run-demo.sh start
  demos/02-remediation-techniques/sonarqube-reporting/reset.sh
  demos/02-remediation-techniques/sonarqube-reporting/preflight.sh
  ```
- [ ] Browser tabs open, signed in as admin:
  - `http://localhost:9000/dashboard?id=lightwell-payments-service`
  - `http://localhost:9000/quality_gates` (the Lightwell gate)
- [ ] Terminal font large enough to read from the back of the room.
- [ ] A rehearsal run the day before (`run-demo.sh all`), then reset. During it, take fallback screenshots: the dashboard after each analysis (Failed, still Failed, Passed), the CVE-2022-40152 issue open and then Fixed, and Activity. If SonarQube won't start at the venue, present from them.

---

## Part 1: The setup (2 min)

**Show:** the opening slide: open [slides/index.html](slides/index.html) in a browser and press F for full screen. Leave it up for about 30 seconds.

> "Your quality gate says no. Your fix keeps the same version number. Which one wins?"

**Show:** Quality Gates > **Lightwell**: one condition, security issues greater than 0 fails.

> "SonarQube Community Build checks your code, not your dependencies. So we let Trivy scan the dependencies and import its findings into SonarQube as external issues. Same gate, same dashboard."

Say what the gate tracks before anyone asks:

> "One thing up front: this gate tracks the libraries we're moving to Lightwell builds, woodstox-core and org.json. Trivy finds about 80 CVEs in this app; most are in libraries that have no Lightwell build on the public demo feed. You'll see the full totals on every run, and we'll come back to them at the end."

**Presenter notes:**
- The other findings are in spring, jackson, and snakeyaml. The run prints the full Trivy totals after each scan.
- SonarQube's own Java analysis flags one temp file in the app (`java:S5443`), excluded in the scanner arguments: `Files.createTempFile` creates owner-only files. See [setup.md](setup.md#why-these-settings).
- The gate also has SonarQube's default new-code conditions (no new issues, duplication). They don't affect this demo.

---

## Part 2: Baseline: red gate (3 min)

**Do:**

```sh
demos/02-remediation-techniques/sonarqube-reporting/run-demo.sh baseline
```

**While it runs** (about 30 seconds once the caches are warm):

> "This is the pipeline a team would already have: Maven builds, the SonarQube scanner analyzes. The only addition is a Trivy scan, and a small converter that turns its findings into SonarQube's import format."

Expected:

```
   baseline (Maven Central versions): 83 findings in total
== Converting the findings for SonarQube (libraries Lightwell remediates: org.json:json,com.fasterxml.woodstox:woodstox-core)
   4 issues for SonarQube (4 rules) in .../baseline/sonar-issues.json
== mvn sonar:sonar (project lightwell-payments-service, gate Lightwell)
   Quality gate FAILED: 4 security issues
```

**Show:** the dashboard tab (refresh): Quality Gate **Failed**. Click the Security issues count, then the CVE-2022-40152 issue:

| Issue | Library | Severity |
|---|---|---|
| CVE-2022-40152 | woodstox-core 6.0.3 | Medium |
| CVE-2022-45688 | org.json 20220320 | High |
| CVE-2023-5072 | org.json 20220320 | High |
| CVE-2026-59171 | org.json 20220320 | Medium |

> "Each issue sits on the line of `pom.xml` that sets the library's version, and it names the fix: *Lightwell build with the fix: 6.0.3.rhlw-00001*. The upstream fix is 6.4.0, a minor-version upgrade. The Lightwell build keeps 6.0.3."

Keep this issue's tab open: you come back to it in Part 5.

---

## Part 3: Apply Lightwell builds (1.5 min)

**Do:**

```sh
demos/02-remediation-techniques/sonarqube-reporting/run-demo.sh remediate
```

Expected:

```
-    <json.version>20220320</json.version>
-    <woodstox.version>6.0.3</woodstox.version>
+    <json.version>20220320.0.0.rhlw-00007</json.version>
+    <woodstox.version>6.0.3.rhlw-00001</woodstox.version>
   No Java code changed: only the versions in pom.xml.
```

> "Same versions, rebuilt by Red Hat with the security fixes backported. No upgrade to a new version, no code changes. So the gate should pass now. Let's check."

**Presenter notes:**
- The step uses the GitHub plugin demo's matching and pom editing (`scan_poms.py`, `apply_bumps.py`). In practice the change comes from any of the remediation demos: the GitHub plugin, Renovate, or OpenRewrite.

---

## Part 4: Rescan: still red (2 min)

**Do:**

```sh
demos/02-remediation-techniques/sonarqube-reporting/run-demo.sh rescan
```

Expected:

```
   remediated, without VEX: 83 findings in total
   4 issues for SonarQube (4 rules) in .../remediated/sonar-issues.json
   Quality gate FAILED: 4 security issues
   The Lightwell builds are still flagged: scanners compare version numbers, and 6.0.3.rhlw-00001
   sorts below the upstream fix 6.4.0. The fix is backported, so only VEX data can say it's fixed.
```

**Show:** the dashboard (refresh): still **Failed**, the same 4 issues.

> "Still red. The code is fixed, but the scanner only sees a version number, and 6.0.3-anything is below 6.4.0. This is the problem every backported fix has: a scanner can't know about it unless someone tells it."

---

## Part 5: Rescan with OpenVEX: green gate (3 min)

**Do:**

```sh
demos/02-remediation-techniques/sonarqube-reporting/run-demo.sh verify
```

The step first prints one of Red Hat's VEX statements. Pause on it while the scan runs:

```
== Red Hat's advisory as OpenVEX (.../vex/lightwell.openvex.json), one of its statements:
   vulnerability  CVE-2022-40152
   product        pkg:maven/com.fasterxml.woodstox/woodstox-core@6.0.3.rhlw-00001
   status         fixed
   advisory       RHLW-2026-403d1e66c95ef9bb
```

> "Red Hat publishes an advisory for every Lightwell build. As OpenVEX, it's machine-readable: this CVE, this exact build, fixed. Trivy reads it and stops reporting the CVE for that build."

Expected after that:

```
   remediated, with Lightwell OpenVEX: 79 findings in total
   0 issues for SonarQube (0 rules) in .../remediated/sonar-issues.json
   Quality gate PASSED: 0 security issues
   4 issues closed as Fixed: http://localhost:9000/project/issues?id=lightwell-payments-service&issueStatuses=FIXED
== Trivy findings in total: baseline 83, remediated without VEX 83, with VEX 79
```

**Show:**
1. The dashboard (refresh): Quality Gate **Passed**, 0 security issues.
2. The CVE-2022-40152 issue tab from Part 2 (refresh): status **Fixed**. Same issue, closed by SonarQube itself.
3. Activity: three analyses. SonarQube marks only gate changes: Failed on the first, nothing on the second (still failed), Passed on the third.

> "Same gate, same project, same issue, now closed. The gate passed because the dependencies are actually fixed, and the evidence came from Red Hat."

Close the loop on scope:

> "And the other 79 findings? They're in libraries with no Lightwell build on this demo feed. As builds become available, the same steps close them: the gate's scope grows with your rollout."

**Presenter notes:**
- *"Why not SonarQube's own dependency scanning?"* SonarQube Advanced Security (paid, Enterprise edition and up) has SCA. As of 2026-12, its docs describe exporting VEX, not importing third-party VEX, and say nothing about rebuilt versions like `.rhlw-`. Don't claim it can't recognize Lightwell builds; say it isn't documented, and that Trivy with OpenVEX works today with Community Build.

---

## Part 6: Wrap-up (1.5 min)

**Show:** the recap slide: press the right arrow in the slideshow (or open [slides/index.html#2](slides/index.html#2)).

> "Keep the quality gate your teams already trust. Lightwell builds fix the dependencies, and Red Hat's VEX data lets the gate see it."

If asked how this compares:

| | GitHub plugin | Dependabot | Renovate | OpenRewrite | SonarQube reporting (this one) |
|---|---|---|---|---|---|
| What it does | Proposes Lightwell builds | Flags the CVEs | Proposes Lightwell builds | Rewrites the pom | Reports the CVEs and gates on them |
| Recognizes Lightwell fixes | Yes, from Red Hat's advisories | No (alerts dismissed by hand) | n/a | n/a | Yes, with Red Hat's OpenVEX |

---

## Reset (before and after each run)

```sh
demos/02-remediation-techniques/sonarqube-reporting/reset.sh
```

It deletes the SonarQube project and creates it again with the Lightwell gate (an empty history), and removes the app copies and reports. It keeps the demo's Maven repository and the Trivy cache, so the next run is fast.

## Troubleshooting

| Symptom | Fix |
|---|---|
| `Export SONAR_TOKEN first` | Export the token from the start step; if it's lost, create one in SonarQube (My Account > Security) |
| `SonarQube didn't start` | `podman logs lightwell-sonarqube`. Usually memory: stop `lightwell-nexus` or give the Podman machine 4 GB (see [setup.md](setup.md)). At the venue with no time to fix it, present from the rehearsal screenshots |
| `The analysis failed; see .../sonar.log` | Read the log's `ERROR` lines. A 401 means the token is wrong or revoked |
| Gate passes at baseline | The project had earlier analyses or a different gate; run `reset.sh` and check preflight |
| Issue shows Closed but not Fixed in Part 5, or new issues appear in Part 4 | SonarQube didn't match the issues across analyses. Check that the converter's messages didn't change between baseline and rescan (`diff` the two `sonar-issues.json` files) |
| Gate still fails after verify | The VEX file doesn't cover the build on the feed (for example, a new `rhlw-` number); refresh it (see [setup.md](setup.md#why-these-settings)) |
| `No Lightwell matches` | The plugin catalog has no match for the app; check `tools/lightwell-github-plugin/lightwell-github/catalog.json` |
| Trivy `database download` errors | The first scan downloads Trivy's database from GitHub's container registry; check the network, then rerun |
