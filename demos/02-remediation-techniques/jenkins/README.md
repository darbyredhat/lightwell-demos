# Lightwell in Jenkins

**First time?** Do [setup.md](setup.md). Run every command from the repo root.

- **Length:** about 12 minutes.
- **Audience:** technical, platform teams that run Jenkins.
- **Story:** the app already builds in Jenkins. The platform adds one job, `lightwell-remediate`, that scans an app on GitHub and opens a pull request moving it to Lightwell builds, with the CVEs fixed. The app's own Jenkins build (its `Jenkinsfile`, unchanged) picks up the pull request, builds the Lightwell versions through the company's Nexus, and reports `jenkins/mvn-verify`, a required check, so nothing merges until it passes. The scripts are the same as in the GitHub plugin and Tekton demos.
- **Credentials:** a classic GitHub token with `repo` scope, in the macOS Keychain and passed to Jenkins as a Podman secret. No Lightwell credentials (public demo feeds, through Nexus).
- **Runs on:** your laptop: Jenkins (http://localhost:8090) and Nexus (http://localhost:8081) in Podman.
- **Repo:** `GITHUB_OWNER/lightwell-demo-payments-jenkins`, created from [apps/payments-service](../../../apps/payments-service/) by `create-demo-repo.sh`, with a [Jenkinsfile](app/Jenkinsfile).
- **Last verified:** 2026-12-24, end to end (preflight all `OK`); details in [setup.md](setup.md#verified).

| Part | Time | What the audience sees |
|---|---|---|
| 1. Your CI today | 2 min | The app's `Jenkinsfile`, the green `main` build, and where Maven gets its libraries (Nexus) |
| 2. Lightwell runs, on every repo | 3 min | `lightwell-remediate` on the demo app (five stages), then a dry run on a second repo |
| 3. The pull request | 3 min | The PR: two Lightwell builds, the CVEs fixed, a four-line pom change |
| 4. The gate, and merge | 3 min | `jenkins/mvn-verify` (Required) turns green, Merge unblocks, merge |
| 5. Wrap-up | 1 min | Recap slide: one job for every repo |

```
GitHub: GITHUB_OWNER/lightwell-demo-payments-jenkins (Jenkinsfile; ruleset: jenkins/mvn-verify required on main)
   ^ pull request                ^ commit status jenkins/mvn-verify     | scanned on Notify CI (and every minute)
   |                             |                                      v
Jenkins in Podman (localhost:8090)
  lightwell-remediate (started by hand)               payments-service (multibranch: main and pull requests)
    Fetch app > Scan > Push branch > Open PR > Notify CI   mvn verify from the app's Jenkinsfile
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
- [ ] Reset done and preflight passes (all `OK`). Preflight also runs the dry runs on both repos (`Matches: 2`, so the catalog still matches the public feed) and prints the token's expiry:
  ```sh
  demos/02-remediation-techniques/jenkins/reset.sh "$GITHUB_OWNER"
  demos/02-remediation-techniques/jenkins/preflight.sh "$GITHUB_OWNER"
  ```
- [ ] Logged in to Jenkins as `admin` (password: `security find-generic-password -a "$USER" -s lightwell-jenkins-admin-password -w | pbcopy`) and to Nexus as `admin` (`nexusenv` password).
- [ ] Browser tabs open:
  - The slideshow: [slides/index.html](slides/index.html)
  - `https://github.com/GITHUB_OWNER/lightwell-demo-payments-jenkins/blob/main/Jenkinsfile`
  - http://localhost:8090/job/payments-service/
  - http://localhost:8081/#browse/browse:acmebank_java_repo:com%2Ffasterxml%2Fwoodstox%2Fwoodstox-core
  - http://localhost:8090/job/lightwell-remediate/
  - `https://github.com/GITHUB_OWNER/lightwell-demo-payments-jenkins/pulls`
- [ ] For questions: the failing-check screenshot from [setup.md, step 6](setup.md#6-rehearsal).

---

## Part 1: Your CI today (2 min)

**Show:** the opening slide (press F for full screen). Leave it up for about 20 seconds.

> "Most of you run Jenkins, and your apps already build there. Today the platform adds one job. It finds the libraries in an app that have Lightwell builds with the CVEs fixed and opens a pull request, and your existing build proves the change before anyone can merge it. First, what's there today."

If the audience saw the GitHub plugin or Tekton demo, add: "Same scripts and the same pull request; this time Jenkins runs them."

**Show:** the app's `Jenkinsfile` (the GitHub tab): one stage, `mvn verify`.

> "This is the app team's build, as it was before Lightwell. Nothing in this demo changes it."

**Show:** Jenkins > `payments-service`: the multibranch job, with `main` green.

> "Jenkins builds main and every pull request with that Jenkinsfile, and reports the result back to GitHub."

**Show:** Nexus > Browse > `acmebank_java_repo` > `com/fasterxml/woodstox/woodstox-core`: `6.0.3.rhlw-00001` next to the upstream versions.

> "And every library comes through the company repository, Nexus, which also proxies the Lightwell feeds. Jenkins reads from it with a read-only account. That's the setup; now the platform's part."

---

## Part 2: Lightwell runs, on every repo (3 min)

**Do:** Jenkins > `lightwell-remediate` > **Build with Parameters** > **Build** (leave `DRY_RUN` unchecked).

**Show:** the build's stages in the graph (the build > **Pipeline Overview**): Fetch app, Scan, Push branch, Open pull request, Notify CI. It takes about 10 seconds. Click **Scan** to show its log:

```
  org.json:json  20220320 -> 20220320.0.0.rhlw-00007  fixes CVE-2022-45688, CVE-2023-5072, CVE-2026-59171
  com.fasterxml.woodstox:woodstox-core  6.0.3 -> 6.0.3.rhlw-00001  fixes CVE-2022-40152

Available library updates: 2 (full report in the pull request)
```

> "Two Lightwell builds match this app, with four CVEs fixed. The job pushed a branch, opened the pull request, and told CI to build it."

**Do:** **Build with Parameters** again, with `TARGET_REPO` set to `GITHUB_OWNER/lightwell-demo-payments-tekton` and `DRY_RUN` checked. **Show:** the Scan log: the same two updates, found in about 5 seconds.

> "A different repo, the same job: `TARGET_REPO` is the only per-app setting. In production a schedule runs this for every repo on a list, and the app teams don't add a line."

**Presenter notes:**

| Job | Started by | What it does |
|---|---|---|
| `lightwell-remediate` | A person, or a schedule in production | Clones the app, scans the poms against the Lightwell catalog, pushes `lightwell/remediations`, opens the PR, and starts the app's CI scan (Notify CI) |
| `payments-service` | Notify CI, or Jenkins polling GitHub every minute (a webhook in production) | Runs the app's `Jenkinsfile` on `main` and each PR; reports `jenkins/mvn-verify` |

- Both jobs are defined as code: [container/jobs.groovy](container/jobs.groovy) (Job DSL) and [container/casc.yaml](container/casc.yaml) (Configuration as Code). [lightwell-remediate.Jenkinsfile](lightwell-remediate.Jenkinsfile) is the platform job's pipeline.
- The dry run on the Tekton demo's repo needs that repo at its `demo-start` (preflight checks it).

---

## Part 3: The pull request (3 min)

**Show:** the PR **chore(deps): remediate 2 dependencies to Lightwell builds** (label `lightwell`, commits by `lightwell-bot`). The summary links back to the Jenkins build.

| Library | Change | CVEs fixed |
|---|---|---|
| org.json:json | `20220320` to `20220320.0.0.rhlw-00007` | CVE-2022-45688, CVE-2023-5072, CVE-2026-59171 |
| com.fasterxml.woodstox:woodstox-core | `6.0.3` to `6.0.3.rhlw-00001` | CVE-2022-40152 |

**Show:** Files changed: the two version properties in `pom.xml`, and the same two in the `ci-community` profile.

> "A drop-in change a reviewer can read in seconds: same libraries, same version lines, Lightwell builds with the fixes. Every place the version is set moves, so no build profile brings the old version back."

---

## Part 4: The gate, and merge (3 min)

**Show:** the checks box at the bottom of the PR: **jenkins/mvn-verify** marked **Required**, and Merge blocked.

> "Jenkins is building the pull request with the Lightwell versions now. The platform made this check required, so nothing merges until it passes."

**Show:** click **Details**: it opens the PR build in Jenkins (`payments-service` > Pull Requests > `PR-1`). Show the console: Maven builds with the Lightwell versions from `acmebank_java_repo` (the shade step lists `json-20220320.0.0.rhlw-00007` and `woodstox-core-6.0.3.rhlw-00001`) and the 9 tests pass. With the cache warm, the check is green about 30 seconds after the PR opens.

**Do:** back on the PR, once the check is green, merge.

> "A person reviewed it, the app's own build proved it, and only then could it merge. The developer never left GitHub."

**Presenter notes:**
- The check is a GitHub commit status set by the GitHub Branch Source plugin: `pending` when the build is scheduled, then `success`, or `error` ("This commit cannot be built") when the build fails.
- The ruleset `lightwell-demo-required-check` has no bypass, so even the repo owner can't merge early.
- Run `lightwell-remediate` again while the PR is open: it updates the same PR, and CI builds the new commit.

---

## Part 5: Wrap-up (1 min)

**Show:** the recap slide: press the right arrow in the slideshow (or open [slides/index.html#2](slides/index.html#2)).

> "One Jenkins job, owned by the platform, for every repo. Developers get a pull request and a required check from the build they already have, with every library coming through your own repository. And it's the same Lightwell scanner and catalog whether you run GitHub Actions, GitLab, Tekton, or Jenkins."

---

## Questions to expect

| Question | Answer |
|---|---|
| Why not a webhook? | Jenkins runs on this laptop, which GitHub can't reach. Notify CI does a webhook's job here (it starts the scan), and polling every minute is the fallback. In production, add the GitHub webhook. |
| What if the build fails? | The PR build fails, `jenkins/mvn-verify` turns red ("This commit cannot be built"), and Merge stays blocked. Show the screenshot from the rehearsal (a Lightwell version that doesn't exist). |
| How does this cover every repo? | `TARGET_REPO` is the only per-app setting (Part 2 showed a second repo). A scheduled job, or a GitHub Organization folder, runs it for every repo; the app repos need no changes. |
| Could this be a shared library step instead? | Yes: the same scripts can run as a stage in each app's Jenkinsfile. This demo keeps it a platform job so app teams change nothing. |
| Why a personal access token, not a GitHub App? | Simplest for a demo. In production, use a GitHub App: GitHub Branch Source supports it, it reports Checks API runs instead of commit statuses, and it has higher rate limits and no personal owner. |
| Can I open the Details link? | It points at Jenkins on this laptop (`localhost`), so it works only here. In production it points at your Jenkins URL. |
| We use Jenkins with Bitbucket or GitLab | The job's scan and pom edits are the same; the push and pull request steps come from the Bitbucket or GitLab plugin demos' scripts. |
| Does it need Lightwell credentials? | Not for the public demo feeds. In production, Nexus (or Artifactory) proxies the Lightwell repository with the credentials; Jenkins only reads from Nexus. |

## If a run stalls

| Stalled | Show instead |
|---|---|
| `lightwell-remediate` | The rehearsal's build in its history, then the rehearsal's PR: Pull requests > **Closed** (reset closes it but keeps it, with its diff and green check) |
| The PR build (no check after a minute) | **Scan Repository Now** on `payments-service`; otherwise the rehearsal's green PR build in `payments-service` > Pull Requests (closed PRs stay listed until they're discarded) |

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
| No check on the PR after a minute | `payments-service` > **Scan Repository Now**, then **Scan Repository Log**. A 401 there means the token; see above |
| Check green but Merge still blocked | Repo > Settings > Rules > `lightwell-demo-required-check` should require only `jenkins/mvn-verify` |
| `reset.sh` fails moving `main` with a rule violation | `gh` must be logged in as the repo owner (admin); rerun `reset.sh` |
| Jenkins slow, or a container exits with code 137 | The Podman machine is out of memory: give it 8 GB ([setup.md, step 1](setup.md#1-podman-memory)) |
| A change to the scripts or jobs doesn't show | Rerun `start.sh`: it rebuilds the image and recreates the container |
| `Matches: 0` | The PR was merged and not reset; run `reset.sh` (for the second repo, the Tekton demo's `reset.sh`) |
| `Matches: 1` or a build failure on a Lightwell version | The public feed dropped a build; check the catalog against the feed, and update the counts in this script and the slides |
