# Renovate with Lightwell

**First time?** Do [setup.md](setup.md) once. Run every command from the repo root.

- **Length:** about 12 minutes.
- **Audience:** technical.
- **Story:** Renovate, the open source dependency bot, proposes Lightwell builds by itself. One line in `renovate.json` pulls in Red Hat's Lightwell preset; Renovate looks up the public Lightwell feed and opens a pull request that moves the app to Lightwell builds of the versions it already runs. CI passes and a person merges. Unlike Dependabot (see the Dependabot demo), no custom plugin is needed.
- **Credentials:** a classic GitHub token with `repo` scope, stored as the repository secret `RENOVATE_TOKEN`. No Lightwell credentials (public demo feeds).
- **Repo:** `GITHUB_OWNER/lightwell-demo-payments-renovate`, created from [apps/payments-service](../../../apps/payments-service/) by `create-demo-repo.sh`, with workflows **Renovate** and **Build**.
- **References:** Red Hat's article [Automate Lightwell updates with Mend Renovate](https://developers.redhat.com/articles/2026/11/20/automate-lightwell-updates-mend-renovate) and the presets in [lightwell-experience/renovate-config](https://github.com/lightwell-experience/renovate-config).
- **Last verified:** 2026-12-22 (Renovate 45.49.3, preset `1.0.2`).

| Part | Time | What the audience sees |
|---|---|---|
| 1. The setup | 3 min | `renovate.json`: Red Hat's preset, the public feed; the annotations in the pom |
| 2. Run Renovate | 2 min | Actions run: Renovate finds two Lightwell builds and opens a PR |
| 3. The pull request | 4 min | Two version changes, Red Hat's note, CI passes on the Lightwell versions |
| 4. Merge | 1 min | Merge |
| 5. Wrap-up | 2 min | Recap slide; how it compares with the GitHub plugin and Dependabot demos |

---

## Before the demo

