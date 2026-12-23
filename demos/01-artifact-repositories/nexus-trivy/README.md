# Sonatype Nexus Repository

**First time?** Do [setup.md](setup.md) once. Run every command from the repo root.

- **Length:** about 9 minutes.
- **Audience:** technical.
- **Story:** Lightwell plugs into Nexus Repository as a trusted upstream. Developers keep using the same company repository, and Maven resolves Lightwell builds through it. The same story as the Artifactory and Xray demo, for teams on Nexus instead of Artifactory.
- **Credentials:** your local Nexus login only (`NEXUS_URL`, `NEXUS_USER`, `NEXUS_PASSWORD`, loaded with `nexusenv`). No Lightwell credentials (public demo feeds).
- **Nexus:** Nexus Repository Community Edition (free), running locally in Podman at `http://localhost:8081`.
- **App:** [apps/payments-service](../../../apps/payments-service/) (the same app as the other demos), built with [settings.xml](settings.xml), whose Maven mirror sends every download through `acmebank_java_repo`.
- **Last verified:** 2026-12-22, Nexus 3.99.2.

| Part | Time | What the audience sees |
|---|---|---|
| 1. Lightwell as a trusted upstream | 3 min | Proxies, groups, and their order in Nexus |
| 2. The developer view | 5 min | payments-service builds through `acmebank_java_repo`; one property switches Woodstox to the Lightwell build |
| 3. Wrap-up | 1 min | Business value |

---

## Before the demo

