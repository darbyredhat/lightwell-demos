# Lightwell GitLab plugin

The GitLab version of the [Lightwell GitHub plugin](../lightwell-github-plugin/): a pipeline in its own project that scans an app project's poms for libraries Lightwell covers and opens a merge request that switches them to Lightwell builds, with the CVEs each one fixes. Used by the [GitLab plugin demo](../../demos/02-remediation-techniques/gitlab-plugin/).

| File | Role |
|---|---|
| `.gitlab-ci.yml` | **Lightwell Remediate**: a manual pipeline with a Run pipeline form (target project, dry run) |
| `lightwell/remediate.sh` | Clones the app, scans, pushes `lightwell/remediations`, opens the merge request |
| `lightwell/open_mr.py` | Opens or updates the merge request through the GitLab REST API |
| `app-ci.yml` | The app's `.gitlab-ci.yml`: `mvn verify` on merge requests and `main` |

The scanner, the CVE lookup, the pom edits, and the catalog are the GitHub plugin's, unchanged: `scan_poms.py`, `osv_cves.py`, `apply_bumps.py`, and `catalog.json` from [lightwell-github](../lightwell-github-plugin/lightwell-github/). `create-demo-projects.sh` copies them, and `pull_catalog.py`, into `lightwell/` in the plugin project. Each run pulls the latest `catalog.json` from lightwell-demos `main` first, so both plugins always use the same catalog.

The pipeline needs one masked CI/CD variable, `LIGHTWELL_TOKEN`: a GitLab personal access token with `api` scope from a user who can push to the app project.
