# Dependabot Alerts with the Lightwell GitHub Plugin

**First time?** Do [setup.md](setup.md) once. Run every command from the repo root.

- **Length:** about 12 minutes.
- **Audience:** technical.
- **Story:** Dependabot flags the app's vulnerable libraries and recommends upgrades. The Lightwell plugin from the GitHub plugin demo opens a pull request that fixes the same CVEs in the versions the app already runs. CI passes and a person merges. Dependabot still flags the Lightwell builds, because GitHub compares version numbers, so the person dismisses each alert with Red Hat's advisory as the evidence.
- **Credentials:** The GitHub plugin demo's `LIGHTWELL_REPO_TOKEN`, also granted on the Dependabot demo repo. No Lightwell credentials (public demo feeds).
- **Repos:**

| Repo | From | Role |
|---|---|---|
| `GITHUB_OWNER/lightwell-demo-plugin` | The GitHub plugin demo | The plugin: workflow **Lightwell Remediate** |
| `GITHUB_OWNER/lightwell-demo-payments-dependabot` | [apps/payments-service](../../../apps/payments-service/), by `create-demo-repo.sh` | The app: workflows **Build** and **Dependency submission**, Dependabot alerts on |

- **Last verified:** 2026-12-22.

| Part | Time | What the audience sees |
|---|---|---|
| 1. Detect | 3 min | Dependabot alerts: woodstox and org.json, each with an upgrade as the fix |
| 2. Remediate | 4 min | The plugin opens a PR: same versions, Lightwell suffix, CVE table, CI green |
| 3. Merge | 1 min | Merge; the dependency graph shows the Lightwell versions |
| 4. Decide | 2 min | The alerts are still open; dismiss them with Red Hat's advisory |
| 5. Wrap-up | 2 min | Recap slide |