- [ ] Repo on the latest known-good tag: `git fetch --tags && git checkout $(git tag -l 'demo-*' | tail -1)`.
- [ ] Nexus running (starts the Podman machine and the container if they're stopped; about 30 seconds):
  ```sh
  demos/01-artifact-repositories/nexus-trivy/start-nexus.sh
  ```
- [ ] Nexus variables loaded in the demo terminal: `nexusenv` (set up once in [setup.md](setup.md)).
- [ ] Preflight passes (all `OK`):
  ```sh
  demos/01-artifact-repositories/nexus-trivy/preflight.sh
  ```
- [ ] Maven cache warmed once (the first build downloads all of the app's libraries through Nexus and takes a few minutes):
  ```sh
  mvn -q -f apps/payments-service/pom.xml -s demos/01-artifact-repositories/nexus-trivy/settings.xml verify
  mvn -q -f apps/payments-service/pom.xml -s demos/01-artifact-repositories/nexus-trivy/settings.xml -Dwoodstox.version=6.0.3.rhlw-00001 verify
  ```
- [ ] Browser signed in to `http://localhost:8081` as `admin`, with tabs open:
  - Settings (gear icon) > Repository > Repositories
  - Browse > `lightwell-java-remediated`

---

## Part 1: Lightwell as a trusted upstream (3 min)

**Show:** the opening slide: open [slides/index.html](slides/index.html) in a browser and press F for full screen. Leave it up for about 30 seconds.

> "In the Lightwell walkthrough, we found Woodstox 6.0.3 and its Lightwell fix. Many teams run Sonatype Nexus as their company repository. How does that fix reach every developer?"

**Show:** Settings > Repository > Repositories.

> "Lightwell plugs into Nexus as proxy repositories. Developers don't change anything."

| Repository | Type | Points to |
|---|---|---|
| `lightwell-java-remediated` | Proxy | `https://packages.redhat.com/lightwell/public-lightwell-demo/java/remediated/` |
| `lightwell-java-validated` | Proxy | `https://packages.redhat.com/lightwell/public-lightwell-demo/java/validated/` |
| `maven-central` | Proxy (Nexus default) | `https://repo1.maven.org/maven2/` |
| `lightwell-java` | Group | remediated, then validated |
| `acmebank_java_repo` | Group (the company repository) | `lightwell-java`, then `maven-central` |

**Show:** open `lightwell-java-remediated`. Point out **Remote Storage** (the feed URL) and the **HTTP Authentication** section (empty).

> "These are the public demo feeds, so no credentials. In production, the Lightwell service account goes here, once, on the proxy. It never goes into developers' builds."

**Show:** open `acmebank_java_repo` > **Member Repositories**, in order.

> "Order matters. Nexus checks Lightwell first and falls back to Maven Central, so ordinary dependencies still resolve. A group can contain another group, so the Lightwell tiers stay together."

**Presenter note:** this Nexus runs on the laptop for the demo. In production it's the company's existing Nexus; the setup is the same two proxies and two groups.

---

## Part 2: The developer view (5 min)

**Show:** [settings.xml](settings.xml) in VS Code: the `<mirror>` block (`mirrorOf *`, URL `.../repository/acmebank_java_repo`).

> "This is the payments service, the same app as in the walkthrough. Its Maven settings have one mirror: every download goes to the company repository on Nexus. The app's own pom doesn't change."

**Do (terminal):** build it as it is today.

```sh
mvn -f apps/payments-service/pom.xml -s demos/01-artifact-repositories/nexus-trivy/settings.xml dependency:tree -Dincludes=com.fasterxml.woodstox
```

Expected: `com.fasterxml.woodstox:woodstox-core:jar:6.0.3` and `BUILD SUCCESS`.

> "The app uses Woodstox 6.0.3, and Nexus served it from Lightwell's validated tier: rebuilt by Red Hat, but not patched."

**Do:** in `apps/payments-service/pom.xml`, change one line:

```xml
<woodstox.version>6.0.3.rhlw-00001</woodstox.version>
```

**Do (terminal):** build again, with the tests.

```sh
mvn -f apps/payments-service/pom.xml -s demos/01-artifact-repositories/nexus-trivy/settings.xml dependency:tree -Dincludes=com.fasterxml.woodstox
mvn -f apps/payments-service/pom.xml -s demos/01-artifact-repositories/nexus-trivy/settings.xml verify | grep -E 'Tests run:|BUILD'
```

Expected: the tree shows `woodstox-core:jar:6.0.3.rhlw-00001`; the build ends with `Tests run: 9, Failures: 0, Errors: 0, Skipped: 0` and `BUILD SUCCESS`.

> "Same version, Lightwell suffix, one line. Nexus now serves the remediated build, and the app's tests still pass."

**Show:** Browse > `lightwell-java-remediated` > `com/fasterxml/woodstox/woodstox-core/6.0.3.rhlw-00001/`. Point out the files next to the JAR: `.cyclonedx.json` (SBOM), `.provenance.sigstore.json` (build provenance), `.asc` signatures, `-sources.jar`, `-javadoc.jar`.

> "Lightwell builds come with an SBOM, build provenance, signatures, and sources, right here in Nexus."

**Presenter notes:**
- `settings.xml` reads the URL and login from `NEXUS_URL`, `NEXUS_USER` and `NEXUS_PASSWORD`. Nothing secret is in the file.
- A Nexus proxy only lists files it has downloaded. `setup-repos.sh` downloads the SBOM, provenance, and signatures once, so they show up in Browse.
- Lines like `... is present in the local repository, but cached from a remote repository ID that is unavailable in current build context` are harmless: Maven double-checks a file cached by an earlier build through `acmebank_java_repo`.

---

## Part 3: Wrap-up (1 min)

**Show:** the recap slide: press the right arrow in the slideshow (or open [slides/index.html#2](slides/index.html#2)).

> "Lightwell slots into Nexus as an upstream, with credentials in one place. Builds go through the company repository, and a one-line version change picks up the fix. Artifactory or Nexus, the setup is the same."

---

## Reset (after each run)

Put the app's Woodstox back to `6.0.3`:

```sh
git checkout -- apps/payments-service/pom.xml
```

Leave Nexus and its repositories in place. To start again from the top, also clear the terminal (**Cmd+K**), set the browser tabs back to Repositories and Browse (tree collapsed), and open `settings.xml` in VS Code.

To stop Nexus after the session: `podman stop lightwell-nexus`. To remove everything, see Teardown in [setup.md](setup.md).

## Troubleshooting

| Symptom | Fix |
|---|---|
| Preflight `FAIL Nexus running` | Run `demos/01-artifact-repositories/nexus-trivy/start-nexus.sh` |
| Preflight `FAIL Community Edition EULA accepted`, or downloads return 403 | Sign in at `http://localhost:8081` and accept the EULA in the setup wizard (see [setup.md](setup.md)) |
| Preflight `FAIL` on a JAR download | Repositories missing: rerun `setup-repos.sh` |
| Maven error mentions `${env.NEXUS_URL}` or 401 | Nexus variables not set in this terminal: run `nexusenv` |
| `The specified user settings file does not exist` | Run from the repo root |
| The first build shows `6.0.3.rhlw-00001` instead of `6.0.3` | `pom.xml` not reset from the last run: run the Reset command |
| Browse doesn't show the SBOM or provenance files | Rerun `setup-repos.sh`; it downloads them through the proxy |
