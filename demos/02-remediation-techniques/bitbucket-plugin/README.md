# CI/CD Integration with the Lightwell Bitbucket Plugin

**First time?** Do [setup.md](setup.md) once. Run every command from the repo root.

- **Length:** about 12 minutes.
- **Audience:** technical.
- **Story:** The Bitbucket version of the GitHub and GitLab plugin demos. A custom pipeline in a plugin repo scans an app for libraries Lightwell covers and opens a pull request that switches them to Lightwell builds, with the CVEs each one fixes. The app's pipeline builds and tests the Lightwell versions; a developer reviews and merges.
- **Credentials:** two Atlassian API tokens: a setup token in your Keychain (`bbenv`) and a pipeline token stored as a secured repository variable. No Lightwell credentials (public demo feeds).
- **Repos** (created once by `create-demo-repos.sh`, in the workspace `BITBUCKET_WORKSPACE`, project `LWD`, both private):

| Repo | From | Role |
|---|---|---|
| `BITBUCKET_WORKSPACE/lightwell-demo-plugin` | [tools/lightwell-bitbucket-plugin](../../../tools/lightwell-bitbucket-plugin/), plus the GitHub plugin's scanner and catalog | The plugin: custom pipeline **lightwell-remediate** |
| `BITBUCKET_WORKSPACE/lightwell-demo-payments-service` | [apps/payments-service](../../../apps/payments-service/) | The target app: `bitbucket-pipelines.yml` runs `mvn verify` |

- **Last verified:** setup on Bitbucket 2026-12-24 (repos, Pipelines, secured variable, app pipeline green, preflight 9/9); the plugin run not yet.

| Part | Time | What the audience sees |
|---|---|---|
| 1. The setup | 3 min | Plugin repo, its pipeline and catalog, one secured variable |
| 2. Run the plugin | 3 min | Run pipeline form; the log shows the scan and CVE report |
| 3. The pull request | 4 min | CVE table, 2-line pom diff, the app's pipeline passes on the Lightwell versions |
| 4. Merge | 1 min | Merge; the pipeline on `main` passes |
| 5. Wrap-up | 1 min | Business value |

---

## Before the demo

- [ ] Workspace set and the setup token loaded in the demo terminal. The commands use `$BITBUCKET_WORKSPACE`, and `BITBUCKET_WORKSPACE` in links below means the same workspace.
  ```sh
  export BITBUCKET_WORKSPACE=darbyredhat
  bbenv
  ```
- [ ] Reset done and preflight passes (all `OK`). Reset at least 5 minutes ahead, so the app's pipeline on `main` has finished:
  ```sh
  demos/02-remediation-techniques/bitbucket-plugin/reset.sh "$BITBUCKET_WORKSPACE"
  demos/02-remediation-techniques/bitbucket-plugin/preflight.sh "$BITBUCKET_WORKSPACE"
  ```
- [ ] Build minutes left for the month (Workspace settings > Plan details): a run uses about 5.
- [ ] Browser signed in to Bitbucket, with tabs open:
  - `https://bitbucket.org/BITBUCKET_WORKSPACE/lightwell-demo-plugin/pipelines`
  - `https://bitbucket.org/BITBUCKET_WORKSPACE/lightwell-demo-payments-service`
  - `https://bitbucket.org/BITBUCKET_WORKSPACE/lightwell-demo-payments-service/pull-requests`
- [ ] Optional dry run the day before (plugin > Pipelines > **Run pipeline**, `custom: lightwell-remediate`, `DRY_RUN` **true**): expect success, "Matches: 2" at the end of the log, no pull request.

---

## Part 1: The setup (3 min)

**Show:** the opening slide: open [slides/index.html](slides/index.html) in a browser and press F for full screen. Leave it up for about 30 seconds.

> "Many teams run their code and CI on Bitbucket. Let's have a pipeline find every Lightwell fix for an app and propose them as a pull request."

**Show:** the plugin repo: `bitbucket-pipelines.yml`.

> "The plugin is a Bitbucket custom pipeline in its own repo. Its variables become a form when you run it: which app, and whether it's a dry run. It runs only when started, by a person or a schedule, never on a push."

**Show:** `lightwell/catalog.json`: the `repositories` section (the two public Lightwell feeds), then the Woodstox entry in `remediations` (`fromVersion` `6.0.3`, `toVersion` `6.0.3.rhlw-00001`).

> "The catalog is the plugin's list of Lightwell builds: if your app uses this version, here's the Lightwell build to switch to. It's the same catalog and scanner as the GitHub and GitLab plugin demos. Only the pipeline and the pull request step are Bitbucket-specific."

**Presenter note:** each run pulls the latest catalog from the lightwell-demos repo first (the log shows `Catalog pulled from ...`), so all the plugins agree.

**Show:** Repository settings > Repository variables: `LIGHTWELL_TOKEN` (secured).

> "One variable: a token that can push a branch and open pull requests on the app. That's the only access it needs."

**Show:** the app repo: `pom.xml` properties (woodstox 6.0.3, org.json 20220320, ...), and `bitbucket-pipelines.yml` (`mvn verify`).

