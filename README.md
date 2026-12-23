# Lightwell Demos

Demos of [Red Hat Lightwell](https://console.redhat.com/lightwell): open source libraries rebuilt by Red Hat, with security fixes backported to the version you already run, and signed provenance and an SBOM for every build.

All demos use the **public Lightwell demo feeds**, so no Lightwell credentials are needed.

## Demos

The demos tell one story in three parts. Each part's folder is under `demos/`.

### 1. Getting started

| Demo | What it shows | Needs |
|---|---|---|
| [Lightwell walkthrough](demos/00-getting-started/lightwell-walkthrough/) | The catalog and its tiers, coverage of a real app, and verifying a binary with `cosign` | Red Hat login (console pages) |

### 2. Artifact repositories

| Demo | What it shows | Needs |
|---|---|---|
| [Artifactory and Xray](demos/01-artifact-repositories/artifactory-xray/) | Lightwell as a trusted upstream in JFrog Artifactory; Xray showing the Lightwell fix next to the upstream one. **Xray part paused until Q1 2027**; the Artifactory parts work | JFrog instance with Xray |
| [Nexus](demos/01-artifact-repositories/nexus-trivy/) | Lightwell as a trusted upstream in Sonatype Nexus Repository: the Artifactory parts of the Artifactory and Xray demo, for teams on Nexus | Podman (Nexus Community Edition runs locally) |

### 3. Remediation techniques

| Demo | What it shows | Needs |
|---|---|---|
| [Dependabot](demos/02-remediation-techniques/dependabot/) | Dependabot alerts flag the CVEs and recommend upgrades; the GitHub plugin fixes them with Lightwell builds, and the alerts are dismissed with Red Hat's advisory | GitHub account, the GitHub plugin demo's plugin repo |
| [GitHub plugin](demos/02-remediation-techniques/github-plugin/) | A GitHub Actions workflow opens a pull request that switches an app to Lightwell builds, with the CVEs fixed | GitHub account |
| [GitLab plugin](demos/02-remediation-techniques/gitlab-plugin/) | The GitLab version of the GitHub plugin demo: a pipeline opens a merge request that switches an app to Lightwell builds, with the CVEs fixed | GitLab.com account (Free) |
| [Renovate](demos/02-remediation-techniques/renovate/) | Renovate, with Red Hat's Lightwell preset, opens a pull request that moves an app to Lightwell builds; no custom plugin | GitHub account |
| [Tekton (OpenShift Pipelines)](demos/02-remediation-techniques/tekton/) | The GitHub plugin remediation run by OpenShift Pipelines: a pipeline opens the pull request on GitHub, and a webhook-triggered pipeline reports `mvn verify` as a check; no workflows in the app | GitHub account, OpenShift cluster (demo.redhat.com) |

Each demo is about 15 minutes, for a technical audience. They share one thread: the `payments-service` app and its **Woodstox 6.0.3** (CVE-2022-40152), fixed by the Lightwell build `6.0.3.rhlw-00001`. Present them in story order, or on their own. Set up the GitHub plugin demo before the Dependabot demo: Dependabot uses its plugin repo.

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
         02-remediation-techniques), with one folder per demo inside
apps/    demo applications (payments-service)
tools/   shared tooling (the Lightwell GitHub and GitLab plugins, the Xray sync tool)
docs/    setup and architecture
```

A new demo is a new folder in its part (for example `demos/02-remediation-techniques/<name>/`) plus a row in the table above.

## Credits

The demo app, the GitHub plugin, and the Xray sync tool are based on Anurag Saran's work; see [CREDITS.md](CREDITS.md).
