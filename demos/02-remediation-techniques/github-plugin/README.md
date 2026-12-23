# CI/CD Integration with the Lightwell GitHub Plugin

**First time?** Do [setup.md](setup.md) once. Run every command from the repo root.

- **Length:** about 15 minutes.
- **Audience:** technical.
- **Story:** A GitHub Actions workflow scans an app for libraries Lightwell covers and opens a pull request that switches them to Lightwell builds, with the CVEs each one fixes. The app's CI builds and tests the Lightwell versions; a developer reviews and merges.
- **Credentials:** a GitHub fine-grained token, stored as a repository secret. No Lightwell credentials (public demo feeds).
- **Repos** (created once by `create-demo-repos.sh` from this repo's folders):

| Repo | From | Role |
|---|---|---|
| `GITHUB_OWNER/lightwell-demo-plugin` | [tools/lightwell-github-plugin](../../../tools/lightwell-github-plugin/) | The plugin: workflow **Lightwell Remediate**, scanner, catalog |
| `GITHUB_OWNER/lightwell-demo-payments-service` | [apps/payments-service](../../../apps/payments-service/) | The target app: workflows **Build** and **Lightwell badge sync** |

- **Last verified:** 2026-11-11.

| Part | Time | What the audience sees |
|---|---|---|
| 1. The setup | 3 min | Plugin repo, target app, one secret |
| 2. Run the plugin | 4 min | Actions run: scan, CVE report, PR opened |
| 3. The pull request | 5 min | CVE table, 2-line pom diff, CI builds the Lightwell versions and passes |
| 4. Merge, badge optional | 1-2 min | Merge; optionally, badge sync updates the count |
| 5. Wrap-up | 1 min | Business value |

---

## Before the demo

- [ ] GitHub user set in the demo terminal. The commands use `$GITHUB_OWNER`, and `GITHUB_OWNER` in links and repo names below means the same user.
  ```sh
  echo "GITHUB_OWNER=${GITHUB_OWNER:-<not set>}"   # check the current value
  export GITHUB_OWNER=<your-github-user>           # set it for this terminal
  ```
- [ ] Reset done and preflight passes (all `OK`):
  ```sh
  demos/02-remediation-techniques/github-plugin/reset.sh "$GITHUB_OWNER"
  demos/02-remediation-techniques/github-plugin/preflight.sh "$GITHUB_OWNER"
  ```
- [ ] Optional, if you'll show the badge in Part 4: badge on the app's home page shows **2 available** (hard refresh, **Cmd+Shift+R**, about 1 minute after the reset).
- [ ] Reset at least 1 hour before presenting, so the app's home page doesn't show the yellow "lightwell/badge had recent pushes" banner (see Part 4).
- [ ] Browser tabs open:
  - `https://github.com/GITHUB_OWNER/lightwell-demo-plugin/actions`
  - `https://github.com/GITHUB_OWNER/lightwell-demo-payments-service` (README with the badge)
  - `https://github.com/GITHUB_OWNER/lightwell-demo-payments-service/pulls`
- [ ] Optional dry run the day before (Actions > Lightwell Remediate > Run workflow > dry_run checked): expect success, "Matches: 2", no PR.

---

## Part 1: The setup (3 min)

**Show:** the opening slide: open [slides/index.html](slides/index.html) in a browser and press F for full screen. Leave it up for about 30 seconds: the three questions this demo answers, and the Woodstox thread.

> "In the Artifactory and Xray demo, a developer changed one line by hand to pick up the Woodstox fix. Now let's have a workflow find every fix for the app and propose them as a pull request."

**Show:** the plugin repo: `.github/workflows/lightwell-remediate.yml`.

> "The plugin is a GitHub Actions workflow in its own repo. It holds a catalog of Lightwell builds and a scanner. It opens pull requests from there; nothing in the app's code changes to make that work."

**Show:** `lightwell-github/catalog.json`: the `repositories` section (the two public Lightwell feeds), then the Woodstox entry in `remediations`:

```json
{
  "groupId": "com.fasterxml.woodstox",
  "artifactId": "woodstox-core",
  "fromVersion": "6.0.3",
  "toVersion": "6.0.3.rhlw-00001",
  "tier": "remediated",
  "summary": "Lightwell remediated rebuild of woodstox-core 6.0.3"
}
```

> "The catalog is the plugin's list of Lightwell builds: if your app uses this version, here's the Lightwell build to switch to. The scanner matches it against your poms."

**How the plugin uses it:**

| Step | What happens |
|---|---|
| Scan | `scan_poms.py` compares each dependency in the app's `pom.xml` files with the catalog |
| Exact match (library and `fromVersion`) | Proposes `toVersion`, and looks up the CVEs that build fixes in Red Hat's Lightwell OSV data (the PR's CVE and CVSS table) |
| Library matches, other version | Reported as "serviced at a different version", informational only, not in the pom diff or the badge count. For payments-service: json-path 2.7.0 (Lightwell has 2.8.0) |
| Apply | `apply_bumps.py` writes the `toVersion` values into the pom; that becomes the PR |

