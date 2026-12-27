# Snyk demo setup (once per presenter)

This demo reuses the GitHub plugin demo's plugin repo and token, so do the [GitHub plugin demo setup](../../02-remediation-techniques/github-plugin/setup.md) first. You need a GitHub account, the GitHub CLI (`gh`), and a Snyk account. Run every command from the repo root, with `export GITHUB_OWNER=<your-github-user>` set in the terminal.

The **Snyk Free plan** is enough: open source tests on public repos are unlimited. Free has no Snyk API, so the Snyk steps in the reset are done by hand (about 1 minute).

## 1. Create the demo repo

```sh
demos/03-scanning/snyk/create-demo-repo.sh "$GITHUB_OWNER"
```

This creates one **public** repo, `GITHUB_OWNER/lightwell-demo-payments-snyk`: a copy of [apps/payments-service](../../../apps/payments-service/) without the GitHub plugin demo's badge, tagged `demo-start`, with the `lightwell` label. It has the app's **Build** workflow (`mvn verify`) and no Snyk files.

## 2. Connect Snyk and import the repo

1. Sign up at [snyk.io](https://snyk.io) and choose **GitHub** as the integration.
2. Access permissions: **Public repositories only**. The demo repo is public; Snyk needs no access to private repos.
3. Automation settings:

   | Setting | Choice | Why |
   |---|---|---|
   | Pull Request Checks | On | Part 3 shows Snyk's check on the Lightwell pull request |
   | New Fix Pull Requests | Off | You open Snyk's fix pull request on camera (Part 2) |
   | Dependency Upgrade Pull Requests | Off | They'd clutter the repo |
   | Snyk Code | Off | Static analysis of the app's code; unrelated findings |

4. On GitHub's authorization page, click **Authorize snyk** without granting or requesting access for any organization.
5. In Snyk: **Projects** > **Add projects** > **GitHub** > `GITHUB_OWNER/lightwell-demo-payments-snyk` > **Import**.

Snyk reads `pom.xml` directly and resolves its `${...}` version properties; no Snyk workflow or CLI is needed. After the import, the repo has a Snyk webhook (preflight checks it), and the `pom.xml` project shows 118 issues (on 2026-12-26), including `woodstox-core@6.0.3` (1) and `json@20220320` (3).

## 3. Let the plugin reach the repo

The plugin's workflow ([lightwell-remediate.yml](../../../tools/lightwell-github-plugin/.github/workflows/lightwell-remediate.yml)) lists `GITHUB_OWNER/lightwell-demo-payments-snyk` as a target. If your plugin repo predates the Snyk demo, update that one file in `GITHUB_OWNER/lightwell-demo-plugin` (add the repo to `target_repo` options and to `ALL`, as in this repo's copy), rather than redeploying the whole plugin.

Its token must also be allowed to write to the repo:

- **Fine-grained token:** GitHub > Settings > Developer settings > Fine-grained tokens > your token > Repository access: add `GITHUB_OWNER/lightwell-demo-payments-snyk` (Contents and Pull requests stay Read and write).
- **Classic token with the `repo` scope:** nothing to do.

## 4. Dry run

```sh
demos/03-scanning/snyk/preflight.sh "$GITHUB_OWNER"
```

Expect all `OK`, then do the two `TODO` checks in Snyk. Rehearse once with [README.md](README.md), then reset (see [README.md](README.md#reset-before-and-after-each-run)).

## Updating the demo repo

The demo repo is a copy. If the app in this repo changes, delete the repo on GitHub (Settings > Danger Zone) and the project in Snyk (project Settings > Delete), then repeat steps 1 and 2.

## Verified (2026-12-26, Snyk Free)

- Import resolves the pom's version properties.
- Lightwell PR (2 lines): `mvn verify` and `security/snyk` green. Snyk's check passes because the PR adds no new issues: the same 4 issues move to the `.rhlw` versions.
- After merge and **Retest now**, `woodstox-core@6.0.3.rhlw-00001` (1) and `json@20220320.0.0.rhlw-00007` (3) are still flagged.
- Snyk's fix PR for SnakeYAML 2.0: `mvn verify` fails (`ConfigLoader.java:[21,30] no suitable constructor`), `security/snyk` passes.
- Ignore on Free: type, reason, expiry; no choice of path or version. An ignore made on the Lightwell build also hides the issue on upstream 6.0.3 after a revert and retest.
- Snyk API: 401 with personal access tokens (Free plan).
