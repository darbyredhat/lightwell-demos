# Renovate demo setup (once per presenter)

You need a GitHub account and `gh` logged in (see [docs/setup.md](../../../docs/setup.md)). No Lightwell credentials are needed for the public demo feeds, and no Renovate install: it runs in GitHub Actions. Run every command from the repo root.

## 1. Token

Renovate needs a token to push its branch and open the pull request. Create a classic token:

1. GitHub > Settings > Developer settings > Personal access tokens > **Tokens (classic)** > **Generate new token (classic)**.
2. Note `lightwell-demo-renovate`, an expiry after your demo dates, scope **repo**.
3. Generate, and copy the token. You paste it into the next step; don't save it anywhere else.

The PR shows as opened by your user, with commits by `lightwell-bot`.

## 2. Create the repo

```sh
demos/02-remediation-techniques/renovate/create-demo-repo.sh "$GITHUB_OWNER"
```

| Result | Notes |
|---|---|
| `GITHUB_OWNER/lightwell-demo-payments-renovate` (public) | payments-service without the GitHub plugin demo's badge, tagged `demo-start` |
| `pom.xml` annotations | A `<!-- renovate: depName=... -->` comment above each version property ([annotate-pom.py](annotate-pom.py)) |
| `renovate.json` | From [renovate.json](renovate.json): Red Hat's preset, the public feed, one grouped PR |
| `.github/workflows/renovate.yml` | From [renovate.yml](renovate.yml): runs Renovate 45.49.3 on demand |
| Label `lightwell` | Added to the PR |
| Secret `RENOVATE_TOKEN` | The script asks for the token without echo |

To set or replace the token later: `gh secret set RENOVATE_TOKEN -R "$GITHUB_OWNER/lightwell-demo-payments-renovate"`, then paste it.

## 3. Dry run

```sh
demos/02-remediation-techniques/renovate/preflight.sh "$GITHUB_OWNER"
```

Expect all `OK`. Then rehearse once with [README.md](README.md) (run, PR, merge), and run its Reset command.

## Why these settings

| Setting | Why |
|---|---|
| Annotations in the pom | The preset only reads literal `<version>` values; this pom uses properties |
| Preset pinned to `#1.0.2` | The preset repo's tags have no `v` prefix |
| `registryUrls`: the public demo feed | The preset's default is the production Lightwell feed, which needs credentials |
| Literal versions skipped | The preset would also look up plugins and test libraries on the Lightwell feed |
| spring-core skipped | Its Lightwell build needs `spring-jcl 5.3.18.rhlw-00010`, which isn't on the public demo feed |
| `separateMajorMinor: false`, `prBodyColumns` | The preset counts the Lightwell build number as a major version; this keeps "major" out of the branch name and the PR |
| `prHourlyLimit: 0`, `prConcurrentLimit: 0` | Renovate's default of 2 new PRs an hour blocks repeated rehearsals |
| `suppressNotifications: dependencyLookupWarnings` | Libraries without a build on the demo feed would add a warning box to the PR; the run log still lists them |
| No `osvVulnerabilityAlerts` | osv.dev doesn't have Red Hat's Lightwell advisories, so it adds nothing for Lightwell builds |

## Teardown (only when retiring the demo)

Delete the repo on GitHub (Settings > General > Delete this repository), and delete the token (Developer settings > Personal access tokens).
