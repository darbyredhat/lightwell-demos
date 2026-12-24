# Lightwell in OpenShift Pipelines

**First time, or a new cluster?** Do [setup.md](setup.md). Run every command from the repo root.

- **Length:** about 13 minutes.
- **Audience:** technical, platform teams.
- **Story:** the platform team owns remediation. One OpenShift Pipelines (Tekton) pipeline on the cluster scans an app on GitHub and opens a pull request that moves it to Lightwell builds, with the CVEs fixed. A GitHub webhook starts a second pipeline that runs `mvn verify` on the pull request and reports `tekton/mvn-verify`, a required check, so nothing merges until it passes. App teams stay in GitHub and add nothing: the app repo has no CI workflows. The scripts are the same as in the GitHub plugin demo, run by the platform instead of GitHub Actions.
- **Credentials:** a classic GitHub token with `repo` scope, stored on the cluster as the Secret `lightwell-github-token`. No Lightwell credentials (public demo feeds).
- **Cluster:** an OpenShift cluster from demo.redhat.com (it expires; rerun `setup-cluster.sh` on each new one). Project `lightwell-demo`.
- **Repo:** `GITHUB_OWNER/lightwell-demo-payments-tekton`, created from [apps/payments-service](../../../apps/payments-service/) by `create-demo-repo.sh`, with no `.github` directory.
- **Last verified:** 2026-12-22 (Task scripts in the cluster's images as a non-root UID; see [setup.md](setup.md)). Not yet run since the 2026-12-24 changes (Maven cache, required check, pinned scripts, new flow).

| Part | Time | What the audience sees |
|---|---|---|
| 1. Kick off, and the setup | 3 min | `lightwell-remediate` starts; while it runs, the app repo with no workflows and the two pipelines |
| 2. The pull request | 4 min | The finished run, then the PR: two version changes and the CVE table |
| 3. The gate, and merge | 4 min | `tekton/mvn-verify` (Required) turns green, Merge unblocks, merge |
| 4. Wrap-up | 1-2 min | Recap slide: one pipeline for every repo |

```
GitHub: GITHUB_OWNER/lightwell-demo-payments-tekton (no .github/workflows; ruleset: tekton/mvn-verify required on main)
   ^ pull request + check tekton/mvn-verify            | webhook: pull_request
   |                                                   v
OpenShift project lightwell-demo
  lightwell-remediate (started by hand)                Route lightwell-listener
    fetch-app + fetch-plugin > scan-and-bump > open-pr    > EventListener github-listener
                                                          > pr-verify: set-pending, fetch-app > verify, report-status
                                                            (volume maven-cache: warm Maven repository)
```

---

## Before the demo

- [ ] `GITHUB_OWNER` set in the demo terminal (see the [GitHub plugin demo](../github-plugin/README.md#before-the-demo)).
- [ ] `oc` logged in to the demo cluster. On a new cluster, run `setup-cluster.sh` first ([setup.md](setup.md)).
- [ ] Rehearsal done on this cluster ([setup.md, step 7](setup.md#7-rehearsal)): it warms the Maven cache and leaves the runs you use live (**Rerun**) and as the backup.
- [ ] Catalog still matches the public feed (the feed changes without notice). The dry run ends with `Matches: 2`:
  ```sh
  tkn pipeline start lightwell-remediate -n lightwell-demo --use-param-defaults -p dry-run=true \
    --workspace name=shared,volumeClaimTemplateFile=demos/02-remediation-techniques/tekton/tekton/workspace-template.yaml --showlog
  ```
- [ ] Reset done and preflight passes (all `OK`):
  ```sh
  demos/02-remediation-techniques/tekton/reset.sh "$GITHUB_OWNER"
  demos/02-remediation-techniques/tekton/preflight.sh "$GITHUB_OWNER"
  ```
- [ ] Browser tabs open:
  - The slideshow: [slides/index.html](slides/index.html)
  - OpenShift console > Pipelines > PipelineRuns, project `lightwell-demo` (`setup-cluster.sh` prints the Pipelines link)
  - `https://github.com/GITHUB_OWNER/lightwell-demo-payments-tekton`
  - `https://github.com/GITHUB_OWNER/lightwell-demo-payments-tekton/pulls`
- [ ] For questions: the failing-check screenshot from [setup.md, step 7](setup.md#7-rehearsal).

---

## Part 1: Kick off, and the setup (3 min)

**Show:** the opening slide (press F for full screen). Leave it up for about 20 seconds.

> "Most platform teams we meet run CI on OpenShift. Today the platform finds the libraries in an app that have Lightwell builds with the CVEs fixed, opens the pull request, and proves it builds. The app team adds nothing. Let's start it first, since it takes a minute."

If the audience saw the GitHub plugin demo, add: "Same scripts and the same pull request as the GitHub plugin demo; the work moves to the cluster."

**Do:** OpenShift console > Pipelines > PipelineRuns > the latest `lightwell-remediate` run (from the rehearsal) > Actions > **Rerun**. The run starts with the same parameters and a new volume.

Fallback, from the terminal:

```sh
tkn pipeline start lightwell-remediate -n lightwell-demo --use-param-defaults \
  --workspace name=shared,volumeClaimTemplateFile=demos/02-remediation-techniques/tekton/tekton/workspace-template.yaml --showlog
```

**Show:** while it runs (about 1 minute), the PipelineRun graph: `fetch-app` and `fetch-plugin` in parallel, then `scan-and-bump`, then `open-pr`. Open the **Parameters** tab and point at `target-repo`.

> "This is the only setting per app. In production a schedule runs this pipeline for every repo on a list, and the app teams don't add a line."

**Show:** the app repo (the GitHub tab). Point out there's no `.github` folder.

> "No workflows in the app. The developer's side is just GitHub: the code and the pull requests."

**Show:** Pipelines > Pipelines. Open `pr-verify` to show its graph.

> "Two pipelines. One runs on demand and opens the pull request. The other runs on every pull request push, through a GitHub webhook, and reports back as a check."

**Presenter notes:**

| Pipeline | Started by | What it does |
|---|---|---|
| `lightwell-remediate` | A person (console or `tkn`), or a schedule in production | Clones the app and the Lightwell scripts (pinned to a tag), scans the poms against the Lightwell catalog, pushes `lightwell/remediations`, opens the PR |
| `pr-verify` | The GitHub webhook, on each pull request push | Marks `tekton/mvn-verify` pending on the commit, runs `mvn verify`, reports success or failure |

- The Tasks run as the random non-root user OpenShift assigns (restricted SCC). Nothing needs root; the Maven repository lives on the workspace volume.
- The GitHub token is the Secret `lightwell-github-token` on the cluster; GitHub's webhook is checked against the Secret `github-webhook-secret` (HMAC) by the Triggers `github` interceptor.

---

## Part 2: The pull request (4 min)

**Show:** back on the PipelineRun: all four tasks done. Open the `scan-and-bump` logs.

Expected: `Catalog pulled from ...`, the report with two diffs (org.json, woodstox-core), `Available library updates: 2`, `Pushed lightwell/remediations`. The `open-pr` log ends with `Opened PR: https://github.com/...`.

> "Two Lightwell builds match this app. The pipeline pushed a branch and opened the pull request."

**Show:** the PR **chore(deps): remediate 2 dependencies to Lightwell builds** (label `lightwell`, commits by `lightwell-bot`). The summary links back to the PipelineRun.

| Library | Change | CVEs fixed |
|---|---|---|
| org.json:json | `20220320` to `20220320.0.0.rhlw-00007` | CVE-2022-45688, CVE-2023-5072, CVE-2026-59171 |
| com.fasterxml.woodstox:woodstox-core | `6.0.3` to `6.0.3.rhlw-00001` | CVE-2022-40152 |

**Show:** Files changed: two lines in `pom.xml`.

> "A drop-in change a reviewer can read in seconds: same library, same version line, a Lightwell build with the fixes."

---

## Part 3: The gate, and merge (4 min)

**Show:** the checks box at the bottom of the PR: **tekton/mvn-verify** marked **Required**, pending, and Merge blocked.

> "Opening the PR fired GitHub's webhook. OpenShift Pipelines is building and testing the Lightwell versions now. The platform made this check required, so nothing merges until it passes."

**Show:** click **Details**: it opens the `pr-verify` PipelineRun in the OpenShift console. Show the `verify` logs: Maven resolves the Lightwell builds and the tests pass. With the cache warmed by the rehearsal, the check turns green in about a minute.

**Do:** back on the PR, once the check is green, merge.

> "A person reviewed it, the platform proved it builds, and only then could it merge. The developer never left GitHub."

**Presenter notes:**
- The check is a GitHub commit status set by the `github-set-status` Task, first `pending`, then `success` or `failure` from the pipeline's `finally` task, so it reports even when the build fails.
- The ruleset `lightwell-demo-required-check` has no bypass, so even the repo owner can't merge early.
- Run `lightwell-remediate` again while the PR is open: it updates the same PR, the push fires the webhook, and a new `pr-verify` run checks the new commit.

---

## Part 4: Wrap-up (1-2 min)

**Show:** the recap slide: press the right arrow in the slideshow (or open [slides/index.html#2](slides/index.html#2)).

> "One pipeline, owned by the platform, for every repo. Developers get a pull request and a required check, in the GitHub they already use. And it's the same Lightwell scanner and catalog whether you run GitHub Actions, GitLab, or Tekton on OpenShift."

---

## Questions to expect

| Question | Answer |
|---|---|
| Why not Pipelines as Code? | Pipelines as Code is OpenShift Pipelines' own GitHub integration (check runs, `/retest`) and a fine production choice. It normally keeps the pipeline in the app repo's `.tekton/` folder; this demo's point is that the app repo has none and the platform owns everything. Triggers and a commit status need one cluster, one token, and no GitHub App. |
| What if the build fails? | The `finally` task reports `failure`, the check turns red, and Merge stays blocked. Show the screenshot from the rehearsal (a Lightwell version that doesn't exist). |
| How does this cover every repo? | `target-repo` is the only per-app setting. A CronJob or a scheduled trigger starts one PipelineRun per repo on a list; the app repos need no changes. |
| Does it need Lightwell credentials? | Not for the public demo feeds. In production, add the Lightwell repository (or your Artifactory or Nexus mirror) to Maven settings from a Secret. |

## If a run stalls

| Stalled | Show instead |
|---|---|
| `lightwell-remediate` (more than 2 minutes, for example pulling images or creating the volume) | The rehearsal's `lightwell-remediate` run in PipelineRuns, then the rehearsal's PR: Pull requests > **Closed** (reset closes it but keeps it, with its diff and green check) |
| `pr-verify` | The rehearsal's green `pr-verify` run, and the checks on the rehearsal's closed PR |

## Reset (before and after each run)

```sh
demos/02-remediation-techniques/tekton/reset.sh "$GITHUB_OWNER"
```

It closes open PRs, deletes `lightwell/remediations`, and moves `main` back to the `demo-start` tag (undoing a merged PR without revert commits), turning the required-check ruleset off only for that move. The next run opens a fresh PR. Nothing on the cluster needs resetting; keep the old PipelineRuns (Part 1 reruns one, and they're the backup) and the `maven-cache` volume.

## Troubleshooting

| Symptom | Fix |
|---|---|
| `scan-and-bump` fails at `git push` with 403 or 401 | Token expired or missing `repo` scope: `ROTATE_TOKEN=1 demos/02-remediation-techniques/tekton/setup-cluster.sh "$GITHUB_OWNER"` |
| `fetch-plugin` fails with `couldn't find remote ref demo-tekton-v1` | The Lightwell scripts tag is missing: [setup.md, step 0](setup.md#0-tag-the-lightwell-scripts) |
| No `pr-verify` run after the PR opens | Repo > Settings > Webhooks > Recent Deliveries. Connection errors: the cluster changed or expired; rerun `setup-cluster.sh`. 202 but no run: `oc logs deploy/el-github-listener -n lightwell-demo` |
| Webhook deliveries fail with a TLS error | Rerun `setup-cluster.sh`: it turns off TLS verification for the webhook when the cluster's certificate isn't publicly trusted |
| `lightwell-remediate` stuck in Pending | The workspace volume can't be created: `oc get pvc -n lightwell-demo`; the cluster needs a default StorageClass |
| `pr-verify` stuck in Pending | `oc get pvc maven-cache -n lightwell-demo`. If another `pr-verify` run is still going on a different node, the volume (ReadWriteOnce) waits for it; cancel the older run |
| `pr-verify` takes about 2 minutes, not 1 | The cache is cold (new cluster, or no rehearsal yet); the next run is warm |
| Check green but Merge still blocked | Another rule applies: Repo > Settings > Rules > `lightwell-demo-required-check` should require only `tekton/mvn-verify`; rerun `setup-cluster.sh` |
| `reset.sh` fails moving `main` with a rule violation | The ruleset wasn't turned off: `gh` must be logged in as the repo owner (admin); rerun `reset.sh` |
| A step fails with `permission denied` | A changed Task assumes root or writes outside `/tmp` and the workspace; keep `HOME=/tmp` and paths on the workspace (restricted SCC) |
| `Matches: 0` | The PR was merged and not reset; run `reset.sh` |
| `Matches: 1` or a build failure on a Lightwell version | The public feed dropped a build; check the catalog against the feed, and update the counts in this script and the slides |
| `oc` commands fail with `Unauthorized` | The login expired or the cluster was deleted; `oc login` again, or order a new cluster and rerun `setup-cluster.sh` |
