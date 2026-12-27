# Snyk with the Lightwell GitHub Plugin

**First time?** Do [setup.md](setup.md) once. Run every command from the repo root.

- **Length:** about 12 minutes.
- **Audience:** technical: security and developer teams that scan with Snyk.
- **Story:** "Snyk's fix is always an upgrade." Snyk flags the app's vulnerable libraries. Its own fix pull request for SnakeYAML is green to Snyk and breaks the build. The Lightwell plugin from the GitHub plugin demo opens a pull request that fixes Woodstox and org.json in the versions the app already runs; the build and Snyk's check pass, and a person merges. Snyk still flags the Lightwell builds, because it compares version numbers, so the person ignores each issue with Red Hat's advisory as the reason.
- **Credentials:** the GitHub plugin demo's `LIGHTWELL_REPO_TOKEN`, also granted on the Snyk demo repo. A Snyk account (Free works). No Lightwell credentials (public demo feeds).
- **Repos:**

| Repo | From | Role |
|---|---|---|
| `GITHUB_OWNER/lightwell-demo-plugin` | The GitHub plugin demo | The plugin: workflow **Lightwell Remediate** |
| `GITHUB_OWNER/lightwell-demo-payments-snyk` | [apps/payments-service](../../../apps/payments-service/), by `create-demo-repo.sh` | The app: workflow **Build**, imported in Snyk |

