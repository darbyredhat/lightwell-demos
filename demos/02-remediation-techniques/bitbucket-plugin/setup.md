# Bitbucket plugin demo setup (once per presenter)

You need a Bitbucket Cloud account with two-step verification turned on (Bitbucket won't enable Pipelines without it). Use Bitbucket's own setting, not the Atlassian account page, which is locked for single sign-on accounts: avatar > **Account settings** > **Security** > **Two-step verification** (https://bitbucket.org/account/settings/two-step-verification/manage), then confirm through the email it sends, and a workspace you administer (Free works). No Lightwell credentials are needed for the public demo feeds. Run every command from the repo root.

## 1. Tools

`git`, `curl`, and Python 3.10 or later (see [docs/setup.md](../../../docs/setup.md)). Bitbucket has no official CLI; the scripts call its REST API with `curl`.

## 2. Two API tokens

Bitbucket retired app passwords in 2026; both tokens are Atlassian API tokens with scopes. Create them at [id.atlassian.com](https://id.atlassian.com/manage-profile/security/api-tokens) > **Create API token with scopes** > app **Bitbucket**. Pick an expiry after your demo dates (one year at most), and copy each token when it's shown.

| Token | Name | Scopes | Where it lives |
|---|---|---|---|
| Setup | `lightwell-demo-setup` | `read:workspace:bitbucket`, `read:project:bitbucket`, `admin:project:bitbucket`, `read:repository:bitbucket`, `write:repository:bitbucket`, `admin:repository:bitbucket`, `read:pullrequest:bitbucket`, `write:pullrequest:bitbucket`, `read:pipeline:bitbucket`, `write:pipeline:bitbucket`, `admin:pipeline:bitbucket` | Your macOS Keychain; used by the scripts on your laptop |
| Pipeline | `lightwell-demo-plugin` | `read:repository:bitbucket`, `write:repository:bitbucket`, `read:pullrequest:bitbucket`, `write:pullrequest:bitbucket` | A secured variable on the plugin repo, nothing else |

Two tokens keep the one stored in Bitbucket narrow: the pipeline can push a branch and open pull requests, nothing more. Both act as you: pull requests show you as the author, with commits by `lightwell-bot`.

Store the setup token in the Keychain (paste it at the prompt; input is hidden):

```sh
printf 'Setup token: '; read -rs TOKEN; echo
printf 'add-generic-password -U -a "%s" -s lightwell-bitbucket-api-token -w "%s"\n' "$USER" "$TOKEN" | security -i
unset TOKEN
```

Don't use `security add-generic-password ... -w` with its own prompt: it cuts input at 128 characters, and API tokens are longer. Piping the command to `security -i` keeps the full token out of the process list.

Add this function to `~/.zshrc`, then open a new terminal:

```sh
bbenv() {
  export BITBUCKET_API_TOKEN="$(security find-generic-password -a "$USER" -s lightwell-bitbucket-api-token -w)"
  [ -n "$BITBUCKET_API_TOKEN" ] && echo "Bitbucket setup token loaded" || echo "Bitbucket setup token not found in the Keychain" >&2
}
```

Run `bbenv` in the demo terminal. Don't save either token in `~/.zshrc`, a file in this repo, or IDE terminal settings.

## 3. Create the repos

```sh
bbenv
demos/02-remediation-techniques/bitbucket-plugin/create-demo-repos.sh darbyredhat
```

At the end, it asks for the pipeline token (input hidden).

| Result | Notes |
|---|---|
| Project `LWD` (Lightwell Demos) | Created if missing, private |
| `darbyredhat/lightwell-demo-plugin` | `bitbucket-pipelines.yml`, `lightwell/remediate.sh`, `lightwell/open_pr.py`, plus the GitHub plugin's `scan_poms.py`, `osv_cves.py`, `apply_bumps.py`, `catalog.json` |
| `darbyredhat/lightwell-demo-payments-service` | The app with `bitbucket-pipelines.yml`, tagged `demo-start`. Its first pipeline on `main` starts right away |
| Pipelines enabled on both repos | Bitbucket starts with Pipelines off |
| Secured variable `LIGHTWELL_TOKEN` on the plugin | Masked in logs; nobody can read it back |

Both repos are private. `reset.sh` force-pushes the app's `main`; new Bitbucket repos have no branch restrictions, so that works. If you add a restriction on `main` later, allow force pushes for yourself.

To set or replace the pipeline token later: plugin repo > **Repository settings** > **Repository variables**: delete `LIGHTWELL_TOKEN`, then add it again with **Secured** checked.

## 4. Build minutes

Bitbucket Free includes 50 build minutes a month for the workspace. One demo run uses about 5: the plugin run (about 1 minute), `mvn verify` on the pull request (about 2), and on `main` after the merge or a reset (about 2). Check usage in Workspace settings > **Plan details**. For many rehearsals, Standard (2,500 minutes) removes the worry.

## 5. Dry run

1. Wait for the app's first pipeline to pass (app > **Pipelines**).
2. Plugin > **Pipelines** > **Run pipeline**: branch `main`, pipeline `custom: lightwell-remediate`, `DRY_RUN` **true** > **Run**. Expect "Matches: 2" at the end of the log, and no pull request.
3. Preflight:
   ```sh
   demos/02-remediation-techniques/bitbucket-plugin/preflight.sh darbyredhat
   ```

Expect all `OK`. Then rehearse once with [README.md](README.md), and run its Reset command.

## Catalog changes

Nothing to copy. Each plugin run pulls the latest catalog from this repo's `main` (`tools/lightwell-github-plugin/lightwell-github/catalog.json`) before scanning; the log shows `Catalog pulled from ...`.

## Teardown (only when retiring the demo)

Delete both repos on Bitbucket (repo > **Repository settings** > **Delete repository**), and the `LWD` project if it's empty. Revoke both tokens at id.atlassian.com, and remove the setup token from the Keychain: `security delete-generic-password -a "$USER" -s lightwell-bitbucket-api-token`.