**Presenter note:** the catalog has 3 entries; 2 are exact matches for payments-service (org.json, woodstox-core). It lists only builds verified to build on the public feed; httpclient 4.5.12 and spring-core 5.3.18 were removed because their Lightwell builds are missing dependencies there, and json-path 2.7.0 because Red Hat removed its Lightwell build from the public feed (November 2026). jackson-databind, commons-io, logback-classic and commons-fileupload were removed in December 2026 for the same reason.

**Show:** Settings > Secrets and variables > Actions: `LIGHTWELL_REPO_TOKEN`.

> "One secret: a fine-grained token that can push a branch and open pull requests on the target app. That's the only access it needs."

**Show:** the app repo: `pom.xml` properties (spring-core 5.3.18, jackson 2.13.4, commons-io 2.11.0, json-path 2.7.0, woodstox 6.0.3, ...).

> "A normal Maven app: no Lightwell code in the application. The one Lightwell piece is an optional workflow, `lightwell-badge-sync.yml`, that refreshes the README badge when the pom changes."

**Presenter note:** `lightwell-badge-sync.yml` checks out the plugin repo, reruns the scan on `main`, and publishes `lightwell-badge.json` on the `lightwell/badge` branch. It's optional: remediation PRs work without it, and the app's CI (`build.yml`) is plain Maven.

---

## Part 2: Run the plugin (4 min)

**Do:** plugin repo > Actions > **Lightwell Remediate** > **Run workflow** > target `GITHUB_OWNER/lightwell-demo-payments-service`, dry_run **unchecked** > Run.

> "In production this runs on a schedule across all your apps. Here we start it by hand."

**Show:** the run (about 1 minute): Select target repos > Remediate. Open the job summary.

Expected: "Available library updates: 2", the Lightwell report (bumps with CVEs and CVSS), and "Opened or updated on GITHUB_OWNER/lightwell-demo-payments-service: <PR URL>".

---

## Part 3: The pull request (5 min)

**Show:** the PR on the app repo (label `lightwell`, branch `lightwell/remediations`). Open it from the job summary link or the app's **Pull requests** tab.

> "The plugin opened a normal pull request. It lists every bump with the CVEs it fixes, straight from Red Hat's Lightwell advisories."

| Dependency | From | To | CVEs fixed |
|---|---|---|---|
| org.json | 20220320 | 20220320.0.0.rhlw-00007 | CVE-2022-45688 (7.5 High), CVE-2023-5072 (7.5 High), CVE-2026-59171 (7.5 High) |
| woodstox-core | 6.0.3 | 6.0.3.rhlw-00001 | CVE-2022-40152 (6.5 Medium) |

The table also lists json-path 2.7.0 as **Serviced at a different version** (`2.8.0.rhlw-00001`, CVE-2023-51074). It's informational: not in the diff or the badge count.

> If asked: "Lightwell covers json-path at 2.8.0, not the 2.7.0 this app runs. That's a real upgrade, so the plugin reports it instead of changing it."

**Show:** Files changed: two lines in `pom.xml`.

> "Same versions, just the Lightwell suffix. No code changes."

**Show:** Checks: **Build / mvn verify** passing.

> "The app's own CI builds and tests the Lightwell versions in this PR. Green means the drop-ins work for this app."

**Presenter note:** org.json: the app's `20220320` and Lightwell's `20220320.0.0` are the same upstream release; Lightwell writes the version with `.0.0`.

---

## Part 4: Merge, badge optional (1-2 min)

**Do:** merge the PR.

> "A person reviewed the change, CI proved it builds, and it's merged."

### Optional: the badge

Skip this to avoid a 1-minute wait while the badge refreshes. If you show it:

**Show (before merging):** the app README badge: "Lightwell library updates: 2 available".

