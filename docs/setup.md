# Setup

Tools each demo needs. Each demo's own `setup.md` covers its one-time steps.

| Tool | Version | Demos | Install (macOS) |
|---|---|---|---|
| Git | any recent | all | `xcode-select --install` |
| Python | 3.10 or later | walkthrough, Artifactory and Xray, Nexus, SonarQube reporting, Trivy scanning, Bitbucket plugin, Jenkins | `brew install python` |
| cosign | 2.x | walkthrough | `brew install cosign` |
| curl | any | walkthrough, Artifactory and Xray, Nexus, SonarQube reporting, Trivy scanning, Bitbucket plugin, Jenkins | preinstalled |
| Java (JDK) | 17 | Artifactory and Xray, Nexus, SonarQube reporting, Trivy scanning | `brew install openjdk@17` |
| Maven | 3.9 | Artifactory and Xray, Nexus, SonarQube reporting, Trivy scanning | `brew install maven` |
| Podman | 5 or later | Nexus and Trivy, SonarQube reporting, Trivy scanning, Jenkins | `brew install podman` |
| Trivy | 0.74.0 (pinned image) | Nexus and Trivy, SonarQube reporting, Trivy scanning | none: runs in Podman from `docker.io/aquasec/trivy:0.74.0` |
| SonarQube Community Build | 26.12 (pinned image) | SonarQube reporting | none: runs in Podman from `docker.io/library/sonarqube:26.12.0.136340-community` |
| Jenkins | 2.580.3 LTS (pinned image) | Jenkins | none: runs in Podman, built from `docker.io/jenkins/jenkins:2.580.3-lts-jdk21` by `start.sh` |
| GitHub CLI (`gh`) | 2.x | GitHub plugin, Dependabot, Snyk, Renovate, OpenRewrite, GitHub Copilot, Tekton, Jenkins, Argo CD | `brew install gh` |
| VS Code with GitHub Copilot | a current release | GitHub Copilot | `brew install --cask visual-studio-code` |
| Python | 3.7 or later | GitHub Copilot (the Lightwell Transform skill) | preinstalled on macOS, or `brew install python` |
| GitLab CLI (`glab`) | 1.x | GitLab plugin | `brew install glab` |
| jq | 1.7 or later | Trivy scanning | `brew install jq` |
| OpenShift CLI (`oc`) | 4.16 or later | Tekton, Argo CD; Nexus and Trivy, SonarQube reporting on OpenShift | `brew install openshift-cli` |
| Ansible (ansible-core) and the `kubernetes.core` collection | 2.16 or later; collection 7.0.0 | Argo CD; Nexus and Trivy, SonarQube reporting on OpenShift (see [ansible/README.md](../ansible/README.md)) | `brew install ansible` |
| Tekton CLI (`tkn`) | 0.40 or later | Tekton, Argo CD; optional for Nexus and Trivy, SonarQube reporting on OpenShift | `brew install tektoncd-cli` |
| Node.js | 18 or later | only to re-render slides | `brew install node` |

## Accounts

| Demo | Needs |
|---|---|
| Lightwell walkthrough | A Red Hat login for the Lightwell console pages |
| Artifactory and Xray | A JFrog Platform instance with Artifactory and Xray (a cloud trial works), admin login |
| GitHub plugin | A GitHub account |
| Dependabot | The same GitHub account, after the GitHub plugin demo setup |
| Snyk | A Snyk account (Free works), connected to the same GitHub account; after the GitHub plugin demo setup |
| Nexus and Trivy | None: Nexus Repository Community Edition and Trivy run locally in Podman |
| GitLab plugin | A GitLab.com account (Free), verified for CI, and a group you own |
| Bitbucket plugin | A Bitbucket Cloud account and a workspace you administer (Free: 50 build minutes a month) |
| Renovate | A GitHub account |
| OpenRewrite | A GitHub account |
| GitHub Copilot | A GitHub account with GitHub Copilot (any plan with agent mode) |
| SonarQube reporting | None: SonarQube Community Build and Trivy run locally in Podman |
| Tekton | A GitHub account, and an OpenShift cluster with cluster-admin (demo.redhat.com; it expires, so rerun the cluster setup on each new one) |
| Jenkins | A GitHub account, and the Nexus and Trivy demo's local Nexus |
| Argo CD | A GitHub account, and an OpenShift cluster with cluster-admin (demo.redhat.com; it expires, so rerun the playbook on each new one) |

