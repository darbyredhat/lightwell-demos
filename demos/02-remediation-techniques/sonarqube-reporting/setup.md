# SonarQube reporting demo setup (once per presenter)

Everything runs locally in Podman: SonarQube Community Build and Trivy. No accounts and no Lightwell credentials are needed (public demo feeds). Run every command from the repo root.

## 1. Tools

| Tool | Check | Install |
|---|---|---|
| Podman, machine running | `podman info` | `brew install podman`, then `podman machine init` and `podman machine start` |
| Maven 3.9+ and JDK 17 | `mvn -v` | `brew install maven openjdk@17` |
| python3, curl | `python3 --version` | Included with macOS |

The Podman machine needs about 2 GB free for SonarQube. If the Nexus demo's container also runs, stop it (`podman stop lightwell-nexus`) or give the machine at least 4 GB; at 3.8 GB, Nexus was OOM-killed beside SonarQube. Preflight fails if Nexus runs on a smaller machine. To resize: `podman machine stop`, then `podman machine set --memory 4096`, then `podman machine start`.

## 2. Start SonarQube

```sh
demos/02-remediation-techniques/sonarqube-reporting/run-demo.sh start
```

On the first start it:
1. Pulls and runs `sonarqube:26.12.0.136340-community` as container `lightwell-sonarqube` on port 9000, with its data in the volume `lightwell-sonarqube-data`. This takes about 1 minute.
2. Asks for a new admin password (input hidden). SonarQube requires changing the default `admin`/`admin`. Choose 12+ characters with upper and lower case, a digit, and a symbol, and keep it in your password manager.
3. Creates the quality gate **Lightwell** (fails on any security issue in the overall code) and the project `lightwell-payments-service` using it.
4. Prints a token once. Export it in your demo terminal:

```sh
export SONAR_TOKEN=squ_...
```

The token isn't saved anywhere. If you lose it, sign in at http://localhost:9000 and create one: My Account > Security > Generate Tokens. Later starts (for example after a reboot) only start the container.

## 3. Dry run

```sh
demos/02-remediation-techniques/sonarqube-reporting/run-demo.sh all
demos/02-remediation-techniques/sonarqube-reporting/reset.sh
demos/02-remediation-techniques/sonarqube-reporting/preflight.sh
```

The first `all` takes about 2 minutes: Maven fills the demo's Maven repository and Trivy downloads its vulnerability database. Expect `Quality gate FAILED: 4 security issues` twice (baseline, then the rescan without VEX), then `Quality gate PASSED: 0 security issues` and `4 issues closed as Fixed`. Trivy totals were 83, 83, 79 on 2026-12-24; they drift as Trivy's database changes. After the reset, expect all `OK` from preflight.

## Why these settings

| Setting | Why |
|---|---|
| Trivy findings imported as external issues | SonarQube Community Build has no dependency scanning (SCA); the Generic Issue Import format brings another scanner's findings in |
| `cleanCodeAttribute` and a `SECURITY` impact on each rule | The findings count as security issues, so the gate can fail on them |
| Gate condition on overall code (`software_quality_security_issues > 0`) | The first analysis of a project has no new code to compare, so conditions on new code would never fail it |
| Only woodstox-core and org.json imported | The demo's gate tracks the libraries Lightwell remediates here. The other findings (79 on 2026-12-24) are in libraries with no Lightwell build on the public demo feed; the presenter says so in Part 1, and the run prints the full Trivy totals |
| Issue messages name the Lightwell build, not the installed version | SonarQube tracks an issue across analyses by its line and message. The message stays the same when the version on the line changes, so the issue from the baseline closes as Fixed in Part 5 instead of being replaced |
| `java:S5443` excluded on `DemoHttpServer.java` | SonarQube's own Java analysis flags the temp file in the smoke check. `Files.createTempFile` creates owner-only files, and this demo's gate is about dependencies |
| VEX file from Lightwell's OSV feed | Trivy compares version numbers, so `6.0.3.rhlw-00001` still looks vulnerable; the VEX statements say it's fixed. It's the Nexus demo's file, made by the same generator |
| `--offline-scan` with a demo-local Maven repository | Trivy reads poms from the repository Maven filled, instead of calling Maven Central (which rate-limits repeated scans with HTTP 429) |
| `SONAR_ES_BOOTSTRAP_CHECKS_DISABLE=true` | SonarQube's search engine checks `vm.max_map_count`, which the Podman machine doesn't raise; the check matters only in production |
| Image and plugin versions pinned | The demo behaves the same on every run |

To refresh the VEX file from Lightwell's OSV feed:

```sh
python3 demos/01-artifact-repositories/nexus-trivy/vex/generate-vex.py --out demos/02-remediation-techniques/sonarqube-reporting/vex/lightwell.openvex.json
```

## Teardown (only when retiring the demo)

```sh
podman rm -f lightwell-sonarqube
podman volume rm lightwell-sonarqube-data
rm -rf ~/.cache/lightwell-sonarqube
```

The Trivy cache volume `lightwell-trivy-cache` is shared with the Nexus demo; remove it with `podman volume rm lightwell-trivy-cache` only if you retire both.
