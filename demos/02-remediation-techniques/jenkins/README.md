# Lightwell in Jenkins

**First time?** Do [setup.md](setup.md). Run every command from the repo root.

- **Length:** about 12 minutes.
- **Audience:** technical, platform teams that run Jenkins.
- **Story:** the app already builds in Jenkins. The platform adds one job, `lightwell-remediate`, that scans an app on GitHub and opens a pull request moving it to Lightwell builds, with the CVEs fixed. The app's own Jenkins build (its `Jenkinsfile`, unchanged) picks up the pull request, builds the Lightwell versions through the company's Nexus, and reports `jenkins/mvn-verify`, a required check, so nothing merges until it passes. The scripts are the same as in the GitHub plugin and Tekton demos.
- **Credentials:** a classic GitHub token with `repo` scope, in the macOS Keychain and passed to Jenkins as a Podman secret. No Lightwell credentials (public demo feeds, through Nexus).
- **Runs on:** your laptop: Jenkins (http://localhost:8090) and Nexus (http://localhost:8081) in Podman.
- **Repo:** `GITHUB_OWNER/lightwell-demo-payments-jenkins`, created from [apps/payments-service](../../../apps/payments-service/) by `create-demo-repo.sh`, with a [Jenkinsfile](app/Jenkinsfile).
- **Last verified:** 2026-12-24 (preflight 13/13; dry run `Matches: 2`; real run opened the PR; the check went pending about 40 seconds later and green about 15 seconds after that, with Merge blocked until then; a rerun updated the same PR; merge, reset, and the failing check).

| Part | Time | What the audience sees |
|---|---|---|
| 1. Kick off, and the setup | 3 min | `lightwell-remediate` starts; while it runs, the two jobs and the app's Jenkinsfile |
| 2. The pull request | 4 min | The finished build, then the PR: two version changes and the CVE table |
| 3. The gate, and merge | 4 min | `jenkins/mvn-verify` (Required) turns green, Merge unblocks, merge |
| 4. Wrap-up | 1 min | Recap slide: one job for every repo |

```
GitHub: GITHUB_OWNER/lightwell-demo-payments-jenkins (Jenkinsfile; ruleset: jenkins/mvn-verify required on main)
   ^ pull request                ^ commit status jenkins/mvn-verify     | polled every minute
   |                             |                                      v
Jenkins in Podman (localhost:8090)
  lightwell-remediate (started by hand)        payments-service (multibranch: main and pull requests)
    Fetch app > Scan > Push branch > Open PR     mvn verify from the app's Jenkinsfile
                                                   |
                                                   v
                                   Nexus in Podman: acmebank_java_repo (Lightwell feeds, then Maven Central)
```

---

## Before the demo

- [ ] `GITHUB_OWNER` set in the demo terminal (see the [GitHub plugin demo](../github-plugin/README.md#before-the-demo)).
- [ ] Nexus and Jenkins running (Jenkins rebuilds only what changed):
  ```sh
  demos/01-artifact-repositories/nexus-trivy/start-nexus.sh
  nexusenv
  demos/02-remediation-techniques/jenkins/start.sh "$GITHUB_OWNER"
  ```
- [ ] Rehearsal done ([setup.md, step 6](setup.md#6-rehearsal)): it warms the Maven cache and leaves the backup builds.
- [ ] Catalog still matches the public feed (the feed changes without notice): `lightwell-remediate` > **Build with Parameters** with `DRY_RUN` checked ends the Scan stage with `Matches: 2`.
- [ ] Reset done and preflight passes (all `OK`; it also prints the token's expiry):
  ```sh
  demos/02-remediation-techniques/jenkins/reset.sh "$GITHUB_OWNER"
  demos/02-remediation-techniques/jenkins/preflight.sh "$GITHUB_OWNER"
  ```
- [ ] Logged in to Jenkins as `admin` (password: `security find-generic-password -a "$USER" -s lightwell-jenkins-admin-password -w | pbcopy`).
- [ ] Browser tabs open:
  - The slideshow: [slides/index.html](slides/index.html)
  - http://localhost:8090/job/lightwell-remediate/
  - http://localhost:8090/job/payments-service/
  - `https://github.com/GITHUB_OWNER/lightwell-demo-payments-jenkins`
  - `https://github.com/GITHUB_OWNER/lightwell-demo-payments-jenkins/pulls`
- [ ] For questions: the failing-check screenshot from [setup.md, step 6](setup.md#6-rehearsal).

---

## Part 1: Kick off, and the setup (3 min)

**Show:** the opening slide (press F for full screen). Leave it up for about 20 seconds.

> "Most of you still run Jenkins, and your apps already build there. Today the platform finds the libraries in an app that have Lightwell builds with the CVEs fixed, opens the pull request, and the app's existing build proves it works. Let's start it first."

If the audience saw the GitHub plugin or Tekton demo, add: "Same scripts and the same pull request; this time Jenkins runs them."

**Do:** Jenkins > `lightwell-remediate` > **Build with Parameters** > **Build** (leave `DRY_RUN` unchecked).

**Show:** while it runs (about 10 seconds), the build's stages: Fetch app, Scan, Push branch, Open pull request. Point at **Parameters**: `TARGET_REPO`.

> "This is the only setting per app. In production a schedule runs this job for every repo on a list."

**Show:** the app repo (the GitHub tab): the `Jenkinsfile`, one stage, `mvn verify`.

> "This is the app team's build, as it was before Lightwell. We don't touch it."

**Show:** Jenkins > `payments-service`: the multibranch job, with `main` green.

> "Jenkins builds main and every pull request with that Jenkinsfile, and reports back to GitHub. All downloads go through the company's Nexus, the same repository the Nexus demo set up."

**Presenter notes:**

| Job | Started by | What it does |
|---|---|---|
| `lightwell-remediate` | A person, or a schedule in production | Clones the app, scans the poms against the Lightwell catalog, pushes `lightwell/remediations`, opens the PR |
| `payments-service` | Jenkins, polling GitHub every minute (a webhook in production) | Runs the app's `Jenkinsfile` on `main` and each PR; reports `jenkins/mvn-verify` pending, then success or failure |

- Both jobs are defined as code: [container/jobs.groovy](container/jobs.groovy) (Job DSL) and [container/casc.yaml](container/casc.yaml) (Configuration as Code). [lightwell-remediate.Jenkinsfile](lightwell-remediate.Jenkinsfile) is the platform job's pipeline.
- Maven settings for every job point at `acmebank_java_repo` on Nexus, with a read-only user, so the app's pom and Jenkinsfile stay unchanged.

---

## Part 2: The pull request (4 min)

**Show:** back on the `lightwell-remediate` build: all four stages green. Open **Console Output**.

Expected: `Catalog pulled from ...`, the report with two diffs (org.json, woodstox-core), `Available library updates: 2`, `Pushed lightwell/remediations`, and `Opened PR: https://github.com/...`.

> "Two Lightwell builds match this app. The job pushed a branch and opened the pull request."

**Show:** the PR **chore(deps): remediate 2 dependencies to Lightwell builds** (label `lightwell`, commits by `lightwell-bot`). The summary links back to the Jenkins build.

| Library | Change | CVEs fixed |
|---|---|---|
| org.json:json | `20220320` to `20220320.0.0.rhlw-00007` | CVE-2022-45688, CVE-2023-5072, CVE-2026-59171 |
| com.fasterxml.woodstox:woodstox-core | `6.0.3` to `6.0.3.rhlw-00001` | CVE-2022-40152 |

**Show:** Files changed: two lines in `pom.xml`.

> "A drop-in change a reviewer can read in seconds: same library, same version line, a Lightwell build with the fixes."

---

## Part 3: The gate, and merge (4 min)

**Show:** the checks box at the bottom of the PR: **jenkins/mvn-verify** marked **Required**, and Merge blocked. If the check hasn't appeared yet, Jenkins > `payments-service` > **Scan Repository Now**.

> "Jenkins found the new pull request and is building it with the Lightwell versions now. The platform made this check required, so nothing merges until it passes."

**Show:** click **Details**: it opens the PR build in Jenkins (`payments-service` > Pull Requests > `PR-1`). Show the console: Maven builds with the Lightwell versions from `acmebank_java_repo` (the shade step lists `json-20220320.0.0.rhlw-00007` and `woodstox-core-6.0.3.rhlw-00001`) and the 9 tests pass. Jenkins finds the PR within a minute, and with the cache warm the build takes about 15 seconds.

**Do:** back on the PR, once the check is green, merge.

> "A person reviewed it, the app's own build proved it, and only then could it merge. The developer never left GitHub."

**Presenter notes:**
- The check is a GitHub commit status set by the GitHub Branch Source plugin: `pending` when the build is scheduled, then `success`, or `error` ("This commit cannot be built") when the build fails.
- The ruleset `lightwell-demo-required-check` has no bypass, so even the repo owner can't merge early.
- Run `lightwell-remediate` again while the PR is open: it updates the same PR, and the next scan builds the new commit.

---

## Part 4: Wrap-up (1 min)

**Show:** the recap slide: press the right arrow in the slideshow (or open [slides/index.html#2](slides/index.html#2)).

> "One Jenkins job, owned by the platform, for every repo. Developers get a pull request and a required check from the build they already have. And it's the same Lightwell scanner and catalog whether you run GitHub Actions, GitLab, Tekton, or Jenkins."

---

## Questions to expect

| Question | Answer |
|---|---|
| Why polling, not a webhook? | Jenkins runs on this laptop, which GitHub can't reach. In production, add the GitHub webhook; Jenkins builds within seconds and keeps polling as a fallback. |
| What if the build fails? | The PR build fails, `jenkins/mvn-verify` turns red ("This commit cannot be built"), and Merge stays blocked. Show the screenshot from the rehearsal (a Lightwell version that doesn't exist). |
| How does this cover every repo? | `TARGET_REPO` is the only per-app setting. A scheduled job, or a GitHub Organization folder, runs it for every repo; the app repos need no changes. |
| Could this be a shared library step instead? | Yes: the same scripts can run as a stage in each app's Jenkinsfile. This demo keeps it a platform job so app teams change nothing. |
| Does it need Lightwell credentials? | Not for the public demo feeds. In production, Nexus (or Artifactory) proxies the Lightwell repository with the credentials; Jenkins only reads from Nexus. |

## If a run stalls

| Stalled | Show instead |
|---|---|
| `lightwell-remediate` | The rehearsal's build in its history, then the rehearsal's PR: Pull requests > **Closed** (reset closes it but keeps it, with its diff and green check) |
| The PR build (no check after 2 minutes) | **Scan Repository Now** on `payments-service`; otherwise the rehearsal's green PR build in `payments-service` > Pull Requests (closed PRs stay listed until they're discarded) |

## Reset (before and after each run)

```sh
demos/02-remediation-techniques/jenkins/reset.sh "$GITHUB_OWNER"
```

It closes open PRs, deletes `lightwell/remediations`, and moves `main` back to the `demo-start` tag (undoing a merged PR without revert commits), turning the required-check ruleset off only for that move. The next run opens a fresh PR. Nothing in Jenkins needs resetting; keep the build history (it's the backup) and the volume (the Maven cache).

## Troubleshooting

| Symptom | Fix |
|---|---|
| `start.sh`: `GitHub token not in the Keychain` | [setup.md, step 2](setup.md#2-token) |
| `start.sh`: `Nexus not answering` or HTTP 401 from Nexus | Start Nexus (`start-nexus.sh`), and run `nexusenv` in this terminal |
| Push branch fails with 403 or 401 | Token expired or missing `repo` scope: replace it in the Keychain (`-U`, setup.md step 2), then rerun `start.sh` |
| PR build fails with 401 from `acmebank_java_repo` | The Nexus user's password changed: `nexusenv`, then rerun `start.sh` (it sets it again) |
| No check on the PR after 2 minutes | `payments-service` > **Scan Repository Now**, then **Scan Repository Log**. A 401 there means the token; see above |
| Check green but Merge still blocked | Repo > Settings > Rules > `lightwell-demo-required-check` should require only `jenkins/mvn-verify` |
| `reset.sh` fails moving `main` with a rule violation | `gh` must be logged in as the repo owner (admin); rerun `reset.sh` |
| Jenkins slow, or a container exits with code 137 | The Podman machine is out of memory: give it 8 GB ([setup.md, step 1](setup.md#1-podman-memory)) |
| A change to the scripts or jobs doesn't show | Rerun `start.sh`: it rebuilds the image and recreates the container |
| `Matches: 0` | The PR was merged and not reset; run `reset.sh` |
| `Matches: 1` or a build failure on a Lightwell version | The public feed dropped a build; check the catalog against the feed, and update the counts in this script and the slides |
