# Lightwell with Argo CD (OpenShift GitOps)

**First time, or a new cluster?** Do [setup.md](setup.md). Run every command from the repo root.

- **Length:** about 15 minutes.
- **Audience:** technical, platform teams.
- **Story:** from pull request to production. The app runs on OpenShift with Woodstox 6.0.3, and the running pod says so. OpenShift Pipelines opens a pull request that moves it to Lightwell builds (the same pipeline as the Tekton demo), and a required check proves it builds. After the merge, a second pipeline builds the image and commits its tag to a GitOps repo, and Argo CD rolls it out. The pod now reports `6.0.3.rhlw-00001`, and Git records every step: the fix, who merged it, and what was deployed.
- **Credentials:** a classic GitHub token with `repo` scope, stored on the cluster as the Secret `lightwell-github-token`. No Lightwell credentials (public demo feeds).
- **Cluster:** an OpenShift cluster with cluster-admin (for example from demo.redhat.com; it expires, so rerun the playbook on each new one). Project `lightwell-argocd`, and the cluster's default Argo CD instance `openshift-gitops`.
- **Repos:** `GITHUB_OWNER/lightwell-demo-payments-argocd` (the app, with a `Containerfile` and no `.github`) and `GITHUB_OWNER/lightwell-demo-payments-gitops` (what Argo CD deploys), created by `create-demo-repos.sh`.
- **Last verified:** 2026-12-26 on OpenShift 4.21 (demo.redhat.com): playbook, preflight, dry run (`Matches: 2`), and a full rehearsal. Warm timings: `lightwell-remediate` 36 s, `tekton/mvn-verify` green about 40 s after the PR opens, merge to the new pod reporting `6.0.3.rhlw-00001` about 80 s (`build-and-deploy` 61 s, then Argo CD within seconds via the webhook).

| Part | Time | What the audience sees |
|---|---|---|
| 1. What's running | 2 min | The app reports `woodstox-core 6.0.3`; Argo CD shows it Synced from the GitOps repo |
| 2. Kick off | 2 min | `lightwell-remediate` starts; while it runs, the three pipelines and Argo CD |
| 3. The pull request, and merge | 4 min | Two version changes and the CVE table; `tekton/mvn-verify` (Required) turns green; merge |
| 4. Build, and the GitOps commit | 3 min | The merge starts `build-and-deploy`: tests, image, and a commit to the GitOps repo |
| 5. Argo CD rolls it out | 3 min | Argo CD syncs the commit; the new pod reports `6.0.3.rhlw-00001` |
| 6. Wrap-up | 1 min | Recap slide: from pull request to production, all in Git |

```
GitHub                                                 OpenShift
  lightwell-demo-payments-argocd (app)                   project lightwell-argocd
    pull request <-- opens ------------------------------- lightwell-remediate (started by hand)
    pull request -- webhook ------------------------------> pr-verify: tekton/mvn-verify (required)
    push to main -- webhook ------------------------------> build-and-deploy: mvn package > Buildah > internal registry
  lightwell-demo-payments-gitops                                |
    kustomization.yaml newTag <-- commits ----------------------+
    push -- webhook --------------------------------------> Argo CD (openshift-gitops) > syncs Deployment payments-service
                                                                                         Route: /api/libraries
```

---

## Before the demo

