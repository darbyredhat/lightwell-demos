# Trivy scanning demo setup (once per presenter)

Everything runs locally in Podman: Nexus Repository Community Edition and Trivy. No Lightwell credentials are needed (public demo feeds). Run every command from the repo root.

## 1. Nexus, from the Nexus + Trivy demo

Do sections 1 to 4 of the [Nexus + Trivy setup](../../01-artifact-repositories/nexus-trivy/setup.md): the tools (Podman, Maven 3.9+, JDK 17, python3, curl), Nexus started with its password in the Keychain, `nexusenv`, and the Community Edition EULA. This demo uses that Nexus and its repositories; it doesn't change them.

Also install `jq` (`brew install jq`): the on-camera steps use it to show parts of the reports.

## 2. Prepare

```sh
nexusenv
demos/03-scanning/trivy/prep.sh
```

It starts Nexus, creates the Lightwell repositories if they're missing, makes the three app copies in `~/.cache/lightwell-trivy-scanning` (`baseline/`, `upstream-fix/`, `lightwell/`), resolves them through Nexus, copies the VEX file, `trivy.yaml`, and `story.jq` into the workspace, and refreshes Trivy's database. The first run takes about 3 minutes; later runs about 1 minute. It's safe to rerun.

## 3. Dry run

```sh
demos/03-scanning/trivy/preflight.sh
demos/03-scanning/trivy/demo.sh all
demos/03-scanning/trivy/reset.sh
demos/03-scanning/trivy/preflight.sh
```

`demo.sh all` runs without pauses and takes about 20 seconds. Expect `BUILD FAILURE` in the upstream-fix step (on purpose), `Suppressed Vulnerabilities (Total: 5)` in the vex and sbom steps, and no suppressed section in the precision step. The totals drift with Trivy's database (on 2026-12-24: 83, 82, 77). After the reset, expect all `OK` from preflight.

## Why these settings

| Setting | Why |
|---|---|
| Nexus prepared off camera | The video is about Trivy and Lightwell; the Nexus setup is its own demo |
| Three prepared copies | Each on-camera step is instant: no edits, no downloads |
| `upstream-fix/` at SnakeYAML 2.0 | Trivy's fix for CVE-2022-1471 (HIGH). It removed the `Constructor(TypeDescription, Collection)` the app's `ConfigLoader` calls, so the build fails: the cost of an upgrade, on screen. Moving woodstox-core and org.json to Trivy's versions builds fine in this small app, so it wouldn't show that cost |
| json-path at `2.8.0.rhlw-00001` | Lightwell services json-path at 2.8.0, not the app's 2.7.0 (the catalog's "serviced at another version"). `apply_bumps.py` leaves those to a person; `prep.sh` takes it, so all three Lightwell libraries on the demo feed are in the story: 5 of 5 findings cleared |
| `trivy.yaml` in the workspace | Trivy reads it from the working directory: vulnerabilities only and `offline: true` (the `--offline-scan` flag), so commands on screen stay short |
| `story.jq` in the workspace | Prints a report's total and the rows for the three Lightwell libraries, instead of Trivy's full table (700 columns wide) |
| Offline scan with a demo-local Maven repository | Trivy reads poms from the repository Maven filled through Nexus, instead of calling Maven Central (which rate-limits repeated scans with HTTP 429) |
| Pause before each command | The presenter sets the pace on camera; `--no-pause` (and `all`) run straight through |
| `TRIVY_SKIP_DB_UPDATE` in `demo.sh` | Recorded scans take about a second and give the same totals all day; `prep.sh` refreshes the database |
| VEX file from Lightwell's OSV feed | Trivy compares version numbers, so `6.0.3.rhlw-00001` still looks vulnerable; the VEX statements say it's fixed. It's the Nexus demo's file; `prep.sh` copies it into the workspace |
| `--show-suppressed` | Lists what the VEX cleared and the source. Experimental in Trivy 0.74 |
| Spring as a talking point only | Its Lightwell builds on the public demo feed need Lightwell builds of `spring-jcl`, `spring-aop`, `spring-beans`, `spring-context`, and `spring-web`, which the feed doesn't have yet (checked 2026-12-24) |
| Image versions pinned | The demo behaves the same on every run |

To refresh the VEX file from Lightwell's OSV feed, then copy it into the workspace:

```sh
python3 demos/01-artifact-repositories/nexus-trivy/vex/generate-vex.py
demos/03-scanning/trivy/prep.sh
```

## Teardown (only when retiring the demo)

```sh
rm -rf ~/.cache/lightwell-trivy-scanning
```

Nexus and the Trivy cache volume `lightwell-trivy-cache` are shared with the Nexus + Trivy and SonarQube reporting demos; remove them with the [Nexus demo's teardown](../../01-artifact-repositories/nexus-trivy/setup.md#teardown-only-when-retiring-the-demo) only if you retire those too.
