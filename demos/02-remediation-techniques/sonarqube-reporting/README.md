# SonarQube reporting with Lightwell

**First time?** Do [setup.md](setup.md) once. Run every command from the repo root.

**Presenting on OpenShift?** Use [openshift/openshift.md](openshift/openshift.md) instead of Podman: an Ansible playbook sets it up, and the steps run as an OpenShift Pipeline.

- **Length:** about 12 minutes.
- **Audience:** technical.
- **Story:** Most Java teams already gate releases on SonarQube. SonarQube Community Build has no dependency scanning, so Trivy scans the app and its findings are imported into SonarQube: the quality gate fails. The app moves to Lightwell builds, Trivy scans again with Red Hat's Lightwell advisories as OpenVEX, and the gate passes, with no Java code changes.
- **Credentials:** a SonarQube token you create on first start (`SONAR_TOKEN`). No Lightwell credentials (public demo feeds).
- **Runs on:** your laptop, in Podman: SonarQube Community Build 26.12 and Trivy 0.74.0. The app in [apps/payments-service](../../../apps/payments-service/) isn't edited; the steps work on copies in `~/.cache/lightwell-sonarqube`.
- **References:** SonarQube [external issues (Generic Issue Import)](https://docs.sonarsource.com/sonarqube-server/latest/analyzing-source-code/importing-external-issues/generic-issue-import-format/), [Trivy VEX support](https://trivy.dev/latest/docs/supply-chain/vex/), and the [Nexus + Trivy demo](../../01-artifact-repositories/nexus-trivy/README.md), which shares the VEX file.
- **Last verified:** 2026-12-23 (SonarQube 26.12.0.136340-community, sonar-maven-plugin 5.9.0.7382, Trivy 0.74.0).

| Part | Time | What the audience sees |
|---|---|---|
| 1. The setup | 2 min | The SonarQube project, the Lightwell gate, why Trivy feeds SonarQube |
| 2. Baseline: red gate | 3 min | Trivy finds the CVEs; 4 security issues on `pom.xml` in SonarQube; gate failed |
| 3. Apply Lightwell builds | 2 min | Two version changes in the pom, no code changes |
| 4. Rescan with OpenVEX: green gate | 3 min | Trivy still flags the builds without VEX; with VEX they clear; gate passed |
| 5. Wrap-up | 2 min | Recap slide; how it compares with the other remediation demos |

---

## Before the demo

- [ ] `SONAR_TOKEN` exported in the demo terminal (see [setup.md](setup.md)).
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
- [ ] Optional: a rehearsal run the day before (`run-demo.sh all`), then reset.

---

## Part 1: The setup (2 min)

**Show:** the opening slide: open [slides/index.html](slides/index.html) in a browser and press F for full screen. Leave it up for about 30 seconds.

> "Your teams already have a quality gate. The question is whether it can see vulnerable dependencies, and whether it recognizes a fix that keeps the same version."

**Show:** Quality Gates > **Lightwell**: one condition, security issues greater than 0 fails.

> "SonarQube Community Build checks your code, not your dependencies. So we let Trivy scan the dependencies and import its findings into SonarQube as external issues. Same gate, same dashboard."

**Presenter notes:**
- The gate tracks the libraries Lightwell remediates in this demo, woodstox-core and org.json. Trivy finds 78 CVEs in total; the other 74 are in libraries with no Lightwell build on the public demo feed (spring, jackson, snakeyaml). Say so if asked; the run prints the totals.
- SonarQube's own Java analysis flags one temp file in the app (`java:S5443`), excluded in the scanner arguments: `Files.createTempFile` creates owner-only files. See [setup.md](setup.md#why-these-settings).
- The gate also has SonarQube's default new-code conditions (no new issues, duplication). They don't affect this demo.

---

## Part 2: Baseline: red gate (3 min)

**Do:**

```sh
demos/02-remediation-techniques/sonarqube-reporting/run-demo.sh baseline
```

Expected (about 30 seconds once the caches are warm):

```
   baseline (Maven Central versions): 78 findings in total
== Converting the findings for SonarQube (libraries Lightwell remediates: org.json:json,com.fasterxml.woodstox:woodstox-core)
   4 issues for SonarQube (4 rules) in .../baseline/sonar-issues.json
== mvn sonar:sonar (project lightwell-payments-service, gate Lightwell)
   Quality gate FAILED: 4 security issues
```

> "Trivy scanned the dependencies, a small converter turned the findings into SonarQube's import format, and the normal Maven scanner sent them in."

**Show:** the dashboard tab (refresh): Quality Gate **Failed**. Click the Security issues count, then one issue:

| Issue | Library | Severity |
|---|---|---|
| CVE-2022-40152 | woodstox-core 6.0.3 | Medium |
| CVE-2022-45688 | org.json 20220320 | High |
| CVE-2023-5072 | org.json 20220320 | High |
| CVE-2026-59171 | org.json 20220320 | Medium |

> "Each issue sits on the line of `pom.xml` that sets the library's version, so a developer sees exactly what to change."

---

## Part 3: Apply Lightwell builds (2 min)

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

> "Same versions, rebuilt by Red Hat with the security fixes backported. No upgrade to a new major version, no code changes."

**Presenter notes:**
- The step uses the GitHub plugin demo's matching and pom editing (`scan_poms.py`, `apply_bumps.py`). In practice the change comes from any of the remediation demos: the GitHub plugin, Renovate, or OpenRewrite.

---

## Part 4: Rescan with OpenVEX: green gate (3 min)

**Do:**

```sh
demos/02-remediation-techniques/sonarqube-reporting/run-demo.sh verify
```

Expected:

```
   remediated, without VEX: 78 findings in total
   Without VEX, SonarQube would still get 4 issues in the libraries Lightwell remediated.
   The Lightwell builds are still flagged: scanners compare version numbers, ...
   remediated, with Lightwell OpenVEX: 74 findings in total
   0 issues for SonarQube (0 rules) in .../remediated/sonar-issues.json
   Quality gate PASSED: 0 security issues
== Trivy findings in total: baseline 78, remediated without VEX 78, with VEX 74
```

> "Without VEX, the scanner still sees version 6.0.3 and flags it: it can't know the fix was backported. Red Hat publishes advisories for every Lightwell build, and as OpenVEX they tell Trivy these CVEs are fixed in these exact builds."

**Show:** the dashboard (refresh): Quality Gate **Passed**, 0 security issues. Then Activity: the two analyses, Failed then Passed.

> "Same gate, same project. The gate passed because the dependencies are actually fixed, and the evidence came from Red Hat."

---

## Part 5: Wrap-up (2 min)

**Show:** the recap slide: press the right arrow in the slideshow (or open [slides/index.html#2](slides/index.html#2)).

> "Keep the quality gate your teams already trust. Lightwell builds fix the dependencies, and Red Hat's VEX data lets the gate see it."

If asked how this compares:

| | GitHub plugin demo | Dependabot demo | Renovate demo | OpenRewrite demo | SonarQube reporting demo (this one) |
|---|---|---|---|---|---|
| What it does | Proposes Lightwell builds | Flags the CVEs | Proposes Lightwell builds | Rewrites the pom to Lightwell builds | Reports the CVEs and gates on them |
| Recognizes Lightwell fixes | Yes, from Red Hat's advisories | No (alerts dismissed by hand) | n/a | n/a | Yes, with Red Hat's OpenVEX |
| Where it runs | GitHub Actions | GitHub | GitHub Actions | GitHub Actions | Your SonarQube and CI |
| Custom code | The plugin | None | None: a preset | None: a recipe | A small converter (Trivy to SonarQube) |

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
| `SonarQube didn't start` | `podman logs lightwell-sonarqube`. Usually memory: give the Podman machine 4 GB (see [setup.md](setup.md)) |
| `The analysis failed; see .../sonar.log` | Read the log's `ERROR` lines. A 401 means the token is wrong or revoked |
| Gate passes at baseline | The project had earlier analyses or a different gate; run `reset.sh` and check preflight |
| Gate still fails after verify | The VEX file doesn't cover the build on the feed (for example, a new `rhlw-` number); refresh it (see [setup.md](setup.md#why-these-settings)) |
| `No Lightwell matches` | The plugin catalog has no match for the app; check `tools/lightwell-github-plugin/lightwell-github/catalog.json` |
| Trivy `database download` errors | The first scan downloads Trivy's database from GitHub's container registry; check the network, then rerun |
