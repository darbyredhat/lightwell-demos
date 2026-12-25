# Argo CD demo setup

You need a GitHub account with `gh` logged in (see [docs/setup.md](../../../docs/setup.md)), an OpenShift cluster with cluster-admin, `oc`, `tkn`, and Ansible with the `kubernetes.core` collection ([ansible/README.md](../../../ansible/README.md)). No Lightwell credentials are needed for the public demo feeds. Run every command from the repo root.

| Step | When |
|---|---|
| 1. Tools, 2. Token, 3. Create the repos | Once per presenter |
| 4. Cluster, 5. Run the playbook, 6. Rehearsal | For each new cluster (demo.redhat.com clusters expire) |

`lightwell-remediate` runs the Lightwell scripts at the tag `demo-tekton-v1`, the same tag as the Tekton demo ([its setup.md, step 0](../tekton/setup.md#0-tag-the-lightwell-scripts)). The playbook fails if the tag is missing.

## 1. Tools

```sh
brew install openshift-cli tektoncd-cli ansible
"$(brew --prefix ansible)/libexec/bin/pip" install kubernetes
ansible-galaxy collection install -r ansible/requirements.yml -p ansible/collections
oc version --client    # 4.16 or later
```

## 2. Token

The pipelines and the playbook use one token: to push `lightwell/remediations`, open the pull request, post the commit status, commit the image tag to the GitOps repo, and set up the webhooks and the ruleset. Create a classic token:

1. GitHub > Settings > Developer settings > Personal access tokens > **Tokens (classic)** > **Generate new token (classic)**.
2. Note `lightwell-demo-argocd`, an expiry after your demo dates, scope **repo**.
3. Generate, and copy the token. You paste it in step 5; don't save it anywhere else.

## 3. Create the repos

```sh
demos/02-remediation-techniques/argocd/create-demo-repos.sh "$GITHUB_OWNER"
```

| Result | Notes |
|---|---|
| `GITHUB_OWNER/lightwell-demo-payments-argocd` (public) | payments-service plus [app/Containerfile](app/Containerfile), without `.github`, tagged `demo-start`. Label `lightwell` |
| `GITHUB_OWNER/lightwell-demo-payments-gitops` (public) | The manifests in [gitops/](gitops/), tagged `demo-start`. `newTag` in `kustomization.yaml` is the app's demo-start commit (7 characters): the baseline image |

## 4. Cluster

1. Order an OpenShift cluster on demo.redhat.com (any catalog item that gives you cluster-admin on OpenShift 4.16 or later). Note its expiry.
2. Log in: in the OpenShift console, your user menu > **Copy login command** > Display token, then run the `oc login --token=... --server=...` it shows.

## 5. Run the playbook

```sh
export GITHUB_OWNER=your-github-user
ansible-playbook ansible/argocd.yml
```

It asks for the token once (input hidden) and checks that it has `repo` scope. On a new cluster it takes 15 to 25 minutes: two operators, then the baseline image build. Rerun it any time; it brings everything back to the expected state.

| Result | Notes |
|---|---|
| OpenShift Pipelines and OpenShift GitOps operators | Installed from `redhat-operators` if missing (channel `latest`). OpenShift GitOps brings the default Argo CD instance `openshift-gitops` |
| Project `lightwell-argocd` | Labeled `argocd.argoproj.io/managed-by: openshift-gitops`, so that Argo CD instance can deploy to it |
| Secret `lightwell-github-token` | The token, key `token`. Kept on reruns; `-e rotate_github_token=true` replaces it |
| Secret `github-webhook-secret` | Generated; also set on the app repo's webhook |
| Tasks, Pipelines, Triggers, Route, volume `maven-cache` | The Tekton demo's Tasks, `lightwell-remediate`, `pr-verify`, and Triggers ([../tekton/tekton](../tekton/tekton/)), plus this demo's Tasks, `build-and-deploy`, and EventListener ([openshift/tekton](openshift/tekton/)) |
| RoleBinding `lightwell-pipeline-image-builder` | Lets the `pipeline` service account push to the project's internal registry |
| Image `payments-service:<demo-start>` | The baseline image, built once by `build-and-deploy` with `update-gitops=false` |
| `webhook.github.secret` in `openshift-gitops/argocd-secret` | Generated; also set on the GitOps repo's webhook |
| Group `cluster-admins` | Your user added, so Argo CD shows the Application and lets you **Refresh** and **Sync** (the OpenShift GitOps default: that group is Argo CD admin). Skipped for `kube:admin` |
| Argo CD Application `lightwell-payments-service` | From [argocd/application.yaml](argocd/application.yaml), in `openshift-gitops`: the GitOps repo's `main`, automated sync with prune and self-heal |
| GitHub webhooks | App repo: `pull_request` and `push` to the EventListener's Route. GitOps repo: `push` to Argo CD's `/api/webhook` |
| Ruleset `lightwell-demo-required-check` | On the app repo: `tekton/mvn-verify` required on `main`, no bypass |

The last task prints the links to open. Then:

```sh
demos/02-remediation-techniques/argocd/preflight.sh "$GITHUB_OWNER"
tkn pipeline start lightwell-remediate -n lightwell-argocd --use-param-defaults -p dry-run=true \
  --workspace name=shared,volumeClaimTemplateFile=demos/02-remediation-techniques/tekton/tekton/workspace-template.yaml --showlog
```

Expect all `OK`, and the dry run to end with `Matches: 2`.

## 6. Rehearsal

Rehearse once with [README.md](README.md) (run, PR, check, merge, build, Argo CD rollout), the day before or earlier, then reset:

```sh
ansible-playbook ansible/argocd.yml --tags reset
```

The rehearsal also:

- Fills the `maven-cache` volume and pulls the images, so the live check and build run warm.
- Leaves runs to **Rerun** live (Part 2) and as the backup (see the README's "If a run stalls").
- Times the merge-to-running gap on this cluster (expected 2 to 4 minutes). Write it in the README's Part 4 if it differs.

## What is verified

| Verified | How |
|---|---|
| `/api/libraries` reports `6.0.3` and `20220320` on the app as it is, and `6.0.3.rhlw-00001` and `20220320.0.0.rhlw-00007` after the PR's pom change | Local build and run; the 9 existing tests still pass |
| The image from `Containerfile` serves `/api/libraries` as a random UID | Podman, `--user 1000680000:0` |
| `build-and-push` builds and pushes the image with Buildah (vfs, chroot) with only SETFCAP added | Podman, `quay.io/buildah/stable:v1.46.1`, to a throwaway local registry |
| `update-gitops` commits the new tag with the commit message, and does nothing on a rerun with the same tag | Podman, against a local Git repo |
| The playbook parses, and its templates fill every placeholder | `ansible-playbook --syntax-check`; the resource list rendered offline |

Not yet run on a cluster: the OpenShift GitOps Subscription in `openshift-gitops-operator` (channel `latest`), the pipelines-scc for the Buildah step, `buildah login` with the service account token and the service CA, `system:image-builder` for the push, the Argo CD webhook secret in `argocd-secret` (the operator could reconcile it away), the `cluster-admins` group for Argo CD RBAC, `generate_name` for the baseline PipelineRun, the EventListener's `push-main` filter, and the reset's refresh annotation.

## Why it's built this way

| Choice | Why |
|---|---|
| The Tekton demo's Tasks, `lightwell-remediate`, and `pr-verify`, applied as they are | One copy of the remediation; this demo adds only what happens after the merge |
| The pipeline commits the tag to Git, not `oc apply` | Argo CD is the only thing that changes the app's project; Git records each deploy |
| Image tag = first 7 characters of the app commit | A running image traces back to its source; the GitOps diff is readable |
| Baseline image built by the playbook | The GitOps repo's demo-start points at an image that exists on every new cluster |
| Force pushes skipped by the `push-main` trigger | The reset moves `main` back without starting a build |
| Internal registry | No registry account needed; every OpenShift cluster has one |
| Default Argo CD instance `openshift-gitops` | Installed with the operator; no second instance to manage |
| Argo CD automated sync with prune and self-heal | The rollout starts from the Git commit alone, and reset rolls back the same way |
| `/api/libraries` in the shared app | The audience sees the running pod's library versions, read from its own jar |
| One token, used by the pipelines and the playbook | Fewer secrets to create and rotate; it only ever lives in the cluster Secret |

## Teardown

- **Cluster:** nothing to do; it is deleted when it expires. To remove the demo from a cluster you keep: `ansible-playbook ansible/argocd.yml -e state=absent` (deletes the Argo CD Application, the EventListener's cluster role binding, and the project). The operators and the `cluster-admins` group stay.
- **Retiring the demo:** delete both repos on GitHub (Settings > General > Delete this repository), and delete the token (Developer settings > Personal access tokens).