- [ ] `GITHUB_OWNER` set in the demo terminal (see the [GitHub plugin demo](../github-plugin/README.md#before-the-demo)).
- [ ] Reset done and preflight passes (all `OK`):
  ```sh
  demos/02-remediation-techniques/renovate/reset.sh "$GITHUB_OWNER"
  demos/02-remediation-techniques/renovate/preflight.sh "$GITHUB_OWNER"
  ```
- [ ] Browser tabs open:
  - `https://github.com/GITHUB_OWNER/lightwell-demo-payments-renovate/blob/main/renovate.json`
  - `https://github.com/GITHUB_OWNER/lightwell-demo-payments-renovate/actions/workflows/renovate.yml`
  - `https://github.com/GITHUB_OWNER/lightwell-demo-payments-renovate/pulls`
- [ ] Optional: a rehearsal run the day before (Part 2 to Part 4), then reset.

---

## Part 1: The setup (3 min)

**Show:** the opening slide: open [slides/index.html](slides/index.html) in a browser and press F for full screen. Leave it up for about 30 seconds.

> "In the Dependabot demo, Dependabot found the CVEs but couldn't propose Lightwell builds. Renovate can, with a preset Red Hat publishes."

**Show:** `renovate.json` (the first tab). Walk through it top to bottom:

| Setting | What it does |
|---|---|
| `extends: github>lightwell-experience/renovate-config:java-remediated#1.0.2` | Red Hat's Lightwell preset: stay on the version you run, move only to its Lightwell builds (`6.0.3` to `6.0.3.rhlw-00001`) |
| `customManagers` | Reads the version properties marked with a `renovate:` comment in the pom |
| `packageRules`: `registryUrls` | Looks up Lightwell builds on the public demo feed (in production, your Lightwell feed or your Artifactory or Nexus) |
| `packageRules`: `groupName` | One pull request for all Lightwell builds |
| `packageRules`: spring-core `enabled: false` | Skips spring-core: its Lightwell build needs a library that isn't on the public demo feed |

> "One line brings in Red Hat's rules. The rest says where to look and how to group the changes."

**Show:** `pom.xml`, the properties:

```xml
<!-- renovate: depName=com.fasterxml.woodstox:woodstox-core -->
<woodstox.version>6.0.3</woodstox.version>
```

> "This app sets versions through properties, so each one gets a standard Renovate comment saying which library it controls. That's the only change to the app."

**Presenter notes:**
- The preset pin is `#1.0.2`. Red Hat's README shows `#v1.0.0`, but the repo's tags have no `v`.
- In production, Renovate usually runs on a schedule (the hosted Mend app or a scheduled workflow). Here it runs on demand so the audience sees it happen.

---

## Part 2: Run Renovate (2 min)

**Do:** Actions > **Renovate** > **Run workflow** > Run.

> "This is Renovate itself, the same tool many teams already run, started by hand."

**Show:** the run (about 1 minute). Open the **renovate** job and scroll to the end of the Renovate step.

Expected: `Branch created (branch=renovate/lightwell)`, `PR created`, `Repository finished`. A `Package lookup failures` warning lists 7 libraries: they have no Lightwell build on the public demo feed, so there's nothing to propose for them.

> "Renovate checked every library the pom marks. Two have Lightwell builds on this feed, and it proposed both in one pull request."

---

## Part 3: The pull request (4 min)

**Show:** the PR **Update Lightwell builds** (label `lightwell`, branch `renovate/lightwell`, commits by `lightwell-bot`).

| Package | Change |
|---|---|
| com.fasterxml.woodstox:woodstox-core | `6.0.3` to `6.0.3.rhlw-00001` |
| org.json:json | `20220320` to `20220320.0.0.rhlw-00007` |

> "Same versions, just the Lightwell suffix. The note under the table is ours: it says what a Lightwell build is and links Red Hat's advisories."

**Show:** Files changed: two lines in `pom.xml`. Then Checks: **Build / mvn verify** passing (about 1 minute).

> "The app's own CI builds and tests the Lightwell versions. Green means they work for this app."

**Presenter notes:**
- The PR has no CVE table, unlike the GitHub plugin demo's. Renovate's built-in vulnerability data (`osvVulnerabilityAlerts`) comes from osv.dev, which doesn't include Red Hat's Lightwell advisories: it finds the CVEs in org.json and woodstox but reports "no fixed version". If asked, the four CVEs fixed are the ones in the GitHub plugin demo's table (org.json: CVE-2022-45688, CVE-2023-5072, CVE-2026-59171; woodstox: CVE-2022-40152).
- org.json: the app's `20220320` and Lightwell's `20220320.0.0` are the same upstream release; the preset ignores the trailing `.0`s when matching.

---

## Part 4: Merge (1 min)

**Do:** merge the PR.

> "A person reviewed the change, CI proved it builds, and it's merged."

---

## Part 5: Wrap-up (2 min)

**Show:** the recap slide: press the right arrow in the slideshow (or open [slides/index.html#2](slides/index.html#2)).

> "If your teams already run Renovate, Lightwell is a preset away: Red Hat's rules, your feed, and pull requests your CI checks."

If asked how this compares:

| | GitHub plugin demo | Dependabot demo | Renovate demo (this one) |
|---|---|---|---|
| Proposes Lightwell builds | Yes, from its catalog | No (version updates skip the `rhlw` suffix) | Yes, from the feed |
| CVE table in the PR | Yes, from Red Hat's advisories | Alerts only, from GitHub's data | No; a note links Red Hat's advisories |
| Custom code | The plugin | None | None: a preset and `renovate.json` |

---

## Reset (before and after each run)

```sh
demos/02-remediation-techniques/renovate/reset.sh "$GITHUB_OWNER"
```

It closes open PRs, deletes Renovate's `renovate/*` branches, and moves `main` back to the `demo-start` tag (undoing a merged PR without revert commits). The next run opens a fresh PR.

## Troubleshooting

| Symptom | Fix |
|---|---|
| Run fails with `Authentication failure` or 401 | `RENOVATE_TOKEN` missing or expired; set it again (see [setup.md](setup.md)) |
| Run succeeds but no PR, and the PR list is empty | Run with debug logs to see why: in `renovate.yml`, set `LOG_LEVEL: debug`. Look for `limit reached` or `skipping` |
| No PR, and an open PR already exists | Renovate updated the open PR; run `reset.sh` first for a fresh one |
| `Branch created` but `Package lookup failures` lists woodstox or org.json | The public demo feed no longer has that build; check its `maven-metadata.xml` on the feed |
| PR includes spring-core | The spring-core rule in `renovate.json` was removed; CI will fail because `spring-jcl 5.3.18.rhlw-00010` isn't on the public feed |
| `Config migration needed` in the log | Harmless: Renovate would reformat `renovate.json` (for example, `description` as a list) |
