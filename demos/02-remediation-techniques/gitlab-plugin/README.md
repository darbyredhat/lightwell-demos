# CI/CD Integration with the Lightwell GitLab Plugin

**First time?** Do [setup.md](setup.md) once. Run every command from the repo root.

- **Length:** about 12 minutes.
- **Audience:** technical.
- **Story:** The GitLab version of the GitHub plugin demo. A pipeline in a plugin project scans an app for libraries Lightwell covers and opens a merge request that switches them to Lightwell builds, with the CVEs each one fixes. The app's pipeline builds and tests the Lightwell versions; a developer reviews and merges.
- **Credentials:** a GitLab personal access token, stored as a masked CI/CD variable. No Lightwell credentials (public demo feeds).
- **Projects** (created once by `create-demo-projects.sh`, in the group `GITLAB_GROUP`):

| Project | From | Role |
|---|---|---|
| `GITLAB_GROUP/lightwell-demo-plugin` | [tools/lightwell-gitlab-plugin](../../../tools/lightwell-gitlab-plugin/), plus the GitHub plugin's scanner and catalog | The plugin: pipeline **Lightwell Remediate** |
| `GITLAB_GROUP/lightwell-demo-payments-service` | [apps/payments-service](../../../apps/payments-service/) | The target app: `.gitlab-ci.yml` runs `mvn verify` |

- **Last verified:** 2026-12-22.

| Part | Time | What the audience sees |
|---|---|---|
| 1. The setup | 3 min | Plugin project, its pipeline and catalog, one CI/CD variable |
| 2. Run the plugin | 3 min | Run pipeline form; the job log shows the scan and CVE report |
| 3. The merge request | 4 min | CVE table, 2-line pom diff, the app's pipeline passes on the Lightwell versions |
| 4. Merge | 1 min | Merge; the pipeline on `main` passes |
| 5. Wrap-up | 1 min | Business value |

---

## Before the demo

- [ ] GitLab group set in the demo terminal. The commands use `$GITLAB_GROUP`, and `GITLAB_GROUP` in links below means the same group.
  ```sh
  export GITLAB_GROUP=lightwell-demos-group
  ```
- [ ] Reset done and preflight passes (all `OK`). Reset at least 5 minutes ahead, so the app's pipeline on `main` has finished:
  ```sh
  demos/02-remediation-techniques/gitlab-plugin/reset.sh "$GITLAB_GROUP"
  demos/02-remediation-techniques/gitlab-plugin/preflight.sh "$GITLAB_GROUP"
  ```
- [ ] Browser signed in to GitLab, with tabs open:
  - `https://gitlab.com/GITLAB_GROUP/lightwell-demo-plugin/-/pipelines`
  - `https://gitlab.com/GITLAB_GROUP/lightwell-demo-payments-service`
  - `https://gitlab.com/GITLAB_GROUP/lightwell-demo-payments-service/-/merge_requests`
- [ ] Optional dry run the day before (plugin project > Build > Pipelines > **Run pipeline**, dry_run **true**): expect success, "Matches: 2" at the end of the job log, no merge request.

---

## Part 1: The setup (3 min)

**Show:** the opening slide: open [slides/index.html](slides/index.html) in a browser and press F for full screen. Leave it up for about 30 seconds.

> "Many teams run their code and CI on GitLab. Let's have a pipeline find every Lightwell fix for an app and propose them as a merge request."

**Show:** the plugin project: `.gitlab-ci.yml`.

> "The plugin is a GitLab pipeline in its own project. The `spec: inputs` at the top become a form when you run it: which app, and whether it's a dry run. It runs only when started, by a person or a schedule, never on a push."

**Show:** `lightwell/catalog.json`: the `repositories` section (the two public Lightwell feeds), then the Woodstox entry in `remediations` (`fromVersion` `6.0.3`, `toVersion` `6.0.3.rhlw-00001`).

> "The catalog is the plugin's list of Lightwell builds: if your app uses this version, here's the Lightwell build to switch to. It's the same catalog and scanner as the GitHub plugin demo. Only the pipeline and the merge request step are GitLab-specific."

**Presenter note:** each run pulls the latest catalog from the lightwell-demos repo first (the job log shows `Catalog pulled from ...`), so the GitHub and GitLab plugins always agree.

**Show:** Settings > CI/CD > Variables: `LIGHTWELL_TOKEN` (masked and hidden).

