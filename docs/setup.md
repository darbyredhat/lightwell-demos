# Setup

Tools each demo needs. Each demo's own `setup.md` covers its one-time steps.

| Tool | Version | Demos | Install (macOS) |
|---|---|---|---|
| Git | any recent | all | `xcode-select --install` |
| Python | 3.10 or later | 1, 2, 5 | `brew install python` |
| cosign | 2.x | 1 | `brew install cosign` |
| curl | any | 1, 2, 5 | preinstalled |
| Java (JDK) | 17 | 2, 5 | `brew install openjdk@17` |
| Maven | 3.9 | 2, 5 | `brew install maven` |
| Podman | 5 or later | 5 | `brew install podman` |
| GitHub CLI (`gh`) | 2.x | 3, 4, 7, 8 | `brew install gh` |
| GitLab CLI (`glab`) | 1.x | 6 | `brew install glab` |
| OpenShift CLI (`oc`) | 4.16 or later | 8 | `brew install openshift-cli` |
| Tekton CLI (`tkn`) | 0.40 or later | 8 | `brew install tektoncd-cli` |
| Node.js | 18 or later | only to re-render slides | `brew install node` |

## Accounts

| Demo | Needs |
|---|---|
| 1 | A Red Hat login for the Lightwell console pages |
| 2 | A JFrog Platform instance with Artifactory and Xray (a cloud trial works), admin login |
| 3 | A GitHub account |
| 4 | The same GitHub account, after Demo 3 setup |
| 5 | None: Nexus Repository Community Edition runs locally in Podman |
| 6 | A GitLab.com account (Free), verified for CI, and a group you own |
| 7 | A GitHub account |
| 8 | A GitHub account, and an OpenShift cluster with cluster-admin (demo.redhat.com; it expires, so rerun the cluster setup on each new one) |

## Credentials

Credentials are only ever read from environment variables or prompted for without echo. Keep them in your shell session, not in files in this repo.

| Variable | Used by | What |
|---|---|---|
| `ART_URL` | Demo 2 | Your JFrog instance, for example `https://<your-instance>.jfrog.io` |
| `ART_USER` | Demo 2 | Your JFrog user |
| `ART_TOKEN` | Demo 2 | A JFrog access token, stored in the macOS Keychain and loaded with `artenv` (see [Demo 2 setup.md](../demos/01-artifact-repositories/artifactory-xray/setup.md)) |
| `NEXUS_URL`, `NEXUS_USER`, `NEXUS_PASSWORD` | Demo 5 | The local Nexus login; the password is stored in the macOS Keychain and loaded with `nexusenv` (see [Demo 5 setup.md](../demos/01-artifact-repositories/nexus/setup.md)) |
| `LW_USER`, `TOKEN` | Demos 2 and 5 with `MODE=prod` only | Lightwell registry service account, for the production feeds |

Demo 3's GitHub token goes straight into a repository secret (see [demos/02-remediation-techniques/github-plugin/setup.md](../demos/02-remediation-techniques/github-plugin/setup.md)). Demo 4 reuses it. Demo 7's Renovate token goes into the repository secret `RENOVATE_TOKEN` (see [demos/02-remediation-techniques/renovate/setup.md](../demos/02-remediation-techniques/renovate/setup.md)). Demo 6's GitLab token goes straight into a masked CI/CD variable (see [demos/02-remediation-techniques/gitlab-plugin/setup.md](../demos/02-remediation-techniques/gitlab-plugin/setup.md)). Demo 8's GitHub token goes into the Secret `lightwell-github-token` on the cluster (see [demos/02-remediation-techniques/tekton/setup.md](../demos/02-remediation-techniques/tekton/setup.md)).
