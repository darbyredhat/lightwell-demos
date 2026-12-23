# Tekton demo setup

You need a GitHub account with `gh` logged in (see [docs/setup.md](../../../docs/setup.md)), an OpenShift cluster, and the `oc` and `tkn` CLIs. No Lightwell credentials are needed for the public demo feeds. Run every command from the repo root.

| Step | When |
|---|---|
| 1. Tools, 2. Token, 3. Create the repo | Once per presenter |
| 4. Cluster, 5. Set up the cluster, 6. Dry run | For each new cluster (demo.redhat.com clusters expire) |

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
| Triggers and Route | From [tekton/triggers](tekton/triggers/): EventListener `github-listener`, Route `lightwell-listener` (edge TLS) |
| GitHub webhook | On the app repo, `pull_request` events, pointed at the Route (updated on each rerun) |

[tekton/secrets.example.yaml](tekton/secrets.example.yaml) shows both Secrets with placeholders, if you create them by hand.

## 6. Dry run

```sh
demos/02-remediation-techniques/tekton/preflight.sh "$GITHUB_OWNER"
tkn pipeline start lightwell-remediate -n lightwell-demo --use-param-defaults -p dry-run=true \
  --workspace name=shared,volumeClaimTemplateFile=demos/02-remediation-techniques/tekton/tekton/workspace-template.yaml --showlog
```

Expect all `OK`, and the run to end with `Matches: 2`. The first run pulls the images. Then rehearse once with [README.md](README.md) (run, PR, check, merge), and run its Reset command.

## Why it's built this way

| Choice | Why |
|---|---|
| Tasks in this demo, not the cluster's `git-clone` | Cluster tasks and their resolvers differ across OpenShift Pipelines versions; these run the same everywhere |
| Lightwell scripts cloned from `darbyredhat/lightwell-demos` at run time | The same `scan_poms.py`, `apply_bumps.py`, and catalog as the GitHub and GitLab plugin demos; `pull_catalog.py` keeps the catalog current |
| UBI images, `HOME=/tmp`, Maven repository on the workspace | Restricted SCC runs each step as a random non-root user |
| Token in an HTTP header through environment config | It never lands in `.git/config` or on a command line |
| Commit status from a `finally` task | The check reports failure too, not only success |
| Webhook secret checked by the `github` interceptor | Only signed GitHub events start a run |

## Teardown

- **Cluster:** nothing to do; it is deleted when it expires. To remove the demo from a cluster you keep: `oc delete project lightwell-demo` and `oc delete clusterrolebinding lightwell-triggers-eventlistener-lightwell-demo`.
- **Retiring the demo:** delete the repo on GitHub (Settings > General > Delete this repository), and delete the token (Developer settings > Personal access tokens).
