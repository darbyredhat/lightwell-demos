# Lightwell Bitbucket plugin

The Bitbucket Cloud version of the [Lightwell GitHub plugin](../lightwell-github-plugin/) and the [GitLab plugin](../lightwell-gitlab-plugin/): a custom pipeline in its own repo that scans an app repo's poms for libraries Lightwell covers and opens a pull request that switches them to Lightwell builds, with the CVEs each one fixes. Used by the [Bitbucket plugin demo](../../demos/02-remediation-techniques/bitbucket-plugin/).

| File | Role |
|---|---|
| `bitbucket-pipelines.yml` | **lightwell-remediate**: a custom pipeline, started by hand, with variables (target repo, dry run) |
| `lightwell/remediate.sh` | Clones the app, scans, pushes `lightwell/remediations`, opens the pull request |
| `lightwell/open_pr.py` | Opens or updates the pull request through the Bitbucket REST API |
| `app-pipelines.yml` | The app's `bitbucket-pipelines.yml`: `mvn verify` on pull requests and `main` |

The scanner, the CVE lookup, the pom edits, and the catalog are the GitHub plugin's, unchanged: `scan_poms.py`, `osv_cves.py`, `apply_bumps.py`, and `catalog.json` from [lightwell-github](../lightwell-github-plugin/lightwell-github/). `create-demo-repos.sh` copies them, and `pull_catalog.py`, into `lightwell/` in the plugin repo. Each run pulls the latest `catalog.json` from lightwell-demos `main` first, so all the plugins use the same catalog.

The pipeline needs one secured repository variable, `LIGHTWELL_TOKEN`: an Atlassian API token for Bitbucket with the scopes `read:repository:bitbucket`, `write:repository:bitbucket`, `read:pullrequest:bitbucket`, and `write:pullrequest:bitbucket`, from a user who can push to the app repo. Git uses it with the username `x-bitbucket-api-token-auth`; the REST API with bearer auth.
