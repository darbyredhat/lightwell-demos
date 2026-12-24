# Tekton demo setup

You need a GitHub account with `gh` logged in (see [docs/setup.md](../../../docs/setup.md)), an OpenShift cluster, and the `oc` and `tkn` CLIs. No Lightwell credentials are needed for the public demo feeds. Run every command from the repo root.

| Step | When |
|---|---|
| 0. Tag the Lightwell scripts | Once, by the maintainer of `darbyredhat/lightwell-demos`, and again when the scripts change |
| 1. Tools, 2. Token, 3. Create the repo | Once per presenter |
| 4. Cluster, 5. Set up the cluster, 6. Dry run, 7. Rehearsal | For each new cluster (demo.redhat.com clusters expire) |

## 0. Tag the Lightwell scripts

`lightwell-remediate` clones the scripts at the tag `demo-tekton-v1`, not `main`, so a push to `main` can't change a live demo. The catalog is still pulled fresh at run time. Tag the commit you've tested:

```sh
git tag demo-tekton-v1 && git push origin demo-tekton-v1
```

To move it after changing the scripts: `git tag -f demo-tekton-v1 && git push -f origin demo-tekton-v1`. `setup-cluster.sh` and `preflight.sh` fail if the tag is missing.

## 1. Tools

```sh
brew install openshift-cli tektoncd-cli
oc version --client    # 4.16 or later; check `which oc` if an older oc is first on your PATH
```

## 2. Token

The pipelines need a token to push `lightwell/remediations`, open the pull request, and post the commit status. Create a classic token:

1. GitHub > Settings > Developer settings > Personal access tokens > **Tokens (classic)** > **Generate new token (classic)**.
2. Note `lightwell-demo-tekton`, an expiry after your demo dates, scope **repo**.
3. Generate, and copy the token. You paste it in step 5; don't save it anywhere else.

The PR shows as opened by your user, with commits by `lightwell-bot`.

## 3. Create the repo

```sh
demos/02-remediation-techniques/tekton/create-demo-repo.sh "$GITHUB_OWNER"
```

| Result | Notes |
|---|---|
| `GITHUB_OWNER/lightwell-demo-payments-tekton` (public) | payments-service without `.github` (no workflows, no badge), tagged `demo-start` |
| Label `lightwell` | Added to the PR |

## 4. Cluster

1. Order an OpenShift cluster on demo.redhat.com (any catalog item that gives you cluster-admin on OpenShift 4.16 or later). Note its expiry.
2. Log in: in the OpenShift console, your user menu > **Copy login command** > Display token, then run the `oc login --token=... --server=...` it shows.

## 5. Set up the cluster

```sh
demos/02-remediation-techniques/tekton/setup-cluster.sh "$GITHUB_OWNER"
```

It asks for the token (input hidden) and checks that it has `repo` scope. On a cluster without OpenShift Pipelines, the operator install adds 5 to 10 minutes.

| Result | Notes |
|---|---|
| OpenShift Pipelines operator | Installed from `redhat-operators` if missing (channel `latest`) |
| Project `lightwell-demo` | |
| Secret `lightwell-github-token` | The token, key `token`. Kept on reruns; `ROTATE_TOKEN=1` replaces it |
| Secret `github-webhook-secret` | Generated, key `secretToken`; also set on the GitHub webhook |
| Tasks and Pipelines | From [tekton/tasks](tekton/tasks/) and [tekton/pipelines](tekton/pipelines/); `OWNER` and the console URL filled in |
| Volume `maven-cache` | 2 GiB, from [tekton/maven-cache.yaml](tekton/maven-cache.yaml). Every `pr-verify` run uses it, so Maven downloads the dependencies once (in the rehearsal) |
| Triggers and Route | From [tekton/triggers](tekton/triggers/): EventListener `github-listener`, Route `lightwell-listener` (edge TLS) |
| GitHub webhook | On the app repo, `pull_request` events, pointed at the Route (updated on each rerun) |
| Ruleset `lightwell-demo-required-check` | On the app repo: `tekton/mvn-verify` required on `main`, no bypass. `reset.sh` turns it off only while it moves `main` back |

