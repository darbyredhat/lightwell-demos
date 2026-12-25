# Jenkins demo setup

You need a GitHub account with `gh` logged in (see [docs/setup.md](../../../docs/setup.md)), Podman, and the Nexus + Trivy demo's Nexus set up ([its setup.md](../../01-artifact-repositories/nexus-trivy/setup.md), steps 1 to 4: `start-nexus.sh`, `nexusenv`, `setup-repos.sh`). No Lightwell credentials are needed for the public demo feeds. Run every command from the repo root.

| Step | When |
|---|---|
| 1. Podman memory, 2. Token, 3. Create the repo | Once per presenter |
| 4. Start Jenkins | Before each demo day (safe to rerun), and after changing anything in this folder |
| 5. Preflight, 6. Rehearsal | Before each demo day |

## 1. Podman memory

Nexus and Jenkins run side by side, about 2.3 GB and 1.5 GB. Give the Podman machine 8 GB (it restarts, which stops running containers):

```sh
podman machine stop && podman machine set --memory 8192 && podman machine start
demos/01-artifact-repositories/nexus-trivy/start-nexus.sh
```

## 2. Token

Jenkins needs a token to push `lightwell/remediations`, open the pull request, scan the repo, and post the `jenkins/mvn-verify` status. Create a classic token:

1. GitHub > Settings > Developer settings > Personal access tokens > **Tokens (classic)** > **Generate new token (classic)**.
2. Note `lightwell-demo-jenkins`, an expiry after your demo dates, scope **repo**.
3. Generate, copy the token, and store it in the Keychain (it asks twice, input hidden):

```sh
security add-generic-password -a "$USER" -s lightwell-jenkins-github-token -w
```

To replace it later, add `-U` to that command, then rerun `start.sh`. `preflight.sh` prints the token's expiry date.

## 3. Create the repo

```sh
demos/02-remediation-techniques/jenkins/create-demo-repo.sh "$GITHUB_OWNER"
```

| Result | Notes |
|---|---|
| `GITHUB_OWNER/lightwell-demo-payments-jenkins` (public) | payments-service with a [Jenkinsfile](app/Jenkinsfile) and no `.github` (no workflows, no badge), tagged `demo-start` |
| Label `lightwell` | Added to the PR |
| Ruleset `lightwell-demo-required-check` | `jenkins/mvn-verify` required on `main`, no bypass. `reset.sh` turns it off only while it moves `main` back |

## 4. Start Jenkins

```sh
nexusenv
demos/02-remediation-techniques/jenkins/start.sh "$GITHUB_OWNER"
```

The first run builds the image (a few minutes). Later runs take about 30 seconds.

| Result | Notes |
|---|---|
| Image `localhost/lightwell-jenkins` | Jenkins LTS (JDK 21), Maven, Python 3, the plugins in [container/plugins.txt](container/plugins.txt), and the Lightwell scripts in `/opt/lightwell` |
| Container `lightwell-jenkins` on http://localhost:8090 | Recreated on each run; volume `lightwell-jenkins-home` keeps the build history and the Maven cache |
| Jobs `lightwell-remediate` and `payments-service` | From [container/jobs.groovy](container/jobs.groovy) (Configuration as Code, [container/casc.yaml](container/casc.yaml)) |
| Keychain `lightwell-jenkins-admin-password` | Created on the first run. Log in as `admin`; copy it with `security find-generic-password -a "$USER" -s lightwell-jenkins-admin-password -w \| pbcopy` |
| Nexus user `lightwell-jenkins`, role `lightwell-ci-read` | Read-only on `acmebank_java_repo`; password in Keychain `lightwell-jenkins-nexus-password` |
| Podman secrets | The GitHub token, the admin password, and the Nexus password, from the Keychain |

Within a minute, `payments-service` scans GitHub and builds `main`: about 5 minutes the first time, as Maven fills the cache through Nexus, then seconds.

## 5. Preflight (includes the dry runs)

```sh
demos/02-remediation-techniques/jenkins/preflight.sh "$GITHUB_OWNER"
```

