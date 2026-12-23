# Nexus and Trivy demo setup (once per presenter)

Nexus Repository Community Edition and Trivy run locally in Podman. It's free and needs no Sonatype account. No Lightwell credentials are needed for the public demo feeds. Run every command from the repo root.

## 1. Tools

- Java 17, Maven, Python 3.10 or later, `curl` (see [docs/setup.md](../../../docs/setup.md)).
- Podman: `brew install podman`, then `podman machine init` once. The Podman machine needs at least 3 GB of memory (`podman machine list` shows it).
- Trivy needs no install: it runs from the pinned image `docker.io/aquasec/trivy:0.74.0`.

## 2. Start Nexus

```sh
demos/01-artifact-repositories/nexus-trivy/start-nexus.sh
```

The first run pulls the image (about 700 MB), creates the container `lightwell-nexus` and the volume `lightwell-nexus-data`, and waits until Nexus is up (about 30 seconds after the pull). It also replaces Nexus's generated admin password with one kept in the macOS Keychain (service `lightwell-nexus-password`), creating it if needed. Later runs just start the container.

## 3. Load the login with `nexusenv`

Add this function to `~/.zshrc`, then open a new terminal:

```sh
nexusenv() {
  export NEXUS_URL="http://localhost:8081"
  export NEXUS_USER="admin"
  export NEXUS_PASSWORD="$(security find-generic-password -a "$USER" -s lightwell-nexus-password -w)"
  [ -n "$NEXUS_PASSWORD" ] && echo "Nexus variables loaded for $NEXUS_URL" || echo "Nexus password not found in the Keychain" >&2
}
```

Run `nexusenv` in the demo terminal. Don't save the password in `~/.zshrc`, a file in this repo, or IDE terminal settings.

## 4. Accept the EULA (once)

Nexus serves nothing (every download returns 403) until the Community Edition EULA is accepted. This is your decision; the scripts never accept it.

1. Copy the password: `security find-generic-password -a "$USER" -s lightwell-nexus-password -w | pbcopy`
2. Open `http://localhost:8081`, click **Sign in**, and sign in as `admin`.
3. In the setup wizard, read and accept the [EULA](https://links.sonatype.com/products/nxrm/ce-eula). Choose **Disable anonymous access**. Leave the last step (public address) at its defaults and click **Finish**.

## 5. Repositories

```sh
demos/01-artifact-repositories/nexus-trivy/setup-repos.sh
```

| Result | Notes |
|---|---|
| `lightwell-java-remediated`, `lightwell-java-validated` | Maven proxies to the public Lightwell demo feeds |
| `maven-central` | The Nexus default proxy, reused unchanged |
| `lightwell-java` | Group: remediated, then validated |
| `acmebank_java_repo` | Group: `lightwell-java`, then `maven-central` |
| SSRF protection allows `packages.redhat.com` | Nexus blocks proxy URLs that resolve to private addresses. On the Red Hat network or VPN, `packages.redhat.com` does. Only that domain is allowed; the protection stays on |
| Demo files cached | Both Woodstox builds, and the Lightwell build's SBOM, provenance, signatures, sources, and javadoc, so Browse shows them |

The script is safe to rerun: it updates what already exists.

**Production feeds:** `MODE=prod demos/01-artifact-repositories/nexus-trivy/setup-repos.sh` points the proxies at the production Lightwell feeds, with the Lightwell service account in `LW_USER` and `TOKEN`.

## 6. Trivy and the VEX file

```sh
podman pull docker.io/aquasec/trivy:0.74.0
python3 demos/01-artifact-repositories/nexus-trivy/vex/generate-vex.py
```

`generate-vex.py` rewrites [vex/lightwell.openvex.json](vex/lightwell.openvex.json) from the Lightwell OSV feed (the file in the repo is a ready-made copy; its timestamp only changes when the advisories do). `--source osv.dev` reads the same advisories from osv.dev instead; osv.dev lags the feed for a few older builds, so the feed is the default.

## 7. Dry run

```sh
demos/01-artifact-repositories/nexus-trivy/run-demo.sh all
demos/01-artifact-repositories/nexus-trivy/preflight.sh
```

The first `run-demo.sh` downloads Trivy's vulnerability database into the Podman volume `lightwell-trivy-cache` (about 1 minute) and the app's libraries through Nexus. Expect `Findings: baseline 78, remediated without VEX 78, with VEX 74`, then all `OK` from preflight. Then rehearse once with [README.md](README.md).

## Troubleshooting setup

| Symptom | Fix |
|---|---|
| `Cannot connect to Podman` | `podman machine start` (the start script does this too) |
| Nexus not ready after several minutes | `podman logs lightwell-nexus`. Out of memory: give the Podman machine more (`podman machine stop && podman machine set --memory 4096 && podman machine start`) |
| `FAIL POST lightwell-java-remediated (400)` mentioning SSRF | Rerun `setup-repos.sh`; it allows `packages.redhat.com` before creating the proxies |
| `run-demo.sh` fails with `429 Too Many Requests` from Maven Central | Trivy was run without `--offline-scan` or the Maven repository wasn't filled through Nexus; use `run-demo.sh`, which does both |
| `FAIL setting the admin password` | The container was created outside the script. Remove it (see Teardown) and run `start-nexus.sh` again |
| 401 from every script | `nexusenv` not run in this terminal, or the Keychain password doesn't match the container's (recreate the container; see Teardown) |

## Teardown (only when retiring the demo)

Delete the Lightwell repositories and the demo workspace (keeps the container and `maven-central`):

```sh
demos/01-artifact-repositories/nexus-trivy/teardown.sh
```

Also delete the container, its data volume, and the Trivy cache volume:

```sh
REMOVE_CONTAINER=1 demos/01-artifact-repositories/nexus-trivy/teardown.sh
```

The Keychain password is kept; the next `start-nexus.sh` reuses it. To delete it too: `security delete-generic-password -a "$USER" -s lightwell-nexus-password`.
