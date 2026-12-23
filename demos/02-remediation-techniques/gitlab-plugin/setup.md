# GitLab plugin demo setup (once per presenter)

You need a GitLab.com account (Free works) and a group you own. No Lightwell credentials are needed for the public demo feeds. Run every command from the repo root.

## 1. Tools and login

- `glab` (GitLab CLI): `brew install glab`.
- Log in: `glab auth login`. Choose **gitlab.com**, sign in with a token or the web browser, and answer **yes** when asked to authenticate Git with your GitLab credentials.
- Python 3.10 or later and `git` (see [docs/setup.md](../../../docs/setup.md)).

## 2. Verify your account for CI

GitLab.com runs pipelines for free accounts on its shared runners only after you verify your identity (phone number or credit card; nothing is charged). Open any project's Build > Pipelines: if GitLab asks you to verify, do it there. The Free tier includes 400 compute minutes a month; one demo run uses about 5.

## 3. Token for the plugin

GitLab.com Free has no project or group access tokens, so the plugin uses a personal access token:

1. Avatar > **Edit profile** > **Access tokens** > **Add new token**.
2. Name `lightwell-demo-plugin`, an expiry date after your demo dates, scope **api** (it covers pushing the branch and opening the merge request).
3. Create, and copy the token. You paste it into the next step; don't save it anywhere else.

The token acts as you: merge requests show as opened by your user, with commits by `lightwell-bot`.

## 4. Create the projects

The projects get the group's visibility (private in a private group); the demo works either way.

```sh
demos/02-remediation-techniques/gitlab-plugin/create-demo-projects.sh lightwell-demos-group
```

| Result | Notes |
|---|---|
| `lightwell-demos-group/lightwell-demo-plugin` | `.gitlab-ci.yml`, `lightwell/remediate.sh`, `lightwell/open_mr.py`, plus the GitHub plugin's `scan_poms.py`, `osv_cves.py`, `apply_bumps.py`, `catalog.json` |
| `lightwell-demos-group/lightwell-demo-payments-service` | The app with `.gitlab-ci.yml`, tagged `demo-start`. Its first pipeline on `main` starts right away |
| Force push allowed on the app's `main` | `reset.sh` moves `main` back to `demo-start` |
| Label `lightwell` on the app | Added to each merge request |
| CI/CD variable `LIGHTWELL_TOKEN` on the plugin (masked, hidden) | The script asks for the token without echo |

To set or replace the token later: `glab variable set LIGHTWELL_TOKEN --masked --hidden -R lightwell-demos-group/lightwell-demo-plugin`, paste it, then press **Ctrl+D**. (For an existing variable, use `glab variable update` with the same flags.)

## 5. Dry run

1. Wait for the app's first pipeline to pass (app > Build > Pipelines).
2. Plugin > Build > Pipelines > **Run pipeline**, `dry_run` **true** > **Run pipeline**. Expect "Matches: 2" at the end of the job log, and no merge request.
3. Preflight:
   ```sh
   demos/02-remediation-techniques/gitlab-plugin/preflight.sh lightwell-demos-group
   ```

Expect all `OK`. Then rehearse once with [README.md](README.md), and run its Reset command.

## Catalog changes

Nothing to copy. Each plugin run pulls the latest catalog from this repo's `main` (`tools/lightwell-github-plugin/lightwell-github/catalog.json`) before scanning; the job log shows `Catalog pulled from ...`. Edit and push the catalog here, and the next GitHub plugin, Dependabot, GitLab plugin, or Tekton run uses it.

## Teardown (only when retiring the demo)

Delete both projects on GitLab (project > Settings > General > Advanced > **Delete project**), and revoke the token (Edit profile > Access tokens).
