# Dependabot demo setup (once per presenter)

This demo reuses the GitHub plugin demo's plugin repo and token, so do the [GitHub plugin demo setup](../github-plugin/setup.md) first. You need a GitHub account and the GitHub CLI (`gh`). Run every command from the repo root, with `export GITHUB_OWNER=<your-github-user>` set in the terminal.

No Dependabot configuration file, license or paid feature is needed: Dependabot alerts are free on every GitHub plan.

## 1. Create the demo repo

```sh
demos/02-remediation-techniques/dependabot/create-demo-repo.sh "$GITHUB_OWNER"
```

This creates one **public** repo, `GITHUB_OWNER/lightwell-demo-payments-dependabot`: a copy of [apps/payments-service](../../../apps/payments-service/) without the GitHub plugin demo's badge, tagged `demo-start`, with Dependabot alerts on and the `lightwell` label.

It also adds the workflow **Dependency submission** ([dependency-submission.yml](dependency-submission.yml)). GitHub's own `pom.xml` parsing doesn't resolve this pom's `${...}` version properties, so without it Dependabot sees no dependencies. The workflow runs Maven with GitHub's [Maven Dependency Submission Action](https://github.com/advanced-security/maven-dependency-submission-action) on every push to `main` and submits the resolved dependency tree.

The first run starts on push. The alerts appear a few minutes after it finishes: Security > Dependabot.

## 2. Let the plugin reach the repo

The plugin's workflow already lists `GITHUB_OWNER/lightwell-demo-payments-dependabot` as a target. Its token must also be allowed to write to the repo:

- **Fine-grained token:** GitHub > Settings > Developer settings > Fine-grained tokens > your token > Repository access: add `GITHUB_OWNER/lightwell-demo-payments-dependabot` (Contents and Pull requests stay Read and write). Editing the token keeps its value, so the secret doesn't change.
- **Classic token with the `repo` scope:** nothing to do; it covers all your repos.

## 3. Dry run

```sh
demos/02-remediation-techniques/dependabot/preflight.sh "$GITHUB_OWNER"
```

Expect all `OK`. Then rehearse once with [README.md](README.md): run the plugin, merge the PR, dismiss the alerts. Finish with `demos/02-remediation-techniques/dependabot/reset.sh "$GITHUB_OWNER"`.

## Updating the demo repo

The demo repo is a copy. If the app in this repo changes, delete the repo on GitHub (Settings > Danger Zone) and run `create-demo-repo.sh` again. If you change the plugin, update `GITHUB_OWNER/lightwell-demo-plugin` as described in the [GitHub plugin demo setup](../github-plugin/setup.md).