- [ ] `GITHUB_OWNER` set in the demo terminal (see the [GitHub plugin demo](../github-plugin/README.md#before-the-demo)).
- [ ] `oc` logged in to the demo cluster. On a new cluster, run the playbook first ([setup.md](setup.md)).
- [ ] Rehearsal done on this cluster ([setup.md, step 6](setup.md#6-rehearsal)): it warms the Maven cache, pulls the images, and leaves the runs you use live (**Rerun**) and as the backup.
- [ ] Catalog still matches the public feed (the feed changes without notice). The dry run ends with `Matches: 2`:
  ```sh
  tkn pipeline start lightwell-remediate -n lightwell-argocd --use-param-defaults -p dry-run=true \
    --workspace name=shared,volumeClaimTemplateFile=demos/02-remediation-techniques/tekton/tekton/workspace-template.yaml --showlog
  ```
- [ ] Reset done and preflight passes (all `OK`):
  ```sh
  ansible-playbook ansible/argocd.yml --tags reset
  demos/02-remediation-techniques/argocd/preflight.sh "$GITHUB_OWNER"
  ```
- [ ] Browser tabs open (the playbook prints the links):
  - The slideshow: [slides/index.html](slides/index.html)
  - The app: `https://payments-service-lightwell-argocd.apps.<cluster>/api/libraries` (Firefox and Chrome show JSON readably)
  - Argo CD: the Application `lightwell-payments-service` (**Log in via OpenShift**)
  - OpenShift console > Pipelines > PipelineRuns, project `lightwell-argocd`
  - `https://github.com/GITHUB_OWNER/lightwell-demo-payments-argocd/pulls`
  - `https://github.com/GITHUB_OWNER/lightwell-demo-payments-gitops/commits/main`
- [ ] For questions: the failing-check screenshot from the Tekton demo's rehearsal, if you have one.

---

## Part 1: What's running (2 min)

**Show:** the opening slide (press F for full screen). Leave it up for about 20 seconds.

> "Fixing a library in Git is half the job. The fix matters when it's running in production. Today we follow one CVE from a pull request all the way to a running pod on OpenShift, and every step is a Git commit."

**Show:** the app tab, `/api/libraries`:

```json
{"service":"payments-service","libraries":{"com.fasterxml.woodstox:woodstox-core":"6.0.3","org.json:json":"20220320"}}
```

> "This is the running app reporting the library versions inside its own jar. Woodstox 6.0.3 has CVE-2022-40152."

**Show:** Argo CD, the Application `lightwell-payments-service`: **Synced** and **Healthy**, the tree (Deployment, ReplicaSet, Pod, Service, Route). Click the Deployment and point at the image tag.

**Show:** the GitOps repo tab, `kustomization.yaml`: `newTag` is the same tag.

> "Argo CD deploys whatever this repo says. Nobody runs `oc apply` by hand; to change production, you change Git."

---

## Part 2: Kick off (2 min)

**Do:** OpenShift console > Pipelines > PipelineRuns > the latest `lightwell-remediate` run (from the rehearsal) > Actions > **Rerun**.

Fallback, from the terminal:

```sh
tkn pipeline start lightwell-remediate -n lightwell-argocd --use-param-defaults \
  --workspace name=shared,volumeClaimTemplateFile=demos/02-remediation-techniques/tekton/tekton/workspace-template.yaml --showlog
```

**Show:** while it runs (about 1 minute), Pipelines > Pipelines: three pipelines.

> "Three pipelines, all owned by the platform team. `lightwell-remediate` finds the libraries with Lightwell builds and opens a pull request. `pr-verify` runs on every pull request and reports a required check. `build-and-deploy` runs on every merge to `main`: it builds the image and commits the new tag to the GitOps repo. Argo CD takes it from there."

If the audience saw the Tekton demo, add: "The first two are the Tekton demo's pipelines, unchanged. Today we follow the fix past the merge."

**Presenter notes:**

| Piece | Started by | What it does |
|---|---|---|
| `lightwell-remediate` | A person (console or `tkn`), or a schedule in production | Scans the app's poms against the Lightwell catalog, pushes `lightwell/remediations`, opens the PR |
| `pr-verify` | The app repo's webhook, on each pull request push | Runs `mvn verify`, reports `tekton/mvn-verify` |
| `build-and-deploy` | The app repo's webhook, on each push to `main` | `mvn package` (tests included), Buildah image to the internal registry tagged with the commit, commits `newTag` to the GitOps repo |
| Argo CD | The GitOps repo's webhook | Syncs the Application `lightwell-payments-service` (automated, prune, self-heal) |

---

## Part 3: The pull request, and merge (4 min)

**Show:** the finished `lightwell-remediate` run, then the PR **chore(deps): remediate 2 dependencies to Lightwell builds** (label `lightwell`, commits by `lightwell-bot`).

| Library | Change | CVEs fixed |
|---|---|---|
| org.json:json | `20220320` to `20220320.0.0.rhlw-00007` | CVE-2022-45688, CVE-2023-5072, CVE-2026-59171 |
| com.fasterxml.woodstox:woodstox-core | `6.0.3` to `6.0.3.rhlw-00001` | CVE-2022-40152 |

**Show:** Files changed: two lines in `pom.xml`.

> "Same library, same version line, a Lightwell build with the fixes backported. A reviewer reads this in seconds."

**Show:** the checks box: **tekton/mvn-verify** marked **Required**. With the cache warm, it turns green in about a minute; Merge is blocked until then.

**Do:** once the check is green, merge.

> "A person reviewed it and the platform proved it builds. That's where most remediation stories end. Let's keep going."

---

## Part 4: Build, and the GitOps commit (3 min)

**Show:** PipelineRuns: a new `build-and-deploy-...` run, started by the merge. Open it: `fetch-app`, `build-image`, `update-gitops`.

**Show:** the `build-image` logs, `package` step: the tests pass, then:

```
Libraries in target/payments-service.jar (what /api/libraries will report):
  com.fasterxml.woodstox:woodstox-core 6.0.3.rhlw-00001
  org.json:json 20220320.0.0.rhlw-00007
```

Then the `build-and-push` step ends with `Pushed image-registry.openshift-image-registry.svc:5000/lightwell-argocd/payments-service:<tag>`.

> "The image is tagged with the merge commit, so you can always trace a running image back to the exact source."

Talk during the build (about 2 minutes warm): the merge commit is what gets built, not the pull request branch; the image goes to OpenShift's internal registry (in production, Quay or your registry, with signing).

**Show:** the `update-gitops` log: the `newTag` diff and `Pushed to GITHUB_OWNER/lightwell-demo-payments-gitops main`. Then the GitOps repo tab: refresh the commits. The new commit **Deploy payments-service `<tag>`** links the app commit and the PipelineRun, and quotes the merged pull request.

> "The pipeline doesn't touch the cluster. It writes one line in Git: deploy this image. That's the GitOps contract."

---

## Part 5: Argo CD rolls it out (3 min)

**Show:** Argo CD. The GitOps repo's webhook tells Argo CD about the commit right away: the Application goes OutOfSync, then Syncing, then a new ReplicaSet and Pod, then **Synced** and **Healthy**. If nothing happens within 20 seconds, click **Refresh**.

**Show:** **History and rollback** (or the Application's sync status): the revision is the new GitOps commit, with its message.

**Show:** the app tab, reload `/api/libraries`:

```json
{"service":"payments-service","libraries":{"com.fasterxml.woodstox:woodstox-core":"6.0.3.rhlw-00001","org.json:json":"20220320.0.0.rhlw-00007"}}
```

> "Production now runs the Lightwell build. Same Woodstox version line, CVE-2022-40152 fixed, and nobody touched the cluster by hand. If anything went wrong, rollback is a revert in the GitOps repo, and Argo CD puts the old image back."

---

## Part 6: Wrap-up (1 min)

**Show:** the recap slide: press the right arrow in the slideshow (or open [slides/index.html#2](slides/index.html#2)).

> "One pull request with Lightwell builds, a required check, one commit to deploy, and Argo CD did the rest. Every step is in Git: who proposed the fix, who approved it, which image runs. That's the audit trail your security team asks for."

---

## Questions to expect

| Question | Answer |
|---|---|
| Why not Argo CD Image Updater? | It works too: it watches the registry and writes the tag back to Git. Here the pipeline writes the tag right after the build, so the commit links the app commit and the PipelineRun, with one fewer component. |
| Why does the pipeline write to Git, not to the cluster? | Argo CD owns the cluster state. The pipeline has no deploy rights in the app's project; it can only propose a new desired state in Git. |
| How does this work across environments? | One folder or overlay per environment in the GitOps repo. Promotion is a pull request on the GitOps repo (staging to production), reviewed like any change. |
| How do you roll back? | Revert the deploy commit in the GitOps repo; Argo CD syncs the old tag. Argo CD's History also shows each revision. |
| Why the internal registry? | It's on every OpenShift cluster, so the demo needs no registry account. In production, push to Quay or your registry and sign the image. |
| Does it need Lightwell credentials? | Not for the public demo feeds. In production, add the Lightwell repository (or your Artifactory or Nexus mirror) to Maven settings from a Secret. |

## If a run stalls

| Stalled | Show instead |
|---|---|
| `lightwell-remediate` (more than 2 minutes) | The rehearsal's `lightwell-remediate` run, then the rehearsal's PR: Pull requests > **Closed** (reset closes it but keeps it) |
| `pr-verify` | The rehearsal's green `pr-verify` run, and the checks on the rehearsal's closed PR |
| `build-and-deploy` | The rehearsal's `build-and-deploy` run: its `build-image` log, and its `update-gitops` log with the deploy commit (reset removes that commit from the GitOps repo) |
| Argo CD doesn't move | Click **Refresh**. Still nothing: the GitOps repo's Settings > Webhooks > Recent Deliveries; Argo CD also polls every 3 minutes |

## Reset (before and after each run)

```sh
ansible-playbook ansible/argocd.yml --tags reset
```

It closes open PRs, deletes `lightwell/remediations`, and moves `main` back to the `demo-start` tag on both repos (turning the required-check ruleset off only for the app's move). Argo CD then rolls the app back to the baseline image; the playbook waits until it's Synced and Healthy at demo-start. Keep the PipelineRuns (Part 2 reruns one, and they're the backup) and the `maven-cache` volume. Each run builds a new image (the merge commit differs each time); the old ones stay in the internal registry.

## Troubleshooting

| Symptom | Fix |
|---|---|
| No `build-and-deploy` run after the merge | App repo > Settings > Webhooks > Recent Deliveries: the `push` event. Connection errors: rerun the playbook. 202 but no run: `oc logs deploy/el-github-listener -n lightwell-argocd` |
| `build-image` fails in `build-and-push` with `permission denied` or a capability error | The run must use the `pipeline` service account (pipelines-scc). Check `oc get pipelinerun <name> -n lightwell-argocd -o jsonpath='{.spec.taskRunTemplate.serviceAccountName}'` |
| `build-and-push` fails at `buildah push` with `unauthorized` | Rerun the playbook (it binds `system:image-builder` to the `pipeline` service account) |
| `update-gitops` fails at `git push` with 403 or 401 | Token expired or missing `repo` scope: `ansible-playbook ansible/argocd.yml -e rotate_github_token=true` |
| `update-gitops` fails with `rejected (fetch first)` | Someone pushed to the GitOps repo during the run; start `build-and-deploy` again from the console (**Rerun**) |
| Argo CD shows nothing, or no Refresh button | Log out of Argo CD and **Log in via OpenShift** again: the playbook added your user to the group `cluster-admins`, which takes effect at the next login |
| Argo CD Degraded, pod in `ImagePullBackOff` | The tag in the GitOps repo has no image on this cluster (for example, a new cluster). Rerun the playbook (it builds the baseline image), then reset |
| Argo CD stays OutOfSync for minutes | GitOps repo > Settings > Webhooks > Recent Deliveries. A signature error means `argocd-secret` lost `webhook.github.secret`: rerun the playbook. Meanwhile, click **Refresh** |
| `/api/libraries` still shows 6.0.3 after Synced | The browser cached it, or the old pod still serves: reload after the rollout finishes (Argo CD: the old ReplicaSet at 0) |
| `Matches: 0` | The PR was merged and not reset; run the reset |
| `Matches: 1` or a build failure on a Lightwell version | The public feed dropped a build; check the catalog against the feed, and update the counts in this script and the slides |
| The playbook's reset fails moving `main` with a rule violation | The ruleset wasn't turned off: the token must belong to the repo owner. Rerun the reset |
| `oc` commands fail with `Unauthorized` | The login expired or the cluster was deleted; `oc login` again, or order a new cluster and rerun the playbook |