> "After merge, the app's badge sync workflow rescans and updates the count automatically."

**Show (after merging):** Actions > **Lightwell badge sync** running on `main` (about 20 seconds). Then go to the app's home page, **wait about 1 minute**, and do a **hard refresh** (**Cmd+Shift+R**). A normal refresh keeps showing the old count, because shields.io and the browser cache the badge.

> While waiting: "The badge is an image served by shields.io, so it takes about a minute to catch up." Use the minute to recap the PR.

Expected: the badge goes from **2 available** to **0 available**. Actions shows **Build** and **Lightwell badge sync** both succeeded on `main` after the merge.

> "Two down to zero. Every Lightwell update for this app is applied, CI proved it builds, and a person approved the merge."

**Presenter note:** after badge sync, the app's home page shows a yellow banner, "lightwell/badge had recent pushes", with a **Compare & pull request** button. Don't click it. GitHub offers this for any branch pushed in the last hour without a PR, and `lightwell/badge` only holds the badge data (`lightwell-badge.json`); it's never merged. Only people with write access see the banner, and it goes away about an hour after the push.

> If asked: "GitHub suggests a PR for any recently pushed branch. That one just holds the badge data."

To check from the terminal:

```sh
gh run list -R "$GITHUB_OWNER/lightwell-demo-payments-service" --branch main --limit 2
gh api "repos/$GITHUB_OWNER/lightwell-demo-payments-service/contents/lightwell-badge.json?ref=lightwell/badge" --jq .content | base64 -d | grep message
```

---

## Part 5: Wrap-up (1 min)

**Show:** the recap slide: press the right arrow in the slideshow (or open [slides/index.html#2](slides/index.html#2)): the plugin's three pieces, the pull request, the badge going from 2 to 0, and the three takeaways along the bottom.

> "Lightwell plugs into the workflow your developers already use: pull requests and CI. The scan finds what's covered, the PR shows the CVEs fixed, CI proves it builds, and a person decides to merge."

---

## Reset (before and after each run)

```sh
demos/02-remediation-techniques/github-plugin/reset.sh "$GITHUB_OWNER"
```

It closes open PRs and deletes their branch, moves the app's `main` back to the `demo-start` tag (undoing a merged PR without revert commits), and reruns badge sync. Wait about 1 minute after badge sync finishes, then hard refresh (**Cmd+Shift+R**) to see "2 available".

## Troubleshooting

| Symptom | Fix |
|---|---|
| Run fails at "Require LIGHTWELL_REPO_TOKEN" | Secret missing or expired; set it again (see [setup.md](setup.md)) |
| 403 or 404 checking out the app | Token not granted on `GITHUB_OWNER/lightwell-demo-payments-service`, or wrong target |
| Run fails publishing the badge: `Permission to GITHUB_OWNER/lightwell-demo-payments-service.git denied` (403) | The token can't write to the app. Edit it: Repository access **Only select repositories** with the app repo, and **Contents: Read and write** |
| `pull request create failed: ... Resource not accessible by personal access token (createPullRequest)` | The token can't open PRs. Edit it: **Pull requests: Read and write** |
| `could not add label: 'lightwell' not found` | The app repo has no `lightwell` label (repos created before the setup script made it). Run `gh label create lightwell -R "$GITHUB_OWNER/lightwell-demo-payments-service" --color 0E4429` |
| No PR, "No Lightwell remediations available" | The app's `main` already has the Lightwell versions (a PR was merged); run `reset.sh` |
| PR updated instead of new | An open PR from `lightwell/remediations` exists; run `reset.sh` first |
| Build check fails on the PR | A bumped Lightwell build doesn't resolve on the public feed; check the catalog |
| Badge doesn't change | Shields.io and the browser cache it. Wait about 1 minute after badge sync finishes, then hard refresh (**Cmd+Shift+R**). If it still doesn't change, check badge sync succeeded, or run it manually |
| Yellow "lightwell/badge had recent pushes" banner with **Compare & pull request** | Expected after a reset or merge; don't click it. It goes away about an hour after badge sync pushes (see the Part 4 presenter note) |
| Preflight `FAIL main at demo-start` right after a reset | Run `reset.sh` again; if it repeats, check the app repo has no branch protection on `main` |

Token fixes: editing an existing token keeps its value, so the secret still works. If you create a new token instead, set the secret again ([setup.md](setup.md) step 3). Preflight only checks that the secret exists, not its permissions; a real run of the plugin is the test.