**Why not Dependabot version updates?** Dependabot only proposes versions with the same suffix as the current one, so it never moves `6.0.3` to `6.0.3.rhlw-00001`, or `rhlw-00001` to `rhlw-00002`. No setting changes this (`suffix_compatible?` in dependabot-core's `maven/shared/shared_version_finder.rb`). That's why the plugin opens the PR.

---

## Before the demo

- [ ] `GITHUB_OWNER` set in the demo terminal (see the [GitHub plugin demo](../github-plugin/README.md#before-the-demo)).
- [ ] Reset done and preflight passes (all `OK`). Reset at least 5 minutes ahead, so the alerts and the dependency graph have caught up:
  ```sh
  demos/02-remediation-techniques/dependabot/reset.sh "$GITHUB_OWNER"
  demos/02-remediation-techniques/dependabot/preflight.sh "$GITHUB_OWNER"
  ```
- [ ] Browser tabs open:
  - `https://github.com/GITHUB_OWNER/lightwell-demo-payments-dependabot/security/dependabot?q=is%3Aopen+package%3Acom.fasterxml.woodstox%3Awoodstox-core`
  - `https://github.com/GITHUB_OWNER/lightwell-demo-plugin/actions`
  - `https://github.com/GITHUB_OWNER/lightwell-demo-payments-dependabot/pulls`
- [ ] Optional dry run the day before (Actions > Lightwell Remediate > Run workflow > target the Dependabot demo repo, dry_run checked): expect success, "Matches: 2", no PR.

---

## Part 1: Detect (3 min)

**Show:** the opening slide: open [slides/index.html](slides/index.html) in a browser and press F for full screen. Leave it up for about 30 seconds.

> "Most teams already have a scanner. On GitHub that's Dependabot. Let's see what it says about our app, and what Lightwell adds."

**Show:** Security > Dependabot, filtered to woodstox-core (the first tab). Open the alert.

| Alert | Dependency | GitHub's fix |
|---|---|---|
| CVE-2022-40152 (Medium) | woodstox-core 6.0.3 | upgrade to `6.4.0` |
| CVE-2022-45688 (High) | org.json 20220320 | upgrade to `20230227` |
| CVE-2023-5072 (High) | org.json 20220320 | upgrade to `20231013` |
| CVE-2026-59171 (Medium) | org.json 20220320 | upgrade to `20260719` |

> "Dependabot found the Woodstox CVE from the earlier demos, and three in org.json. Its advice every time is the same: upgrade. A new version, new testing, maybe breaking changes."

**Presenter notes:**
- Change the filter to `package:org.json:json` to show the org.json alerts. The repo has other alerts (Spring, Jackson): libraries without a Lightwell build on the public demo feed. Keep the filter on, and if asked, say production Lightwell covers more.
- CVE-2026-59171 is Medium in GitHub's data and High (7.5) in Red Hat's: each scores it in its own data.
- The alerts work because of the **Dependency submission** workflow; GitHub's own pom parsing doesn't resolve this pom's `${...}` version properties.

---

## Part 2: Remediate (4 min)

**Do:** plugin repo > Actions > **Lightwell Remediate** > **Run workflow** > target `GITHUB_OWNER/lightwell-demo-payments-dependabot`, dry_run **unchecked** > Run.

> "This is the plugin from the GitHub plugin demo, pointed at this repo. It knows which Lightwell builds exist and what each one fixes."

**Show:** the run (about 1 minute), then the PR on the app repo (label `lightwell`, branch `lightwell/remediations`).

| Dependency | From | To | CVEs fixed |
|---|---|---|---|
| org.json | 20220320 | 20220320.0.0.rhlw-00007 | CVE-2022-45688 (7.5 High), CVE-2023-5072 (7.5 High), CVE-2026-59171 (7.5 High) |
| woodstox-core | 6.0.3 | 6.0.3.rhlw-00001 | CVE-2022-40152 (6.5 Medium) |

> "The same four CVEs Dependabot flagged, fixed in the versions the app already runs. Two lines in the pom, no upgrade."

**Show:** Files changed (two lines), then Checks: **Build / mvn verify** passing.

> "The app's CI builds and tests the Lightwell versions. Green means they work for this app."

---

## Part 3: Merge (1 min)

**Do:** merge the PR.

**Show:** Actions > **Dependency submission** running on `main` (about 1 minute).

> "After the merge, the app tells GitHub exactly which versions it now uses."

---

## Part 4: Decide (2 min)

**Show:** the woodstox alert again (refresh the first tab). It's still **open**.

> "The dependency graph shows `6.0.3.rhlw-00001`, but the alert is still open. GitHub's data says the fix is 6.4.0, and it judges by version number. It doesn't know Red Hat backported the fix."

**Do:** **Dismiss alert** > **Inaccurate**, with this comment:

```text
Lightwell build 6.0.3.rhlw-00001 backports the fix for CVE-2022-40152 (Red Hat advisory RHLW-2026-403d1e66c95ef9bb).
```

> "The decision is on the record: this alert, this Lightwell build, and Red Hat's advisory as the evidence. Any scanner that judges by version number needs this one-time record for a backported fix."

For the three org.json alerts, use this comment (or mention that you'd do the same):

```text
Lightwell build 20220320.0.0.rhlw-00007 backports the fix for this CVE (Red Hat advisory RHLW-2026-d89997f37c9b5a5d).
```

**Presenter note:** the alert only closes on its own if you upgrade to GitHub's fix version. Dismissing is the documented way to record that a different fix applies.

---

## Part 5: Wrap-up (2 min)

**Show:** the recap slide: press the right arrow in the slideshow (or open [slides/index.html#2](slides/index.html#2)).

> "Keep the scanner you have. Dependabot finds the problems; Lightwell fixes them in the versions you run, without an upgrade; and each decision is on the record with Red Hat's evidence."

---

## Questions to expect

**"When should a team take Dependabot's upgrade, and when the Lightwell build?"**

> "If the upgrade is small and its PR passes CI, take it. If it's big, risky or blocked, the Lightwell build fixes the CVE in the version you run, and you upgrade on your own schedule."

| Take the upgrade when | Use the Lightwell build when |
|---|---|
| It's a patch or minor jump and the PR passes CI | The fix only exists in a new major version (for example Spring 5 to 6: Java 17 and `javax` to `jakarta`) |
| The app is actively developed and moves to new versions anyway | The app is in maintenance, or in a frozen or regulated release where every change needs retesting |
| There's no Lightwell build for the library | A framework pins the library as a transitive dependency |
| | The CVE must be closed now and the upgrade planned for later |

**Presenter note:** be straight about this demo's examples. Woodstox 6.0.3 to 6.4.0 is a minor jump that would likely work; org.json 20220320 to 20260719 spans four years of releases. The case for Lightwell is strongest when the upgrade is a migration.

---

## Reset (before and after each run)

```sh
demos/02-remediation-techniques/dependabot/reset.sh "$GITHUB_OWNER"
```

It closes open PRs and deletes their branch, moves `main` back to the `demo-start` tag, reopens the alerts dismissed as "Inaccurate", and reruns dependency submission. Wait about 1 minute after the submission finishes before running preflight.

## Troubleshooting

| Symptom | Fix |
|---|---|
| No Dependabot alerts | Check that **Dependency submission** succeeded on `main`, then wait a few minutes. Settings > Advanced Security: Dependabot alerts must be on |
| Preflight `FAIL dependency graph shows woodstox-core 6.0.3` | The graph still shows the Lightwell build from the last run. Wait for the submission started by `reset.sh` to finish, then run preflight again |
| Preflight `FAIL Dependabot alert ... open (dismissed)` | Run `reset.sh` again; the alert list can lag a few seconds behind changes |
| Plugin run fails with 403 or 404 on the app | The token can't reach the Dependabot demo repo; see [setup.md](setup.md) step 2 |
| Target missing from the plugin's Run workflow list | The plugin repo's `lightwell-remediate.yml` predates the Dependabot demo; update it from [tools/lightwell-github-plugin](../../../tools/lightwell-github-plugin/) |
| No PR, "No Lightwell remediations available" | `main` already has the Lightwell versions; run `reset.sh` |
| Build check fails on the PR | A Lightwell build doesn't resolve on the public feed; check the catalog |