Expect all `OK`. Besides the read-only checks, it starts two dry runs of `lightwell-remediate` (no push, no pull request) and expects `Matches: 2` from each: on the demo repo (the catalog still matches the public feed, which changes without notice) and on `GITHUB_OWNER/lightwell-demo-payments-tekton` (the second repo in Part 2 of the README; reset it with the Tekton demo's `reset.sh` if it fails).

## 6. Rehearsal

Rehearse once with [README.md](README.md) (run, PR, check, merge), then reset. It leaves a green `payments-service` PR build as the backup (see the README's "If a run stalls").

Then capture the failing check for questions (once per presenter; keep the screenshot outside the repo). Open a pull request with a Lightwell version that doesn't exist:

```sh
gh repo clone "$GITHUB_OWNER/lightwell-demo-payments-jenkins" /tmp/lw-jenkins-fail -- -q
cd /tmp/lw-jenkins-fail && git switch -c demo-failing-check
sed -i '' 's|<woodstox.version>6.0.3</woodstox.version>|<woodstox.version>6.0.3.rhlw-99999</woodstox.version>|' pom.xml
git commit -qam "Use a woodstox-core build that doesn't exist" && git push -q origin demo-failing-check
gh pr create --fill --head demo-failing-check && cd - && rm -rf /tmp/lw-jenkins-fail
```

Within about a minute, `jenkins/mvn-verify` turns red ("This commit cannot be built") and Merge is blocked: screenshot the checks box. Then delete the branch and reset (reset closes the PR):

```sh
gh api -X DELETE "repos/$GITHUB_OWNER/lightwell-demo-payments-jenkins/git/refs/heads/demo-failing-check"
demos/02-remediation-techniques/jenkins/reset.sh "$GITHUB_OWNER"
```

## Why it's built this way

| Choice | Why |
|---|---|
| Jenkins in Podman beside Nexus | Runs on a laptop with no cluster or public URL; builds read through the company repository, as most Jenkins shops do |
| Configuration as Code and Job DSL, no setup wizard | `start.sh` gives the same Jenkins every time; the jobs are files you can show |
| Lightwell scripts baked into the image | The same `scan_poms.py`, `apply_bumps.py`, and catalog as the GitHub plugin and Tekton demos, fixed at build time so nothing changes while you present; `pull_catalog.py` keeps the catalog current |
| Notify CI starts the `payments-service` scan, and it also polls every minute | GitHub can't reach a laptop with a webhook. The last stage of `lightwell-remediate` does a webhook's job, so the check starts within seconds; polling is the fallback. In production, add the webhook |
| A `Jenkinsfile` in the app repo | That's how Jenkins teams already build; Lightwell adds a platform job and changes nothing in the app's CI |
| Status context `jenkins/mvn-verify` | Set by the GitHub Branch Source notification context trait, so the required check has a short, stable name |
| Required check by a ruleset with no bypass | The Merge button stays blocked until `jenkins/mvn-verify` passes |
| A read-only Nexus user for Jenkins | CI never holds the Nexus admin password |
| Secrets as Podman secrets from the Keychain | Nothing in the repo, the image, or a command line; Configuration as Code reads them from `/run/secrets` |
| Token in an HTTP header through environment config | It never lands in `.git/config` or on a command line |
| Builds on the controller, no agents | Fine for a one-person demo; production runs builds on agents |
| Short Scan log, full report in the pull request | The audience reads one line per update on screen; the diffs and CVE table are in the PR |
| Header notices turned off (updates, security warnings, proxy, Java version) | No red badges on camera. The image pins Jenkins and its plugins, so check for updates yourself when you change the pins |

## Verified

2026-12-24, on a Podman machine with 8 GB:

- `start.sh` (first build a few minutes, later runs about 10 seconds) and preflight all `OK`.
- `main` built through Nexus: about 5 minutes cold, then seconds.
- `lightwell-remediate`: dry run `Matches: 2`; a real run opened the PR, a rerun updated the same PR.
- `jenkins/mvn-verify`: Merge blocked until it was green; merge, `reset.sh`, preflight again.
- Failing check (`6.0.3.rhlw-99999`): red, "This commit cannot be built", Merge blocked.

## Teardown

```sh
demos/02-remediation-techniques/jenkins/teardown.sh
```

It removes the container, volume, image, and Podman secrets. To retire the demo, also delete the repo on GitHub (Settings > General > Delete this repository), the token (Developer settings > Personal access tokens), the Keychain items (`security delete-generic-password -s lightwell-jenkins-github-token`, and the same for `lightwell-jenkins-admin-password` and `lightwell-jenkins-nexus-password`), and the Nexus user `lightwell-jenkins` (Nexus > Settings > Security > Users).
