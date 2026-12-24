# Trivy scanning with Lightwell

**First time?** Do [setup.md](setup.md) once. Run every command from the repo root.

- **Length:** about 7 minutes, plus two optional extras (about 2 minutes).
- **Audience:** technical: security, platform, and developer teams that already scan with Trivy.
- **Story:** "My scanner still flags the Lightwell build." Trivy finds the CVEs and recommends upgrades, and one of its upgrades breaks the build. Lightwell builds fix the same CVEs in the versions the app runs. Trivy still flags them, because it compares version numbers, until it reads Red Hat's Lightwell advisories as OpenVEX. Then every finding in the Lightwell libraries clears, with an audit trail, and the same VEX clears nothing on the upstream versions. Trivy finds, Lightwell fixes, and Lightwell's VEX proves it.
- **Credentials:** the local Nexus admin login (`nexusenv`). No Lightwell credentials (public demo feeds).
- **Runs on:** your laptop, in Podman: Trivy 0.74.0, and Nexus Repository Community Edition from the [Nexus + Trivy demo](../../01-artifact-repositories/nexus-trivy/README.md), prepared off camera by `prep.sh`. The app in [apps/payments-service](../../../apps/payments-service/) isn't edited; the steps work on copies in `~/.cache/lightwell-trivy-scanning`.
- **References:** [Trivy VEX support](https://trivy.dev/latest/docs/supply-chain/vex/), [Trivy SBOM scanning](https://trivy.dev/latest/docs/target/sbom/), [OpenVEX](https://openvex.dev/), and Lightwell's advisories on [osv.dev](https://osv.dev/).
- **Last verified:** 2026-12-24 (Trivy 0.74.0, Nexus 3.99.2).

| Part | Time | What the audience sees |
|---|---|---|
| 1. Cold open | 0.5 min | The objection on the opening slide; Nexus already serves Lightwell builds |
| 2. Find | 1 min | Trivy's total, and 5 findings in woodstox-core, org.json, and json-path; its fix is an upgrade |
| 3. What an upgrade costs | 1 min | Trivy's fix for SnakeYAML (2.0) doesn't compile; Spring needs Spring 6 |
| 4. The Lightwell fix | 1.5 min | Lightwell builds in the pom; dependency tree, build green, app runs |
| 5. Still flagged | 0.5 min | The same 5 findings on the Lightwell builds |
| 6. Lightwell's VEX clears them | 2 min | osv.dev and the VEX side by side; 5 of 5 cleared; the suppressed list and the statement's notes |
| 7. The VEX can't hide real risk | 0.5 min | Upstream versions with the same VEX: nothing cleared. An ignore file hides them blindly |
| 8. Wrap-up | 0.5 min | Recap slide |
| Extra: SBOM | 1 min | CycloneDX SBOM plus the VEX: the same result |
| Extra: Coverage | 1 min | What's left, by library, and the libraries Lightwell's VEX covers |

**The numbers.** The stable result is **5 of 5**: every finding in the three libraries the demo moves to Lightwell builds clears with the VEX, and none clears on the upstream versions. Trivy's totals change with its database (daily), so the voiceover avoids them. On 2026-12-24: baseline 83, Lightwell copy 82 without VEX (json-path 2.8.0 brings a newer json-smart), 77 with VEX, upstream with VEX 83, ignore file 78, SBOM 77.

---

## Before the demo

- [ ] `nexusenv` run in the demo terminal (see [setup.md](setup.md)).
- [ ] Prepared the same day (Trivy's database), reset, and preflight passes (all `OK`):
  ```sh
  demos/03-scanning/trivy/prep.sh
  demos/03-scanning/trivy/reset.sh
  demos/03-scanning/trivy/preflight.sh
  ```
- [ ] Browser tabs open:
  - `http://localhost:8081/#browse/browse:acmebank_java_repo` (signed in as admin)
  - the osv.dev advisory preflight prints (`INFO  osv.dev tab: ...`), woodstox-core's Lightwell advisory
  - [slides/index.html](slides/index.html)
- [ ] Terminal: 120 columns or wider, large font, `clear` before each step. Arrange it side by side with the browser for Part 6.
- [ ] Optional: a rehearsal (`demo.sh all`, no pauses), then `reset.sh`.

`demo.sh` waits for Enter before each command, so you control the pace: read the command, press Enter, talk over the output. Add `--no-pause` to run a step straight through.

---

## Part 1: Cold open (0.5 min)

**Show:** the opening slide: open [slides/index.html](slides/index.html) and press F for full screen.

> "My scanner still flags the Lightwell build. We hear it from every security team. In the next few minutes: why it happens, and how Red Hat's own advisory data fixes it in Trivy."

**Show:** the Nexus tab, about 20 seconds: `acmebank_java_repo`, a group of the Lightwell feeds first, then Maven Central.

> "Maven already pulls through Nexus, set up for Lightwell, so Lightwell builds and everything else come from one place."

**Presenter notes:**
- For a video, you can cut to a 10-second clip of Part 5's output (the Lightwell builds still flagged) before the slide.
- The Nexus setup is its own demo ([Nexus + Trivy](../../01-artifact-repositories/nexus-trivy/README.md)); here `prep.sh` does it off camera.

---

## Part 2: Find (1 min)

**Do:**

```sh
demos/03-scanning/trivy/demo.sh baseline
```

Expected (totals vary):

```
Total: 83 findings
com.fasterxml.woodstox:woodstox-core  6.0.3     CVE-2022-40152  MEDIUM  fixed in 6.4.0, 5.4.0
com.jayway.jsonpath:json-path         2.7.0     CVE-2023-51074  MEDIUM  fixed in 2.9.0
org.json:json                         20220320  CVE-2022-45688  HIGH    fixed in 20230227
org.json:json                         20220320  CVE-2023-5072   HIGH    fixed in 20231013
org.json:json                         20220320  CVE-2026-59171  MEDIUM  fixed in 20260719
```

> "Over 80 findings. We'll follow three libraries. Trivy's advice is the last column: upgrade. Woodstox jumps 14 releases, org.json 12."

**Presenter notes:**
- `story.jq` (in the workspace) prints the total and the rows for the three libraries; the full report is `reports/baseline.json`.
- `trivy.yaml` in the workspace sets vulnerability scanning only and the offline scan, so the commands stay short.

---

## Part 3: What an upgrade costs (1 min)

**Do:**

```sh
demos/03-scanning/trivy/demo.sh upstream-fix
```

Expected:

```
org.yaml:snakeyaml	1.30	CVE-2022-1471	HIGH	fixed in 2.0
< <snakeyaml.version>1.30</snakeyaml.version>
> <snakeyaml.version>2.0</snakeyaml.version>
ConfigLoader.java:[21,30] no suitable constructor found for Constructor(...)
[ERROR] BUILD FAILURE
```

> "Take Trivy's advice for SnakeYAML, a HIGH: version 2.0. The build breaks: 2.0 removed an API this app calls. Now it's a code change, a review, a retest. Spring is the same story at a bigger scale: its 5.3 CVEs are fixed in Spring 6.2 and 7.0, which means Spring Boot 3 and the Jakarta namespace."

**Presenter notes:**
- SnakeYAML has no Lightwell build on the public demo feed; it's here to show what upgrades cost, which is what Lightwell's backports avoid. If asked, say so.
- Spring is a talking point only. Its Lightwell builds are on the demo feed, but they need Lightwell builds of `spring-jcl`, `spring-aop`, `spring-beans`, `spring-context`, and `spring-web` that the feed doesn't have yet (checked 2026-12-24).

---

## Part 4: The Lightwell fix (1.5 min)

**Do:**

```sh
demos/03-scanning/trivy/demo.sh lightwell
```

Expected:

```
> <json-path.version>2.8.0.rhlw-00001</json-path.version>
> <json.version>20220320.0.0.rhlw-00007</json.version>
> <woodstox.version>6.0.3.rhlw-00001</woodstox.version>
[INFO] +- org.json:json:jar:20220320.0.0.rhlw-00007:compile
[INFO] +- com.fasterxml.woodstox:woodstox-core:jar:6.0.3.rhlw-00001:compile
[INFO] \- com.jayway.jsonpath:json-path:jar:2.8.0.rhlw-00001:compile
[INFO] BUILD SUCCESS
{"status":"ok","service":"payments-service"}
{"status":"ok","receipt_len":61,"archive_len":61}
```

> "Red Hat rebuilds the versions you run with the fixes backported. Woodstox and org.json keep their versions; json-path moves one minor version to the nearest one Lightwell services. The tests pass, and the app runs. No code changes."

**Presenter notes:**
- The app starts on port 8080, or the next free port if 8080 is taken.

---

## Part 5: Still flagged (0.5 min)

**Do:**

```sh
demos/03-scanning/trivy/demo.sh rescan
```

Expected: the same 5 rows, now with the `.rhlw-` versions installed.

> "Here's the objection. Trivy compares version numbers, and 6.0.3.rhlw-00001 sorts below 6.4.0. It can't know the fix was backported. That takes advisory data."

---

## Part 6: Lightwell's VEX clears them (2 min)

**Show:** the browser and the terminal side by side, with the osv.dev advisory open: woodstox-core 6.0.3.rhlw-00001, CVE-2022-40152.

**Do:**

```sh
demos/03-scanning/trivy/demo.sh vex
```

Expected: the woodstox-core statement (status `fixed`, product `pkg:maven/com.fasterxml.woodstox/woodstox-core@6.0.3.rhlw-00001`, alias `RHLW-2026-...`, the ID on the osv.dev page), then:

```
Total: 77 (UNKNOWN: 0, LOW: 6, MEDIUM: 36, HIGH: 28, CRITICAL: 7)
Suppressed Vulnerabilities (Total: 5)
│ com.fasterxml.woodstox:woodstox-core │ CVE-2022-40152 │ MEDIUM   │ fixed  │ N/A       │ vex/lightwell.openvex.json │
│ com.jayway.jsonpath:json-path        │ CVE-2023-51074 │          │        │           │                            │
│ org.json:json                        │ CVE-2022-45688 │ HIGH     │        │           │                            │
│                                      │ CVE-2023-5072  │          │        │           │                            │
│                                      │ CVE-2026-59171 │ MEDIUM   │        │           │                            │
Fixed in the Red Hat Lightwell build 6.0.3.rhlw-00001 (advisory RHLW-2026-...: https://packages.redhat.com/...)
```

> "Same advisory ID on osv.dev and in the VEX statement. Lightwell's advisories, as OpenVEX, plug into Trivy today. Five of five cleared. The suppressed list is the audit trail: what was cleared, the status, the source. And the statement's notes name the Red Hat advisory behind it."

**Presenter notes:**
- How it works today: Red Hat publishes the advisories in OSV format. This repo converts them to OpenVEX ([generate-vex.py](../../01-artifact-repositories/nexus-trivy/vex/generate-vex.py)), and Trivy reads them with `--vex`. Trivy's database has no Lightwell data, and Lightwell isn't on Trivy's VEX Hub (`--vex repo`).
- The opportunity for Red Hat: publish Lightwell OpenVEX directly, or add Lightwell to Trivy's VEX Hub, so scanners pick it up with no conversion step.
- `Statement` shows `N/A` because Trivy fills it only from a `not_affected` justification; Lightwell's statements say `fixed`. That's why the step shows the notes.
- Blank cells in the table are merged cells: the value above applies. `--show-suppressed` is marked experimental in Trivy 0.74.

---

## Part 7: The VEX can't hide real risk (0.5 min)

**Do:**

```sh
demos/03-scanning/trivy/demo.sh precision
```

Expected: the baseline (upstream versions) with the same VEX: the same total as Part 2 and no suppressed section. Then the ignore file: 5 fewer on the same vulnerable baseline.

> "Same VEX on the upstream versions: nothing cleared, because each statement names the exact Lightwell build. An ignore file, which anyone can write, hides the same CVEs on the vulnerable versions, with no evidence."

---

## Part 8: Wrap-up (0.5 min)

**Show:** the recap slide (right arrow in the slideshow, or [slides/index.html#2](slides/index.html#2)).

> "Trivy finds, Lightwell fixes, and Lightwell's VEX proves it. The scanner your teams already use, with Red Hat's evidence."

If asked how this compares:

| | Nexus + Trivy demo | SonarQube reporting demo | Trivy scanning demo (this one) |
|---|---|---|---|
| Focus | Nexus as the Lightwell upstream | The quality gate | Trivy and Lightwell's advisories |
| Nexus | Set up on camera | Not used | Set up off camera (`prep.sh`) |
| Trivy features | Scan, `--vex` | Scan, `--vex`, import into SonarQube | Scan, `--vex`, `--show-suppressed`, ignore file contrast, SBOM |
| Upgrade cost | Not shown | Not shown | Trivy's SnakeYAML fix breaks the build |

---

## Extras (if time or questions allow)

**SBOM** (1 min):

```sh
demos/03-scanning/trivy/demo.sh sbom
```

Expected: the three Lightwell purls in the CycloneDX SBOM, then the same total as Part 6 and `Suppressed Vulnerabilities (Total: 5)`.

> "Supply-chain pipelines pass SBOMs around. Hand over the SBOM and Red Hat's VEX, and anyone gets the same result with their own Trivy."

**Coverage** (1 min):

```sh
demos/03-scanning/trivy/demo.sh coverage
```

Expected: the remaining findings grouped by library (Spring, Jackson, SnakeYAML, and others), then the six libraries the VEX covers.

> "What's left is in libraries this app can't move to Lightwell builds on the public demo feed yet. As Lightwell covers more, the same scan clears more."

---

## Recording script

Terminal: 120x32 or wider, large font, prompt `$`, `clear` before each step. Each command waits for Enter. For a clean take: `reset.sh`, then `preflight.sh`, then each step in turn. Rerun `prep.sh` on the recording day (it refreshes Trivy's database).

| Chapter | Time | Screen | Voiceover |
|---|---|---|---|
| 1. The objection | 0:00 | Opening slide, then the Nexus tab | "My scanner still flags the Lightwell build... Maven pulls through Nexus, set up for Lightwell." |
| 2. Find | 0:30 | `demo.sh baseline` | "Over 80 findings. We'll follow three libraries. Trivy's advice: upgrade." |
| 3. Upgrade cost | 1:30 | `demo.sh upstream-fix` | "Take Trivy's advice for SnakeYAML... the build breaks. Spring needs Spring 6." |
| 4. Lightwell fix | 2:30 | `demo.sh lightwell` | "Fixes backported into the versions you run. Tests pass, the app runs. No code changes." |
| 5. Still flagged | 4:00 | `demo.sh rescan` | "Version comparison can't see a backport. That takes advisory data." |
| 6. VEX | 4:30 | Side by side: osv.dev and `demo.sh vex` | "Lightwell's advisories, as OpenVEX, plug into Trivy today. Five of five cleared... the audit trail." |
| 7. Precision | 6:30 | `demo.sh precision` | "On the upstream versions, nothing cleared. An ignore file hides them blindly." |
| 8. Wrap-up | 7:00 | Recap slide | "Trivy finds, Lightwell fixes, and Lightwell's VEX proves it." |

Record the extras as separate chapters (SBOM, Coverage) after the wrap-up, or as a follow-up video.

---

## Reset (between takes)

```sh
demos/03-scanning/trivy/reset.sh
```

It stops the app if a step left it running and removes the reports and the SBOM. It keeps the app copies, the demo's Maven repository, and the Trivy cache, so the next take starts immediately.

## Troubleshooting

| Symptom | Fix |
|---|---|
| `Run nexusenv first` | Run `nexusenv` in the demo terminal (see [setup.md](setup.md)) |
| `Run prep.sh first` | The workspace is missing; run `prep.sh` |
| A step waits and nothing happens | It's waiting for Enter (pause mode); add `--no-pause` to run straight through |
| Totals differ from this page | Trivy's database changed (daily). The story holds as long as the VEX scan shows `Suppressed Vulnerabilities (Total: 5)` and the precision scan suppresses nothing |
| `upstream-fix` builds instead of failing | The workspace copy changed; rerun `prep.sh` (preflight checks SnakeYAML 2.0) |
| `BUILD FAILURE` in the `lightwell` step, or Maven download errors | Nexus is down or out of memory: `podman logs lightwell-nexus`, then `prep.sh` |
| More or fewer than 5 suppressed | The VEX file changed or the feed has a new `rhlw-` number; refresh it (see [setup.md](setup.md#why-these-settings)), then `prep.sh` |
| osv.dev check fails in preflight | osv.dev may lag the feed; show the advisory from the feed instead (the URL in the statement's notes) |
| Trivy `database` errors | The database is missing or old: run `prep.sh` online |
