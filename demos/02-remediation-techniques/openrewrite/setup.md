# OpenRewrite demo setup (once per presenter)

You need a GitHub account and `gh` logged in (see [docs/setup.md](../../../docs/setup.md)). No Lightwell credentials are needed for the public demo feeds, and no OpenRewrite install: the Maven plugin runs in GitHub Actions. Run every command from the repo root.

## 1. Token

The workflow needs a token to push its branch and open the pull request. Create a classic token:

1. GitHub > Settings > Developer settings > Personal access tokens > **Tokens (classic)** > **Generate new token (classic)**.
2. Note `lightwell-demo-openrewrite`, an expiry after your demo dates, scope **repo**.
3. Generate, and copy the token. You paste it into the next step; don't save it anywhere else.

The PR shows as opened by your user, with commits by `lightwell-bot`.

## 2. Create the repo

```sh
demos/02-remediation-techniques/openrewrite/create-demo-repo.sh "$GITHUB_OWNER"
```

| Result | Notes |
|---|---|
| `GITHUB_OWNER/lightwell-demo-payments-openrewrite` (public) | payments-service without the GitHub plugin demo's badge, tagged `demo-start` |
| `rewrite.yml` | From [rewrite.yml](rewrite.yml): the recipe `com.redhat.lightwell.demo.LightwellBuilds` |
| `.github/workflows/openrewrite.yml` | From [openrewrite.yml](openrewrite.yml): runs `rewrite-maven-plugin` 6.46.1 on demand and opens the PR |
| `.github/workflows/build.yml` | The app's CI (`mvn verify`), unchanged |
| Label `lightwell` | Added to the PR |
| Secret `OPENREWRITE_TOKEN` | The script asks for the token without echo |

To set or replace the token later: `gh secret set OPENREWRITE_TOKEN -R "$GITHUB_OWNER/lightwell-demo-payments-openrewrite"`, then paste it.

## 3. Dry run

```sh
demos/02-remediation-techniques/openrewrite/preflight.sh "$GITHUB_OWNER"
```

Expect all `OK`. Then rehearse once with [README.md](README.md) (run, PR, merge), and run its Reset command.

## Why these settings

| Setting | Why |
|---|---|
| `UpgradeDependencyVersion` with `versionPattern: '\.rhlw-\d+'` | Keeps the upstream version (`newVersion`) and picks the newest Lightwell build of it from the feed, so a new build on the feed is picked up without editing the recipe |
| No repository in the recipe | OpenRewrite looks up versions on the repositories the pom declares, which are already the public Lightwell demo feeds |
| org.json `newVersion: 20220320.0.0` | Lightwell publishes org.json `20220320` as `20220320.0.0.rhlw-NNNNN` |
| spring-core left out | Its Lightwell build needs `spring-jcl 5.3.18.rhlw-00010`, which isn't on the public demo feed |
| A classic token, not `GITHUB_TOKEN` | GitHub doesn't start other workflows for a PR opened with `GITHUB_TOKEN`, so Build wouldn't run on it |
| `add-paths: pom.xml` | Only the pom goes into the PR, never build output or other files |
| Plugin and action versions pinned | The demo behaves the same on every run |

## Teardown (only when retiring the demo)

Delete the repo on GitHub (Settings > General > Delete this repository), and delete the token (Developer settings > Personal access tokens).
