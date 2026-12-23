# Lightwell in OpenShift Pipelines

**First time, or a new cluster?** Do [setup.md](setup.md). Run every command from the repo root.

- **Length:** about 15 minutes.
- **Audience:** technical, platform teams.
- **Story:** the same remediation as the GitHub plugin demo, run by the platform instead of GitHub Actions. OpenShift Pipelines (Tekton) on the cluster scans the app on GitHub and opens a pull request that moves it to Lightwell builds, with the CVEs fixed. A GitHub webhook starts a second pipeline that runs `mvn verify` on the pull request and reports the result as the check `tekton/mvn-verify`. Developers stay in GitHub; the app repo has no CI workflows.
- **Credentials:** a classic GitHub token with `repo` scope, stored on the cluster as the Secret `lightwell-github-token`. No Lightwell credentials (public demo feeds).
- **Cluster:** an OpenShift cluster from demo.redhat.com (it expires; rerun `setup-cluster.sh` on each new one). Project `lightwell-demo`.
- **Repo:** `GITHUB_OWNER/lightwell-demo-payments-tekton`, created from [apps/payments-service](../../../apps/payments-service/) by `create-demo-repo.sh`, with no `.github` directory.
- **Last verified:** 2026-12-22 (Task scripts in the cluster's images as a non-root UID; see [setup.md](setup.md)).

| Part | Time | What the audience sees |
|---|---|---|
| 1. The setup | 3 min | The app repo with no workflows; the two pipelines on the cluster |
| 2. Run the pipeline | 4 min | `lightwell-remediate` runs: clone, scan, push, open the PR |
| 3. The pull request and the Tekton check | 5 min | Two version changes, the CVE table, `tekton/mvn-verify` turning green |
| 4. Merge | 1-2 min | Merge |
| 5. Wrap-up | 1 min | Recap slide |

```
GitHub: GITHUB_OWNER/lightwell-demo-payments-tekton (no .github/workflows)
   ^ pull request + check tekton/mvn-verify            | webhook: pull_request
   |                                                   v
OpenShift project lightwell-demo
  lightwell-remediate (started by hand)                Route lightwell-listener
    fetch-app + fetch-plugin > scan-and-bump > open-pr    > EventListener github-listener
                                                          > pr-verify: set-pending, fetch-app > verify, report-status
```

---

## Before the demo

- [ ] `GITHUB_OWNER` set in the demo terminal (see the [GitHub plugin demo](../github-plugin/README.md#before-the-demo)).
- [ ] `oc` logged in to the demo cluster. On a new cluster, run `setup-cluster.sh` first ([setup.md](setup.md)).
- [ ] Reset done and preflight passes (all `OK`):
  ```sh
  demos/02-remediation-techniques/tekton/reset.sh "$GITHUB_OWNER"
  demos/02-remediation-techniques/tekton/preflight.sh "$GITHUB_OWNER"
  ```
- [ ] Browser tabs open:
  - `https://github.com/GITHUB_OWNER/lightwell-demo-payments-tekton`
  - OpenShift console > Pipelines > Pipelines, project `lightwell-demo` (`setup-cluster.sh` prints the link)
  - `https://github.com/GITHUB_OWNER/lightwell-demo-payments-tekton/pulls`
- [ ] Optional: a rehearsal run the day before (Part 2 to Part 4), then reset. The first run on a new cluster pulls the images (about 1 extra minute).

---

## Part 1: The setup (3 min)

**Show:** the opening slide: open [slides/index.html](slides/index.html) in a browser and press F for full screen. Leave it up for about 30 seconds.

> "In the GitHub plugin demo, the Lightwell plugin ran in GitHub Actions. Many platform teams run CI on OpenShift instead. Same scripts, same pull request, but the work happens on the cluster."

**Show:** the app repo (the first tab). Point out there's no `.github` folder.

> "No workflows in the app. The developer's side is just GitHub: the code, the pull requests."

**Show:** OpenShift console > Pipelines (the second tab). Open each pipeline to show its graph:

| Pipeline | Started by | What it does |
|---|---|---|
| `lightwell-remediate` | A person (console or `tkn`), or a schedule in production | Clones the app and the Lightwell scripts, scans the poms against the Lightwell catalog, pushes `lightwell/remediations`, opens the PR |
| `pr-verify` | The GitHub webhook, on each pull request push | Marks `tekton/mvn-verify` pending on the commit, runs `mvn verify`, reports success or failure |

> "The scanner and the catalog are the same ones the GitHub plugin demo and the GitLab demo use; here they run as Tekton tasks."

**Presenter notes:**
- The Tasks run as the random non-root user OpenShift assigns (restricted SCC). Nothing needs root; the Maven repository lives on the run's workspace volume.
- The GitHub token is the Secret `lightwell-github-token` on the cluster; GitHub's webhook is checked against the Secret `github-webhook-secret` (HMAC) by the Triggers `github` interceptor.

---

## Part 2: Run the pipeline (4 min)

**Do:** Pipelines > `lightwell-remediate` > Actions > **Start**. Keep the defaults (`target-repo` is the app, `dry-run` is `false`). Workspace `shared`: **VolumeClaimTemplate**. Start.

Or from the terminal:

```sh
tkn pipeline start lightwell-remediate -n lightwell-demo --use-param-defaults \
  --workspace name=shared,volumeClaimTemplateFile=demos/02-remediation-techniques/tekton/tekton/workspace-template.yaml --showlog
```

**Show:** the PipelineRun graph (about 1 minute): `fetch-app` and `fetch-plugin` in parallel, then `scan-and-bump`, then `open-pr`. Open the `scan-and-bump` logs.

Expected: `Catalog pulled from ...`, the report with two diffs (org.json, woodstox-core), `Available library updates: 2`, `Pushed lightwell/remediations`. The `open-pr` log ends with `Opened PR: https://github.com/...`.

> "Two Lightwell builds match this app. The pipeline pushed a branch and opened the pull request, just as the GitHub Actions version did."

---

## Part 3: The pull request and the Tekton check (5 min)

**Show:** the PR **chore(deps): remediate 2 dependencies to Lightwell builds** (label `lightwell`, commits by `lightwell-bot`). The summary links back to the PipelineRun.

| Library | Change | CVEs fixed |
|---|---|---|
| org.json:json | `20220320` to `20220320.0.0.rhlw-00007` | CVE-2022-45688, CVE-2023-5072, CVE-2026-59171 |
| com.fasterxml.woodstox:woodstox-core | `6.0.3` to `6.0.3.rhlw-00001` | CVE-2022-40152 |

**Show:** Files changed: two lines in `pom.xml`.

**Show:** the checks at the bottom of the PR: **tekton/mvn-verify** pending, then passing (about 2 minutes). Click **Details**: it opens the `pr-verify` PipelineRun in the OpenShift console.

> "Opening the PR fired GitHub's webhook. OpenShift Pipelines built and tested the Lightwell versions and reported back here. The developer never leaves GitHub."

**Presenter notes:**
- The check is a GitHub commit status set by the `github-set-status` Task, first `pending`, then `success` or `failure` from the pipeline's `finally` task, so it reports even when the build fails.
- Run `lightwell-remediate` again while the PR is open: it updates the same PR, the push fires the webhook, and a new `pr-verify` run checks the new commit.

---

## Part 4: Merge (1-2 min)

**Do:** merge the PR.

> "A person reviewed it, the platform proved it builds, and it's merged."

---

## Part 5: Wrap-up (1 min)

**Show:** the recap slide: press the right arrow in the slideshow (or open [slides/index.html#2](slides/index.html#2)).

> "Lightwell fits the CI you already run: GitHub Actions, GitLab, or Tekton on OpenShift. The pull request and the proof are the same."

---

## Reset (before and after each run)

```sh
demos/02-remediation-techniques/tekton/reset.sh "$GITHUB_OWNER"
```

It closes open PRs, deletes `lightwell/remediations`, and moves `main` back to the `demo-start` tag (undoing a merged PR without revert commits). The next run opens a fresh PR. Nothing on the cluster needs resetting; old PipelineRuns can stay.

## Troubleshooting

| Symptom | Fix |
|---|---|
| `scan-and-bump` fails at `git push` with 403 or 401 | Token expired or missing `repo` scope: `ROTATE_TOKEN=1 demos/02-remediation-techniques/tekton/setup-cluster.sh "$GITHUB_OWNER"` |
| No `pr-verify` run after the PR opens | Repo > Settings > Webhooks > Recent Deliveries. Connection errors: the cluster changed or expired; rerun `setup-cluster.sh`. 202 but no run: `oc logs deploy/el-github-listener -n lightwell-demo` |
| Webhook deliveries fail with a TLS error | Rerun `setup-cluster.sh`: it turns off TLS verification for the webhook when the cluster's certificate isn't publicly trusted |
| PipelineRun stuck in Pending | The workspace volume can't be created: `oc get pvc -n lightwell-demo`; the cluster needs a default StorageClass |
| A step fails with `permission denied` | A changed Task assumes root or writes outside `/tmp` and the workspace; keep `HOME=/tmp` and paths on the workspace (restricted SCC) |
| `Matches: 0` | The PR was merged and not reset; run `reset.sh` |
| `oc` commands fail with `Unauthorized` | The login expired or the cluster was deleted; `oc login` again, or order a new cluster and rerun `setup-cluster.sh` |