> "A normal Maven app with a normal pipeline. No Lightwell code in the application."

---

## Part 2: Run the plugin (3 min)

**Do:** plugin repo > **Pipelines** > **Run pipeline**. Branch `main`, pipeline `custom: lightwell-remediate`. Leave `TARGET_REPO` at `BITBUCKET_WORKSPACE/lightwell-demo-payments-service` and `DRY_RUN` at **false** > **Run**.

> "In production this runs on a pipeline schedule across all your apps. Here we start it by hand."

**Show:** the **Lightwell Remediate** step log (about 1 minute; most of it is the container starting and installing git). Scroll to the end.

Expected: the Lightwell report (bumps with CVEs and CVSS), "Available library updates: 2", and "Opened pull request: <URL>".

---

## Part 3: The pull request (4 min)

**Show:** the pull request on the app (branch `lightwell/remediations`). Open it from the link in the log or the app's **Pull requests**.

> "The plugin opened a normal pull request. It lists every bump with the CVEs it fixes, straight from Red Hat's Lightwell advisories."

| Dependency | From | To | CVEs fixed |
|---|---|---|---|
| org.json | 20220320 | 20220320.0.0.rhlw-00007 | CVE-2022-45688 (7.5 High), CVE-2023-5072 (7.5 High), CVE-2026-59171 (7.5 High) |
| woodstox-core | 6.0.3 | 6.0.3.rhlw-00001 | CVE-2022-40152 (6.5 Medium) |

The table also lists json-path 2.7.0 as **Serviced at a different version**. It's informational: not in the diff.

**Show:** the diff: two lines in `pom.xml`.

> "Same versions, just the Lightwell suffix. No code changes."

**Show:** the pull request's build status: **mvn verify** passing (about 2 minutes after the pull request opens).

> "The app's own pipeline builds and tests the Lightwell versions in this pull request. Green means the drop-ins work for this app."

---

## Part 4: Merge (1 min)

**Do:** **Merge** (the branch closes on merge).

> "A person reviewed the change, CI proved it builds, and it's merged."

**Show (optional):** the app's Pipelines: the pipeline on `main` running after the merge.

---

## Part 5: Wrap-up (1 min)

**Show:** the recap slide: press the right arrow in the slideshow (or open [slides/index.html#2](slides/index.html#2)).

> "Lightwell plugs into the workflow your developers already use: pull requests and CI. GitHub, GitLab, or Bitbucket, it's the same plugin logic and the same result: the scan finds what's covered, the pull request shows the CVEs fixed, CI proves it builds, and a person decides to merge."

If asked how this compares:

| | GitHub plugin | GitLab plugin | Bitbucket plugin (this one) |
|---|---|---|---|
| Runs in | GitHub Actions (`workflow_dispatch`) | GitLab pipeline (`spec: inputs`) | Bitbucket custom pipeline (variables) |
| Opens | Pull request, label `lightwell` | Merge request, label `lightwell` | Pull request (Bitbucket has no labels) |
| Token | Fine-grained PAT, repo secret | Personal access token, masked CI/CD variable | Atlassian API token with scopes, secured variable |
| Scanner and catalog | Shared | Shared | Shared |

---

## Reset (before and after each run)

```sh
demos/02-remediation-techniques/bitbucket-plugin/reset.sh "$BITBUCKET_WORKSPACE"
```

It declines open pull requests, deletes `lightwell/remediations`, and moves the app's `main` back to the `demo-start` tag (undoing a merged pull request without revert commits). Moving `main` starts a pipeline on it; preflight passes once that pipeline finishes (about 2 minutes).

## Troubleshooting

| Symptom | Fix |
|---|---|
| Step fails with `Set the secured repository variable LIGHTWELL_TOKEN` | Variable missing; add it again (see [setup.md](setup.md)) |
| Step fails cloning the app (`Authentication failed` or 403) | Pipeline token expired, revoked, or missing repository scopes; create a new one and replace the variable |
| `Opened pull request` missing, HTTP 403 from `open_pr.py` | The pipeline token lacks `write:pullrequest:bitbucket` |
| Run pipeline doesn't list `custom: lightwell-remediate` | You're on the app repo, or the branch isn't `main`; run it from the plugin repo |
| Pipeline doesn't start: "build minutes" | The workspace used its monthly minutes (Free: 50); wait for the reset or upgrade the plan |
| No pull request, "No Lightwell remediations available" | The app's `main` already has the Lightwell versions; run `reset.sh` |
| "Updated pull request" instead of "Opened" | An open pull request from `lightwell/remediations` exists; run `reset.sh` first |
| Pull request pipeline fails | A bumped Lightwell build doesn't resolve on the public feed; check the catalog |
| `reset.sh` fails pushing `main` | A branch restriction blocks force pushes on `main`: Repository settings > Branch restrictions, allow force pushes for yourself |
| Preflight `FAIL last app pipeline on main passed (IN_PROGRESS)` | Wait for the pipeline started by `reset.sh` to finish, then run preflight again |
| Scripts fail with `Run bbenv first` or HTTP 401 | Run `bbenv`; if it still fails, the setup token expired (see [setup.md](setup.md)) |
