# OpenRewrite with Lightwell

**First time?** Do [setup.md](setup.md) once. Run every command from the repo root.

- **Length:** about 12 minutes.
- **Audience:** technical.
- **Story:** OpenRewrite, the open source refactoring tool many Java teams already run, moves the app to Lightwell builds. A short declarative recipe (`rewrite.yml`) says which libraries to move; a GitHub Actions workflow runs it, and it looks up the public Lightwell feed and rewrites the pom. The workflow opens a pull request, CI passes, and a person merges.
- **Credentials:** a classic GitHub token with `repo` scope, stored as the repository secret `OPENREWRITE_TOKEN`. No Lightwell credentials (public demo feeds).
- **Repo:** `GITHUB_OWNER/lightwell-demo-payments-openrewrite`, created from [apps/payments-service](../../../apps/payments-service/) by `create-demo-repo.sh`, with workflows **OpenRewrite** and **Build**.
- **References:** the OpenRewrite recipe [UpgradeDependencyVersion](https://docs.openrewrite.org/recipes/maven/upgradedependencyversion), the [Maven plugin](https://docs.openrewrite.org/reference/rewrite-maven-plugin), and [peter-evans/create-pull-request](https://github.com/peter-evans/create-pull-request). Red Hat doesn't publish a Lightwell recipe; [rewrite.yml](rewrite.yml) is this demo's.
- **Last verified:** 2026-12-24 on GitHub (rewrite-maven-plugin 6.46.1, create-pull-request v8.1.4).

| Part | Time | What the audience sees |
|---|---|---|
| 1. The setup | 3 min | `rewrite.yml`: two recipe steps; the workflow that runs it |
| 2. Run OpenRewrite | 2 min | Actions run: the recipe changes the pom and opens a PR |
| 3. The pull request | 4 min | Two version changes, the Lightwell note, CI passes on the Lightwell versions |
| 4. Merge | 1 min | Merge |
| 5. Wrap-up | 2 min | Recap slide; how it compares with the GitHub plugin, Dependabot, and Renovate demos |

---

## Before the demo

- [ ] `GITHUB_OWNER` set in the demo terminal (see the [GitHub plugin demo](../github-plugin/README.md#before-the-demo)).
- [ ] Reset done and preflight passes (all `OK`):
  ```sh
  demos/02-remediation-techniques/openrewrite/reset.sh "$GITHUB_OWNER"
  demos/02-remediation-techniques/openrewrite/preflight.sh "$GITHUB_OWNER"
  ```
- [ ] Browser tabs open:
  - `https://github.com/GITHUB_OWNER/lightwell-demo-payments-openrewrite/blob/main/rewrite.yml`
  - `https://github.com/GITHUB_OWNER/lightwell-demo-payments-openrewrite/actions/workflows/openrewrite.yml`
  - `https://github.com/GITHUB_OWNER/lightwell-demo-payments-openrewrite/pulls`
- [ ] Optional: a rehearsal run the day before (Part 2 to Part 4), then reset.

---

## Part 1: The setup (3 min)

**Show:** the opening slide: open [slides/index.html](slides/index.html) in a browser and press F for full screen. Leave it up for about 30 seconds.

> "Many Java teams already use OpenRewrite for framework upgrades and cleanups. The same tool can move an app to Lightwell builds."

**Show:** `rewrite.yml` (the first tab). Walk through it:

| Setting | What it does |
|---|---|
| `name: com.redhat.lightwell.demo.LightwellBuilds` | The recipe the workflow runs |
| `UpgradeDependencyVersion`: woodstox-core, `newVersion: 6.0.3` | Stay on the version the app runs... |
| `versionPattern: '\.rhlw-\d+'` | ...and pick its newest Lightwell build on the feed (`6.0.3` to `6.0.3.rhlw-00001`) |
| The same for org.json | `20220320` to its Lightwell build |

> "Two steps, one per library. No version is hard-coded: when Red Hat publishes a newer build, the recipe picks it up."

**Show:** `.github/workflows/openrewrite.yml`: run the OpenRewrite Maven plugin with this recipe, then open a pull request with the changed `pom.xml`.

> "OpenRewrite looks up the versions on the repositories the pom already lists, here the public Lightwell feeds. In production, that's your Lightwell feed or your Artifactory or Nexus."

**Presenter notes:**
- Red Hat doesn't publish an OpenRewrite recipe for Lightwell; this one uses OpenRewrite's standard Maven recipe.
- spring-core is left out: its Lightwell build needs a library (`spring-jcl 5.3.18.rhlw-00010`) that isn't on the public demo feed.
- The token secret is there because GitHub doesn't run CI on a PR opened with the default `GITHUB_TOKEN`.

---

## Part 2: Run OpenRewrite (2 min)

**Do:** Actions > **OpenRewrite** > **Run workflow** > Run.

> "This is OpenRewrite's Maven plugin, the same one teams run locally, started by hand."

**Show:** the run (about 1 to 2 minutes). Open the **openrewrite** job:
- **Run the Lightwell recipe**: `Changes have been made to pom.xml by:` and the two `UpgradeDependencyVersion` steps.
- **List the changes**: `pom.xml | 8 ++++----` (each property is set twice: in the main properties and the `ci-community` profile).
- **create-pull-request**: `Created pull request #N`.

> "The recipe found both Lightwell builds, rewrote the pom, and the workflow opened one pull request."

---

## Part 3: The pull request (4 min)

**Show:** the PR **Update Lightwell builds** (label `lightwell`, branch `openrewrite/lightwell`, commits by `lightwell-bot`).

| Property | Change |
|---|---|
| `json.version` | `20220320` to `20220320.0.0.rhlw-00007` |
| `woodstox.version` | `6.0.3` to `6.0.3.rhlw-00001` |

> "Same versions, just the Lightwell suffix. The note under the table says what a Lightwell build is and links Red Hat's advisories."

**Show:** Files changed: only `pom.xml`. Then Checks: **Build / mvn verify** passing (about 1 minute).

> "The app's own CI builds and tests the Lightwell versions. Green means they work for this app."

**Presenter notes:**
- The PR has no CVE table, unlike the GitHub plugin demo's. If asked, the four CVEs fixed are the ones in the GitHub plugin demo's table (org.json: CVE-2022-45688, CVE-2023-5072, CVE-2026-59171; woodstox: CVE-2022-40152).
- Running the workflow again with the PR open updates the same PR instead of opening a second one.

---

## Part 4: Merge (1 min)

**Do:** merge the PR.

> "A person reviewed the change, CI proved it builds, and it's merged."

---

## Part 5: Wrap-up (2 min)

**Show:** the recap slide: press the right arrow in the slideshow (or open [slides/index.html#2](slides/index.html#2)).

> "If your teams already run OpenRewrite, Lightwell is one more recipe: your feed, your workflow, and pull requests your CI checks."

If asked how this compares:

| | GitHub plugin demo | Dependabot demo | Renovate demo | OpenRewrite demo (this one) |
|---|---|---|---|---|
| Proposes Lightwell builds | Yes, from its catalog | No (version updates skip the `rhlw` suffix) | Yes, from the feed | Yes, from the feed |
| CVE table in the PR | Yes, from Red Hat's advisories | Alerts only, from GitHub's data | No; a note links Red Hat's advisories | No; a note links Red Hat's advisories |
| Custom code | The plugin | None | None: a preset and `renovate.json` | None: a recipe in `rewrite.yml` and a workflow |
| Which libraries | Every one in the catalog | n/a | Every annotated property | Only those listed in the recipe |

---

## Reset (before and after each run)

```sh
demos/02-remediation-techniques/openrewrite/reset.sh "$GITHUB_OWNER"
```

It closes open PRs, deletes the `openrewrite/*` branch, and moves `main` back to the `demo-start` tag (undoing a merged PR without revert commits). The next run opens a fresh PR.

## Troubleshooting

| Symptom | Fix |
|---|---|
| create-pull-request fails with `Bad credentials` or 401 | `OPENREWRITE_TOKEN` missing or expired; set it again (see [setup.md](setup.md)) |
| PR opened but no **Build** check | The PR was opened with `GITHUB_TOKEN`; check `token:` in `openrewrite.yml` uses `OPENREWRITE_TOKEN` |
| Run succeeds but no PR, and the log says no changes | `main` already has the Lightwell builds (a merged PR); run `reset.sh` |
| No new PR, and an open PR already exists | The run updated the open PR; run `reset.sh` first for a fresh one |
| Recipe makes no change, `main` at `demo-start` | The public demo feed no longer has that build; check its `maven-metadata.xml` on the feed |
| PR includes spring-core | A spring-core step was added to `rewrite.yml`; CI will fail because `spring-jcl 5.3.18.rhlw-00010` isn't on the public feed |