- **Last verified:** 2026-12-26 (Snyk Free; every step in a spike, see [setup.md](setup.md#verified-2026-12-26-snyk-free)).

| Part | Time | What the audience sees |
|---|---|---|
| 1. Detect | 2.5 min | The Snyk project: Woodstox and org.json, each with an upgrade as the fix |
| 2. What Snyk's fix costs | 1.5 min | Snyk's fix pull request for SnakeYAML 2.0: Snyk's check green, the build red |
| 3. Remediate | 3 min | The plugin opens a PR: same versions, Lightwell suffix, CVE table; build and Snyk's check green |
| 4. Merge | 1 min | Merge, then **Retest now** in Snyk |
| 5. Decide | 2.5 min | The 4 issues are still flagged; ignore them with Red Hat's advisory |
| 6. Wrap-up | 1.5 min | Recap slide |

**The numbers.** The stable result is **4 of 4**: Woodstox (1 Medium) and org.json (3 High), the libraries the plugin moves to Lightwell builds. Snyk's project total changes with its database (118 on 2026-12-26), so the voiceover avoids it.

---

## Before the demo

- [ ] `GITHUB_OWNER` set in the demo terminal (see the [GitHub plugin demo](../../02-remediation-techniques/github-plugin/README.md#before-the-demo)).
- [ ] Reset done, including the Snyk steps it prints (no ignored issues, **Retest now**), and preflight passes (all `OK`):
  ```sh
  demos/03-scanning/snyk/reset.sh "$GITHUB_OWNER"
  demos/03-scanning/snyk/preflight.sh "$GITHUB_OWNER"
  ```
- [ ] Browser tabs open:
  - Snyk: **Projects** > `lightwell-demo-payments-snyk` > `pom.xml`, Issues tab, search `woodstox`
  - `https://github.com/GITHUB_OWNER/lightwell-demo-plugin/actions`
  - `https://github.com/GITHUB_OWNER/lightwell-demo-payments-snyk/pulls`
  - [slides/index.html](slides/index.html)
- [ ] Optional dry run the day before (Actions > Lightwell Remediate > Run workflow > target the Snyk demo repo, dry_run checked): expect success, "Matches: 2", no PR.

---

## Part 1: Detect (2.5 min)

**Show:** the opening slide: open [slides/index.html](slides/index.html) and press F for full screen. Leave it up for about 30 seconds.

> "Many teams scan with Snyk. Let's see what it says about our app, and what Lightwell adds."

**Show:** the Snyk tab: the `pom.xml` project, search `woodstox`, then `org.json`.

| Issue | Dependency | Snyk's fix |
|---|---|---|
| Denial of Service (Medium, CVE-2022-40152) | woodstox-core 6.0.3 | upgrade to `6.4.0` |
| Denial of Service (High, CVE-2022-45688) | org.json 20220320 | upgrade to `20230227`, **MAJOR UPGRADE** |
| Allocation of Resources Without Limits (High, CVE-2023-5072) | org.json 20220320 | upgrade to `20231013`, **MAJOR UPGRADE** |
| Allocation of Resources Without Limits (High, CVE-2026-59171) | org.json 20220320 | upgrade to `20260719`, **MAJOR UPGRADE** |

> "Snyk resolved the pom and found the Woodstox CVE from the earlier demos, and three in org.json. Its advice every time: upgrade. For org.json, Snyk itself labels it a major upgrade."

**Presenter notes:**
- Expand an issue to show its CVE ID: Snyk lists issues under its own `SNYK-JAVA-...` IDs, and Red Hat's advisories name CVEs.
- The project has other issues (Spring, Jackson, SnakeYAML): libraries without a Lightwell build on the public demo feed. Keep the search on, and if asked, say production Lightwell covers more.
- json-path 2.7.0 has 2 issues; Lightwell services it only at 2.8.0, so the plugin doesn't apply it here. If asked, see the Trivy demo, which moves it.
- CVSS differs by source: Woodstox is 5.3 in Snyk's data and 6.5 in Red Hat's.

---

## Part 2: What Snyk's fix costs (1.5 min)

**Do:** search `snakeyaml`. Its **Upgrade to 1.31** button fixes 4 issues; the Arbitrary Code Execution issue (CVE-2022-1471) needs **2.0, MAJOR UPGRADE**. Open the **▼** next to the button > **Upgrade to 2.0** > **Open Fix PR**.

**Show:** the pull request on GitHub (`[Snyk] Security upgrade org.yaml:snakeyaml from 1.30 to 2.0`), then its Checks after about a minute:

```
security/snyk (darbyredhat)   pass
mvn verify                    fail   ConfigLoader.java:[21,30] no suitable constructor found for Constructor(...)
```

> "Snyk's own check is green: the vulnerability is gone. The build is red: SnakeYAML 2.0 removed an API this app calls. Now it's a code change, a review, a retest. That's the real cost of an upgrade."

**Do:** close the pull request.

**Presenter note:** SnakeYAML has no Lightwell build on the public demo feed; it's here to show what upgrades cost, which is what Lightwell's backports avoid. If asked, say so.

---

## Part 3: Remediate (3 min)

**Do:** plugin repo > Actions > **Lightwell Remediate** > **Run workflow** > target `GITHUB_OWNER/lightwell-demo-payments-snyk`, dry_run **unchecked** > Run.

> "This is the plugin from the GitHub plugin demo, pointed at this repo. It knows which Lightwell builds exist and what each one fixes."

**Show:** the run (about 1 minute), then the PR on the app repo (label `lightwell`, branch `lightwell/remediations`).

| Dependency | From | To | CVEs fixed |
|---|---|---|---|
| org.json | 20220320 | 20220320.0.0.rhlw-00007 | CVE-2022-45688, CVE-2023-5072, CVE-2026-59171 (7.5 High) |
| woodstox-core | 6.0.3 | 6.0.3.rhlw-00001 | CVE-2022-40152 (6.5 Medium) |

> "The same four CVEs Snyk flagged, fixed in the versions the app already runs. Two lines in the pom, no upgrade."

**Show:** Files changed (two lines), then Checks: **mvn verify** and **security/snyk** both green.

> "The build and tests pass on the Lightwell versions, and Snyk's check passes too."

**Presenter note:** be precise if asked: Snyk's check fails only on *new* issues. It's green because the Lightwell PR adds none, not because Snyk sees the fix. Part 5 shows that.

---

## Part 4: Merge (1 min)

**Do:** merge the PR. In Snyk, open the `pom.xml` project > **Retest now** (about 30 seconds).

> "After the merge, Snyk tests what's on main now."

---

## Part 5: Decide (2.5 min)

**Show:** search `woodstox`: `woodstox-core@6.0.3.rhlw-00001`, still 1 issue, "Upgrading to 6.4.0 fixes 1 issue". Then `org.json`: `json@20220320.0.0.rhlw-00007`, still 3 issues.

> "Snyk sees the Lightwell versions, and still flags all four. Its data says the fix is 6.4.0, and it judges by version number. It doesn't know Red Hat backported the fix. For org.json it would even send us to a major upgrade that fixes one issue, on a build that already has all three fixes."

**Do:** on the Woodstox issue: **⋯** > **Ignore**. Ignore type **Not vulnerable**, expiration **Does not expire**, and this reason:

```text
Lightwell build 6.0.3.rhlw-00001 backports the fix for CVE-2022-40152 (Red Hat advisory RHLW-2026-403d1e66c95ef9bb).
```

> "The decision is on the record: this issue, this Lightwell build, and Red Hat's advisory as the evidence."

For the three org.json issues, use this reason (or mention that you'd do the same):

```text
Lightwell build 20220320.0.0.rhlw-00007 backports the fix for this CVE (Red Hat advisory RHLW-2026-d89997f37c9b5a5d).
```

> "One caution. Snyk records an ignore per issue, not per version. If someone later went back to 6.0.3, this ignore would hide a real risk. That's why the reason names the exact build, and why scanners should read Red Hat's advisory data directly, as the Trivy demo shows with VEX."

**Presenter notes:**
- Verified 2026-12-26: an ignore made on the Lightwell build still hid the issue after `main` went back to 6.0.3 and a retest.
- Snyk has no way to import Lightwell's advisories today. The opportunity for Red Hat: Lightwell data in Snyk's vulnerability database, so these issues close on their own.

---

## Part 6: Wrap-up (1.5 min)

**Show:** the recap slide (right arrow in the slideshow, or [slides/index.html#2](slides/index.html#2)).

> "Keep the scanner you have. Snyk finds the problems; its upgrade can break the build. Lightwell fixes them in the versions you run, and each decision is on the record with Red Hat's evidence."

---

## Questions to expect

**"Why not just take Snyk's upgrade?"** Take it when it's small and its PR builds. Use the Lightwell build when the fix only exists in a new major version, when the app is frozen or regulated, or when the CVE must close now. Be straight about this demo: Woodstox 6.0.3 to 6.4.0 is a minor jump that would likely work; SnakeYAML 2.0 and org.json's major upgrades are where upgrades cost.

**"Can Snyk open the Lightwell PR itself?"** No: Snyk's fix PRs move to upstream fix versions. The Lightwell plugin opens the PR, and Snyk's check gates it like any other.

**"Can the ignore be limited to the Lightwell build?"** Not in Snyk's ignore dialog: there's no version or path choice. See the caution in Part 5.

---

## Recording script

Browser at 1920x1080. Close Snyk's banners (the attention bar, "Did you know") before recording. For a clean take: `reset.sh` with its Snyk steps, then `preflight.sh`.

| Chapter | Time | Screen | Voiceover |
|---|---|---|---|
| 1. Detect | 0:00 | Opening slide, then the Snyk project (woodstox, org.json) | "Snyk found the Woodstox CVE and three in org.json. Its advice: upgrade, a major upgrade for org.json." |
| 2. Upgrade cost | 2:30 | Snyk fix PR for SnakeYAML 2.0, then its Checks | "Snyk's check is green. The build is red." |
| 3. Remediate | 4:00 | Plugin run, the PR, Files changed, Checks | "Same versions, fixes backported. Build and Snyk's check green." |
| 4. Merge | 7:00 | Merge, Retest now | "Snyk tests what's on main now." |
| 5. Decide | 8:00 | Still flagged; Ignore dialog with the reason | "Still flagged by version number... on the record with Red Hat's advisory. One caution: per issue, not per version." |
| 6. Wrap-up | 10:30 | Recap slide | "Snyk finds, Lightwell fixes, each decision on the record." |

---

## Reset (before and after each run)

```sh
demos/03-scanning/snyk/reset.sh "$GITHUB_OWNER"
```

It closes open PRs (the Lightwell PR and Snyk's fix PR), deletes their branches, and moves `main` back to the `demo-start` tag. Then do the Snyk steps it prints: unignore the demo's issues (Filters > Status: Ignored), and **Retest now**. Snyk's Free plan has no API, so these steps stay manual.

## Troubleshooting

| Symptom | Fix |
|---|---|
| Woodstox missing from the Snyk issues at the start | An ignore from the last run is still active; unignore it (Filters > Status: Ignored), then **Retest now** |
| Snyk still shows `.rhlw` versions after the reset | Click **Retest now** in the `pom.xml` project |
| No `security/snyk` check on the PRs | Preflight `FAIL Snyk webhook`: reimport the repo in Snyk (setup.md step 2), and check project Settings > GitHub integration: pull request checks on |
| Plugin run fails with 403 or 404 on the app | The token can't reach the Snyk demo repo; see [setup.md](setup.md) step 3 |
| Target missing from the plugin's Run workflow list | The plugin repo's `lightwell-remediate.yml` predates the Snyk demo; see [setup.md](setup.md) step 3 |
| No PR, "No Lightwell remediations available" | `main` already has the Lightwell versions; run `reset.sh` |
| Snyk's fix PR for SnakeYAML builds green | The app copy changed; recreate the repo (setup.md, "Updating the demo repo") |
| Preflight `FAIL Lightwell advisories` | The public OSV feed changed; check the advisory IDs and update the ignore reasons in Part 5 |