[tekton/secrets.example.yaml](tekton/secrets.example.yaml) shows both Secrets with placeholders, if you create them by hand.

## 6. Dry run

```sh
demos/02-remediation-techniques/tekton/preflight.sh "$GITHUB_OWNER"
tkn pipeline start lightwell-remediate -n lightwell-demo --use-param-defaults -p dry-run=true \
  --workspace name=shared,volumeClaimTemplateFile=demos/02-remediation-techniques/tekton/tekton/workspace-template.yaml --showlog
```

Expect all `OK`, and the run to end with `Matches: 2`. The first run pulls the images.

## 7. Rehearsal

Rehearse once with [README.md](README.md) (run, PR, check, merge), the day before or earlier. It also:

- Pulls the images and fills the `maven-cache` volume, so the live check runs warm.
- Leaves a `lightwell-remediate` PipelineRun to **Rerun** live (Part 1) and a green `pr-verify` run as the backup (see the README's "If a run stalls").

Then capture the failing check for questions (once per presenter; keep the screenshot outside the repo). Open a pull request with a Lightwell version that doesn't exist:

```sh
gh repo clone "$GITHUB_OWNER/lightwell-demo-payments-tekton" /tmp/lw-tekton-fail -- -q
cd /tmp/lw-tekton-fail && git switch -c demo-failing-check
sed -i '' 's|<woodstox.version>6.0.3</woodstox.version>|<woodstox.version>6.0.3.rhlw-99999</woodstox.version>|' pom.xml
git commit -qam "Use a woodstox-core build that doesn't exist" && git push -q origin demo-failing-check
gh pr create --fill --head demo-failing-check && cd - && rm -rf /tmp/lw-tekton-fail
```

After about 2 minutes, `tekton/mvn-verify` turns red and Merge is blocked: screenshot the checks box. Then delete the branch and reset (reset closes the PR):

```sh
gh api -X DELETE "repos/$GITHUB_OWNER/lightwell-demo-payments-tekton/git/refs/heads/demo-failing-check"
demos/02-remediation-techniques/tekton/reset.sh "$GITHUB_OWNER"
```

## Why it's built this way

| Choice | Why |
|---|---|
| Tasks in this demo, not the cluster's `git-clone` | Cluster tasks and their resolvers differ across OpenShift Pipelines versions; these run the same everywhere |
| Lightwell scripts cloned from `darbyredhat/lightwell-demos` at run time | The same `scan_poms.py`, `apply_bumps.py`, and catalog as the GitHub and GitLab plugin demos; `pull_catalog.py` keeps the catalog current |
| Scripts pinned to the tag `demo-tekton-v1` | A push to `main` can't change the demo while you present |
| One persistent `maven-cache` volume, a `runs/<PipelineRun>` folder per run | The check runs warm. Each run removes its folder when done. It's ReadWriteOnce, so two `pr-verify` runs at the same time must land on one node (fine for a demo) |
| Required check by a ruleset with no bypass | The Merge button stays blocked until `tekton/mvn-verify` passes, the gate the audience expects |
| UBI images, `HOME=/tmp`, Maven repository on the workspace | Restricted SCC runs each step as a random non-root user |
| Token in an HTTP header through environment config | It never lands in `.git/config` or on a command line |
| Commit status from a `finally` task | The check reports failure too, not only success |
| Webhook secret checked by the `github` interceptor | Only signed GitHub events start a run |
| Triggers and a commit status, not Pipelines as Code | See "Questions to expect" in the [README](README.md) |

## Teardown

- **Cluster:** nothing to do; it is deleted when it expires. To remove the demo from a cluster you keep: `oc delete project lightwell-demo` (removes the `maven-cache` volume too) and `oc delete clusterrolebinding lightwell-triggers-eventlistener-lightwell-demo`.
- **Retiring the demo:** delete the repo on GitHub (Settings > General > Delete this repository), and delete the token (Developer settings > Personal access tokens).