> "One variable: a token that can push a branch and open merge requests on the app. That's the only access it needs."

**Show:** the app project: `pom.xml` properties (woodstox 6.0.3, org.json 20220320, ...), and `.gitlab-ci.yml` (`mvn verify`).

> "A normal Maven app with a normal pipeline. No Lightwell code in the application."

---

## Part 2: Run the plugin (3 min)

**Do:** plugin project > Build > Pipelines > **Run pipeline**. Leave `target_project` at `GITLAB_GROUP/lightwell-demo-payments-service` and `dry_run` at **false** > **Run pipeline**.

> "In production this runs on a pipeline schedule across all your apps. Here we start it by hand."

**Show:** the **remediate** job log (about 1 minute; most of it is the runner starting and installing git). Scroll to the end.

Expected: the Lightwell report (bumps with CVEs and CVSS), "Available library updates: 2", and "Opened merge request: <URL>".

---

## Part 3: The merge request (4 min)

**Show:** the merge request on the app (label `lightwell`, branch `lightwell/remediations`). Open it from the link in the job log or the app's **Merge requests**.

> "The plugin opened a normal merge request. It lists every bump with the CVEs it fixes, straight from Red Hat's Lightwell advisories."

| Dependency | From | To | CVEs fixed |
|---|---|---|---|
| org.json | 20220320 | 20220320.0.0.rhlw-00007 | CVE-2022-45688 (7.5 High), CVE-2023-5072 (7.5 High), CVE-2026-59171 (7.5 High) |
| woodstox-core | 6.0.3 | 6.0.3.rhlw-00001 | CVE-2022-40152 (6.5 Medium) |

The table also lists json-path 2.7.0 as **Serviced at a different version**. It's informational: not in the diff.

**Show:** **Changes**: two lines in `pom.xml`.

> "Same versions, just the Lightwell suffix. No code changes."

**Show:** the merge request pipeline: **verify** passing (about 2 minutes after the merge request opens).

> "The app's own pipeline builds and tests the Lightwell versions in this merge request. Green means the drop-ins work for this app."

---

## Part 4: Merge (1 min)

**Do:** **Merge**.

> "A person reviewed the change, CI proved it builds, and it's merged."

**Show (optional):** the app's Build > Pipelines: the pipeline on `main` running after the merge.

---

## Part 5: Wrap-up (1 min)

**Show:** the recap slide: press the right arrow in the slideshow (or open [slides/index.html#2](slides/index.html#2)).

> "Lightwell plugs into the workflow your developers already use: merge requests and CI. GitHub or GitLab, it's the same plugin logic and the same result: the scan finds what's covered, the merge request shows the CVEs fixed, CI proves it builds, and a person decides to merge."

---

## Reset (before and after each run)

```sh
demos/02-remediation-techniques/gitlab-plugin/reset.sh "$GITLAB_GROUP"
```

It closes open merge requests, deletes `lightwell/remediations`, and moves the app's `main` back to the `demo-start` tag (undoing a merged merge request without revert commits). Moving `main` starts a pipeline on it; preflight passes once that pipeline finishes (about 2 minutes).

## Troubleshooting

| Symptom | Fix |
|---|---|
| Job fails with `Set the CI/CD variable LIGHTWELL_TOKEN` | Variable missing; set it again (see [setup.md](setup.md)) |
| Job fails cloning the app (`HTTP Basic: Access denied` or 403) | Token expired, revoked, or without `api` scope; create a new one and update the variable |
| Pipeline stays **pending**, or "verify your identity" | The account isn't verified for GitLab's shared runners (see [setup.md](setup.md)) |
| Run pipeline doesn't show the form | You're on the app project; run it from the plugin project |
| No merge request, "No Lightwell remediations available" | The app's `main` already has the Lightwell versions; run `reset.sh` |
| "Updated merge request" instead of "Opened" | An open merge request from `lightwell/remediations` exists; run `reset.sh` first |
| Merge request pipeline fails | A bumped Lightwell build doesn't resolve on the public feed; check the catalog |
| `reset.sh` fails pushing `main` | Force push not allowed on the app's `main`: Settings > Repository > Protected branches > `main` > **Allowed to force push** on |
| Preflight `FAIL last app pipeline on main passed (running)` | Wait for the pipeline started by `reset.sh` to finish, then run preflight again |