## Credentials

Credentials are only ever read from environment variables or prompted for without echo. Keep them in your shell session, not in files in this repo.

| Variable | Used by | What |
|---|---|---|
| `ART_URL` | Artifactory and Xray | Your JFrog instance, for example `https://<your-instance>.jfrog.io` |
| `ART_USER` | Artifactory and Xray | Your JFrog user |
| `ART_TOKEN` | Artifactory and Xray | A JFrog access token, stored in the macOS Keychain and loaded with `artenv` (see [Artifactory and Xray setup.md](../demos/01-artifact-repositories/artifactory-xray/setup.md)) |
| `NEXUS_URL`, `NEXUS_USER`, `NEXUS_PASSWORD` | Nexus | The local Nexus login; the password is stored in the macOS Keychain and loaded with `nexusenv` (see [Nexus setup.md](../demos/01-artifact-repositories/nexus-trivy/setup.md)) |
| `CLOUDSMITH_WORKSPACE`, `CLOUDSMITH_USER`, `CLOUDSMITH_API_KEY` | Cloudsmith | Your Cloudsmith workspace and user slugs, and a personal API key stored in the macOS Keychain and loaded with `cloudsmithenv` (see [Cloudsmith setup.md](../demos/01-artifact-repositories/cloudsmith/setup.md)) |
| `SONAR_TOKEN` | SonarQube reporting | A token for the local SonarQube, printed once by `run-demo.sh start` and exported in your shell (see [SonarQube reporting setup.md](../demos/03-scanning/sonarqube-reporting/setup.md)) |
| `LW_USER`, `TOKEN` | Artifactory and Nexus demos with `MODE=prod` only | Lightwell registry service account, for the production feeds |

The GitHub plugin demo's GitHub token goes straight into a repository secret (see [demos/02-remediation-techniques/github-plugin/setup.md](../demos/02-remediation-techniques/github-plugin/setup.md)). The Dependabot and Snyk demos reuse it. The Renovate demo's Renovate token goes into the repository secret `RENOVATE_TOKEN` (see [demos/02-remediation-techniques/renovate/setup.md](../demos/02-remediation-techniques/renovate/setup.md)). The OpenRewrite demo's token goes into the repository secret `OPENREWRITE_TOKEN` (see [demos/02-remediation-techniques/openrewrite/setup.md](../demos/02-remediation-techniques/openrewrite/setup.md)). The GitLab plugin demo's GitLab token goes straight into a masked CI/CD variable (see [demos/02-remediation-techniques/gitlab-plugin/setup.md](../demos/02-remediation-techniques/gitlab-plugin/setup.md)). The Bitbucket plugin demo's setup token stays in the macOS Keychain (`bbenv`), and its pipeline token goes straight into a secured repository variable (see [demos/02-remediation-techniques/bitbucket-plugin/setup.md](../demos/02-remediation-techniques/bitbucket-plugin/setup.md)). The Tekton demo's GitHub token goes into the Secret `lightwell-github-token` on the cluster (see [demos/02-remediation-techniques/tekton/setup.md](../demos/02-remediation-techniques/tekton/setup.md)). The Jenkins demo's GitHub token stays in the macOS Keychain and reaches Jenkins as a Podman secret (see [demos/02-remediation-techniques/jenkins/setup.md](../demos/02-remediation-techniques/jenkins/setup.md)). The Argo CD demo's GitHub token goes into the Secret `lightwell-github-token` on the cluster, asked for by the playbook (see [demos/02-remediation-techniques/argocd/setup.md](../demos/02-remediation-techniques/argocd/setup.md)).
