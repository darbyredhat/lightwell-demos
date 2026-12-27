# Lightwell Demos

Demos of [Red Hat Lightwell](https://console.redhat.com/lightwell): open source libraries rebuilt by Red Hat, with security fixes backported to the version you already run, and signed provenance and an SBOM for every build.

All demos use the **public Lightwell demo feeds**, so no Lightwell credentials are needed.

## Demos

The demos tell one story in four parts: getting started, artifact repositories, remediation techniques, and scanning.

| Category | Demo | Type | Link |
| :--- | :--- | :--- | :--- |
| **Getting Started** | Lightwell Walkthrough | End-to-End | [lightwell-walkthrough](demos/00-getting-started/lightwell-walkthrough) |
| **Artifact Repositories** | Artifactory + Xray | Proxy / Upstream + Scanner | [artifactory-xray](demos/01-artifact-repositories/artifactory-xray) |
| **Artifact Repositories** | Sonatype Nexus + Trivy | Proxy / Upstream + Scanner | [nexus-trivy](demos/01-artifact-repositories/nexus-trivy) |
| **Artifact Repositories** | Cloudsmith | Upstream + Dependency Firewall | [cloudsmith](demos/01-artifact-repositories/cloudsmith) |
| **Remediation Techniques** | GitHub Plugin | CI/CD | [github-plugin](demos/02-remediation-techniques/github-plugin) |
| **Remediation Techniques** | GitLab Plugin | CI/CD | [gitlab-plugin](demos/02-remediation-techniques/gitlab-plugin) |
| **Remediation Techniques** | Bitbucket Plugin | CI/CD | [bitbucket-plugin](demos/02-remediation-techniques/bitbucket-plugin) |
| **Remediation Techniques** | Tekton | CI/CD | [tekton](demos/02-remediation-techniques/tekton) |
| **Remediation Techniques** | Jenkins | CI/CD | [jenkins](demos/02-remediation-techniques/jenkins) |
| **Remediation Techniques** | Argo CD | GitOps | [argocd](demos/02-remediation-techniques/argocd) |
| **Remediation Techniques** | Dependabot | Dependency Bot | [dependabot](demos/02-remediation-techniques/dependabot) |
| **Remediation Techniques** | Renovate | Dependency Bot | [renovate](demos/02-remediation-techniques/renovate) |
| **Remediation Techniques** | OpenRewrite | Refactoring Recipe | [openrewrite](demos/02-remediation-techniques/openrewrite) |
| **Remediation Techniques** | GitHub Copilot | AI Agent Skill | [github-copilot](demos/02-remediation-techniques/github-copilot) |
| **Scanning** | Trivy | Scanner | [trivy](demos/03-scanning/trivy) |
| **Scanning** | SonarQube Reporting | Quality Gate + Scanner | [sonarqube-reporting](demos/03-scanning/sonarqube-reporting) |
| **Scanning** | Snyk | Scanner + Pull Request Check | [snyk](demos/03-scanning/snyk) |

What each demo shows and needs:

| Demo | What it shows | Needs |
|---|---|---|
| Lightwell walkthrough | The catalog and its tiers, coverage of a real app, and verifying a binary with `cosign` | Red Hat login (console pages) |
| Artifactory + Xray | Lightwell as a trusted upstream in JFrog Artifactory; Xray showing the Lightwell fix next to the upstream one. **Xray part paused until Q1 2027**; the Artifactory parts work | JFrog instance with Xray |
| Nexus + Trivy | Lightwell as a trusted upstream in Sonatype Nexus Repository; Trivy scans before and after, and Lightwell's OSV advisories as OpenVEX clear the CVEs the Lightwell builds fix | Podman (Nexus Community Edition and Trivy run locally), or an OpenShift cluster ([Ansible](ansible/README.md)) |
| Cloudsmith | A Cloudsmith vulnerability policy quarantines the app's vulnerable XML and JSON parsers and the build fails with a 403; the Lightwell builds are blocked too, until a check verifies Red Hat's signed provenance and that Red Hat's advisories cover every reported CVE (an older Lightwell build stays out), and the build passes | Cloudsmith workspace (trial works), cosign |
| GitHub plugin | A GitHub Actions workflow opens a pull request that switches an app to Lightwell builds, with the CVEs fixed | GitHub account |
| GitLab plugin | The GitLab version of the GitHub plugin demo: a pipeline opens a merge request | GitLab.com account (Free) |
| Bitbucket plugin | The Bitbucket Cloud version of the GitHub plugin demo: a custom pipeline opens a pull request | Bitbucket Cloud account and workspace (Free) |
| Tekton | The GitHub plugin remediation run by OpenShift Pipelines; a webhook-triggered pipeline reports `mvn verify` as a required check | GitHub account, OpenShift cluster (demo.redhat.com) |
| Jenkins | The GitHub plugin remediation run by a Jenkins job; the app's own Jenkins build reports `mvn verify` through Nexus as a required check | GitHub account, Podman (Jenkins and Nexus run locally) |
| Argo CD | From pull request to production: the Tekton remediation and required check, then a merge builds the image, commits its tag to a GitOps repo, and Argo CD (OpenShift GitOps) rolls it out; the running pod reports the Lightwell builds | GitHub account, OpenShift cluster with cluster-admin ([Ansible](ansible/README.md)) |
| Dependabot | Dependabot alerts flag the CVEs; the GitHub plugin fixes them with Lightwell builds, and the alerts are dismissed with Red Hat's advisory | GitHub account, the GitHub plugin demo's plugin repo |
| Renovate | Renovate, with Red Hat's Lightwell preset, opens a pull request that moves an app to Lightwell builds; no custom plugin | GitHub account |
| OpenRewrite | An OpenRewrite recipe, run by a GitHub Actions workflow, rewrites the pom to Lightwell builds and opens a pull request; no custom code | GitHub account |
| GitHub Copilot | A plain-language request in VS Code; Copilot, with the Lightwell Transform agent skill, audits the pom, moves Woodstox to its Lightwell build, and opens a pull request | GitHub account with GitHub Copilot, VS Code |
| Trivy | Trivy finds the CVEs and recommends upgrades (one breaks the build); Lightwell builds fix them in the versions the app runs; Lightwell's advisories as OpenVEX clear exactly those CVEs, with `--show-suppressed` evidence, and nothing on the upstream versions | Podman (Trivy runs locally), and Nexus from the Nexus + Trivy demo's setup |
| SonarQube Reporting | Trivy findings imported into SonarQube fail the quality gate; Lightwell builds and Red Hat's OpenVEX make it pass, with no code changes | Podman (SonarQube Community Build and Trivy run locally), or an OpenShift cluster ([Ansible](ansible/README.md)) |
| Snyk | Snyk flags the CVEs and its fix pull request for SnakeYAML breaks the build; the GitHub plugin fixes Woodstox and org.json with Lightwell builds, the build and Snyk's check pass, and the still-flagged issues are ignored with Red Hat's advisory | Snyk account (Free works), GitHub account, the GitHub plugin demo's plugin repo |

Each demo is about 15 minutes, for a technical audience. They share one thread: the `payments-service` app and its **Woodstox 6.0.3** (CVE-2022-40152), fixed by the Lightwell build `6.0.3.rhlw-00001`. Present them in story order, or on their own. Set up the GitHub plugin demo before the Dependabot and Snyk demos: both use its plugin repo.

Each demo folder has the same files:

| File | When |
|---|---|
| `setup.md` | Once per presenter |
| `preflight.sh` | Before every presentation: prints `OK` or `FAIL` for each check |
| `README.md` | The presenter script: checklist, parts with what to show and say, reset, troubleshooting |
| `slides/` | During the demo: open `slides/index.html` for a slideshow of the opening slide (the three questions) and the recap slide (the results) |

## Quick start

```sh
git clone https://github.com/darbyredhat/lightwell-demos.git && cd lightwell-demos
git checkout $(git tag -l 'demo-*' | tail -1)     # latest known-good version
```

Then install the tools in [docs/setup.md](docs/setup.md) and follow the demo's `setup.md`. Run every command from the repo root.

## Layout

```
demos/   one folder per story part (00-getting-started, 01-artifact-repositories,
         02-remediation-techniques, 03-scanning), with one folder per demo inside
apps/    demo applications (payments-service)
tools/   shared tooling (the Lightwell GitHub, GitLab, and Bitbucket plugins, the Xray sync tool)
docs/    setup and architecture
```

A new demo is a new folder in its part (for example `demos/02-remediation-techniques/<name>/`) plus a row in the table above.

## Credits

The demo app, the GitHub plugin, and the Xray sync tool are based on Anurag Saran's work; see [CREDITS.md](CREDITS.md).
