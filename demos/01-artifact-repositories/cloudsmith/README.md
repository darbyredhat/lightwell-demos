# Cloudsmith

**First time?** Do [setup.md](setup.md) once. Run every command from the repo root.

- **Length:** about 15 minutes.
- **Audience:** technical (developers and AppSec).
- **Story:** Security turns on a dependency firewall in Cloudsmith, and the app's build stops with a 403: its XML and JSON parsers have known CVEs. The usual way out is a new version or a risk exception. Lightwell is a third option: Red Hat's build of the same version, with the fixes backported. The firewall blocks that too at first, because scanners compare version numbers. Red Hat's signed provenance shows the bytes are Red Hat's, Red Hat's advisories show the CVEs are fixed, and the build passes.
- **Credentials:** your Cloudsmith workspace and API key (`CLOUDSMITH_USER`, `CLOUDSMITH_API_KEY`, `CLOUDSMITH_WORKSPACE`, loaded with `cloudsmithenv`). No Lightwell credentials (public demo feeds).
- **Runs in:** a Cloudsmith workspace (SaaS; the trial works). Maven and cosign run locally.
- **App:** [apps/payments-service](../../../apps/payments-service/), built with [settings.xml](settings.xml), whose Maven mirror sends every download through `acmebank-java-repo`. [run-demo.sh](run-demo.sh) works on copies of the app; the files in `apps/` never change.
- **Last verified:** 2026-12-26, Cloudsmith trial workspace, Maven 3.10.2, cosign 3.1.6.

| Part | Time | What the audience sees |
|---|---|---|
| 1. Cloudsmith as the company repository | 3 min | Opening slide; the upstreams, and Lightwell's two tiers |
| 2. Turn on the firewall | 4 min | The parser policy; the parsers quarantined; the build stopped with a 403 |
| 3. Switch to Lightwell | 3 min | Two version changes; still blocked: a version number can't show a backport |
| 4. Check Red Hat's signature and advisories | 3 min | The advisory in the Lightwell console; the check; one older build kept out; the build passes |
| 5. Wrap-up | 2 min | Recap slide |

```
payments-service ──mvn──> Cloudsmith acmebank-java-repo ──1──> lightwell-java-remediated ──> packages.redhat.com
                          │  policy: Untrusted-input parsers ──2──> lightwell-java-validated  ──> packages.redhat.com
                          │  (quarantine, skips tag         ──3──> maven-central
                          │   lightwell-advisory)
lightwell-advisories.py ──> cosign: Red Hat's signed provenance = Cloudsmith's jar
                        ──> Cloudsmith's findings ⊆ Lightwell OSV advisories (RHLW-...)  ──> tag + release
```

---

## Before the demo

- [ ] Repo on the latest known-good tag: `git fetch --tags && git checkout $(git tag -l 'demo-*' | tail -1)`.
- [ ] Cloudsmith variables loaded in the demo terminal: `cloudsmithenv` (set up once in [setup.md](setup.md)).
- [ ] Starting state: no policy, nothing quarantined, nothing tagged (about 5 seconds):
  ```sh
  demos/01-artifact-repositories/cloudsmith/reset.sh
  ```
- [ ] Caches warm, so the demo builds take seconds (about 15 seconds):
  ```sh
  demos/01-artifact-repositories/cloudsmith/run-demo.sh warm
  ```
- [ ] Preflight passes (all `OK`):
  ```sh
  demos/01-artifact-repositories/cloudsmith/preflight.sh
  ```
- [ ] Browser signed in to Cloudsmith, with tabs open:
  - Workspace **Overview** (shows **Quarantined packages**)
  - `acmebank-java-repo` > **Upstreams**
  - `acmebank-java-repo` > **Packages**
  - Workspace **Policies**
- [ ] Browser signed in to the production Lightwell console at `https://console.redhat.com/lightwell/java-remediated`, on woodstox-core `6.0.3.rhlw-00001`. Not the public demo console (`/lightwell/demo/...`): its Woodstox page wrongly lists no fixes.
- [ ] Terminal font large enough to read the build output.

---

## Part 1: Cloudsmith as the company repository (3 min)

**Show:** the opening slide: open [slides/index.html](slides/index.html) in a browser and press F for full screen. Leave it up for about 30 seconds.

> "In the Lightwell walkthrough, we found Woodstox 6.0.3 and its Lightwell fix. Today the company repository is Cloudsmith, and security wants to turn on a dependency firewall. What happens to the builds, what can a team do about it, and how does the firewall know a fix is real?"

**Show:** `acmebank-java-repo` > **Upstreams**.

> "Every Maven download goes through this one repository. It checks Red Hat's two Lightwell feeds first, then Maven Central. Remediated builds are the versions you run with security fixes backported. Validated builds are upstream versions rebuilt by Red Hat from source, signed, with provenance, but not patched. These are the public demo feeds, so no credentials; in production, the Lightwell service account goes on the upstream, once, not in every build."

**Show:** `acmebank-java-repo` > **Packages**, search `json`. Point at `json 20220320.0.0.rhlw-00007`, synced from the `lightwell-java-remediated` upstream.

> "Cloudsmith caches what developers use, including Red Hat's build of org.json, straight from the Lightwell upstream."

(Don't open the Lightwell package pages for Woodstox or `json ...rhlw-00003`; see Troubleshooting.)

---

## Part 2: Turn on the firewall (4 min)

**Run:**

```sh
demos/01-artifact-repositories/cloudsmith/firewall.sh on
```

It creates the policy, evaluates it against the cached packages, and waits until Maven is refused (about 20 seconds):

```
OK    policy "Untrusted-input parsers" created
OK    evaluated against the cached packages (434 evaluated, 6 violations)
  json           20220320                   Quarantined
  json           20220320.0.0.rhlw-00003    Quarantined
  json           20220320.0.0.rhlw-00007    Quarantined
  woodstox-core  6.0.3                      Quarantined
  woodstox-core  6.0.3.rhlw-00001           Quarantined
  woodstox-core  6.5.0                      Completed
OK    Maven gets 403 for woodstox-core 6.0.3.rhlw-00001: the firewall is enforcing
```

**Show:** workspace **Policies**: the vulnerability policy "Untrusted-input parsers", minimum severity Medium, quarantine on violation, and its package query.

> "The rule: libraries that parse untrusted input, XML and JSON, can't have a known vulnerability of Medium or above. It's scoped to the parsers on purpose: this app also has findings in Spring and Jackson, and a firewall on everything would stop every build in the company on day one. Lightwell has builds for Spring too: Red Hat's advisories cover spring-core, spring-expression, and spring-webmvc 5.3.18. As Lightwell covers more of the versions you run, the firewall's scope can grow."

> "Two things to notice. Woodstox 6.0.3 is quarantined, and it came from Lightwell's validated feed: a trusted, rebuilt copy of the upstream code, but a trusted source doesn't fix a CVE, so the firewall is right to block it. And the Lightwell remediated builds are quarantined too. We'll come back to that."

**Show:** workspace **Overview**: **Quarantined packages** now shows the count.

**Run:**

```sh
demos/01-artifact-repositories/cloudsmith/run-demo.sh upstream
```

```
== payments-service as it is: woodstox-core 6.0.3, json 20220320 (upstream versions, not patched)
   BUILD FAILURE: acmebank-java-repo returned 403 for org.json:json:pom:20220320
   Package is quarantined or blocked: Package quarantined by a vulnerability policy: Untrusted-input parsers
```

(Maven stops at the first refused parser; it may be Woodstox or org.json.)

> "The build doesn't get as far as a test or a scan: the repository refuses to serve the parsers. Woodstox 6.0.3 has CVE-2022-40152. The usual options: upgrade to 6.4.0, a new version with whatever else changed, or file a risk exception and keep the CVE. Lightwell is a third option."

---

## Part 3: Switch to Lightwell (3 min)

**Run:**

```sh
demos/01-artifact-repositories/cloudsmith/run-demo.sh lightwell
```

```
Updated pom.xml: org.json:json 20220320 -> 20220320.0.0.rhlw-00007 via ${json.version}
Updated pom.xml: com.fasterxml.woodstox:woodstox-core 6.0.3 -> 6.0.3.rhlw-00001 via ${woodstox.version}
-    <json.version>20220320</json.version>
-    <woodstox.version>6.0.3</woodstox.version>
+    <json.version>20220320.0.0.rhlw-00007</json.version>
+    <woodstox.version>6.0.3.rhlw-00001</woodstox.version>
   BUILD FAILURE: acmebank-java-repo returned 403 for org.json:json:pom:20220320.0.0.rhlw-00007
   Package is quarantined or blocked: Package quarantined by a vulnerability policy: Untrusted-input parsers
```

> "Two lines: same versions, Lightwell suffix. Red Hat's builds of the versions we already run, with the security fixes backported. The suffix counts Red Hat's builds of that version: org.json 20220320 is on its seventh, and the latest adds a fix Red Hat published this month. Same upstream version, still being patched. And the firewall still blocks them."

**Show:** `acmebank-java-repo` > **Packages** > `json 20220320.0.0.rhlw-00007` > its vulnerabilities: CVE-2022-45688, CVE-2023-5072, CVE-2026-59171.

> "The firewall is doing its job. Scanners compare version numbers: 20220320.0.0.rhlw-00007 sorts below the upstream fixes. Red Hat backported the fixes into this version, and a version number can't say that. Red Hat's advisory can."

---

## Part 4: Check Red Hat's signature and advisories (3 min)

**Show:** the production Lightwell console, woodstox-core `6.0.3.rhlw-00001`: the CVE-2022-40152 fix.

> "For every Lightwell build, Red Hat publishes which upstream CVEs it fixes, as an advisory in the open OSV format, and signs the build's provenance. The check uses both."

**Run:**

```sh
demos/01-artifact-repositories/cloudsmith/run-demo.sh exempt
```

```
ALLOW woodstox-core 6.0.3.rhlw-00001: Cloudsmith reports CVE-2022-40152; all fixed per RHLW-2026-403d1e66c95ef9bb
      signed by Red Hat (cosign verified); Cloudsmith's jar matches, sha256 45a6d86df905
      tagged lightwell-advisory
      released from quarantine
KEEP  json 20220320.0.0.rhlw-00003: Cloudsmith reports CVE-2026-59171, not fixed per RHLW-2026-1da18ff8e343fdf8
      signed by Red Hat (cosign verified); Cloudsmith's jar matches, sha256 59c7694c00d9
ALLOW json 20220320.0.0.rhlw-00007: Cloudsmith reports CVE-2022-45688, CVE-2023-5072, CVE-2026-59171; all fixed per RHLW-2026-d89997f37c9b5a5d
      signed by Red Hat (cosign verified); Cloudsmith's jar matches, sha256 189f2ff2ec58
      tagged lightwell-advisory
      released from quarantine
```

> "Two checks per build. First, are these Red Hat's bytes? cosign verifies Red Hat's signed provenance, and the jar it vouches for must be the exact jar in Cloudsmith. Second, are the CVEs fixed? Every vulnerability Cloudsmith reports must be in Red Hat's advisory for that exact build."

> "Look at the middle one: an older Lightwell build of org.json. Genuinely Red Hat's, but Cloudsmith reports a CVE from this month that its advisory doesn't cover. It stays blocked. The newer build covers all three and goes through. This is exempting CVEs, not names: a Lightwell suffix alone gets nothing past the firewall."

**Show:** `acmebank-java-repo` > **Packages**: the two builds the app uses tagged `lightwell-advisory`; the upstream versions and `rhlw-00003` still quarantined.

**Run:**

```sh
demos/01-artifact-repositories/cloudsmith/run-demo.sh lightwell
```

```
   BUILD SUCCESS: Tests run: 9, Failures: 0, Errors: 0, Skipped: 0
   resolved from Cloudsmith: woodstox-core 6.0.3.rhlw-00001, json 20220320.0.0.rhlw-00007
```

> "Same app, same versions, the fixes in, nine tests pass. The firewall is still on: the unpatched 6.0.3 is still blocked for everyone else."

---

## Part 5: Wrap-up (2 min)

**Show:** the recap slide (right arrow in the slideshow, or `slides/index.html#2`).

> "Security turned on the firewall and kept it on. The team didn't need a new version or a risk exception: two version changes picked up Red Hat's fixes. Red Hat's signature proved the builds were Red Hat's, and Red Hat's advisories told the firewall exactly which CVEs they fix. Block the CVE, not the build."

---

## Reset

```sh
demos/01-artifact-repositories/cloudsmith/reset.sh
```

Deletes the policy, removes the `lightwell-advisory` tags, and releases the quarantined packages (about 5 seconds). Cached packages stay, so the next run downloads nothing new. Then run preflight.

---

## Troubleshooting

| Symptom | Fix |
|---|---|
| `Run cloudsmithenv first` | Cloudsmith variables not set in this terminal: run `cloudsmithenv` |
| Preflight `FAIL ... run reset.sh` | A previous run left the policy, a tag, or a quarantine: run `reset.sh` |
| Preflight `FAIL Lightwell advisories ...` | Red Hat changed the public OSV feed (it has renamed advisories before). Check `lightwell-advisories.py --dry-run` and update the advisory IDs in this script and in `preflight.sh` |
| `firewall.sh on` prints `WAIT Maven can still download ...` | Cloudsmith hasn't started refusing Maven yet (seen once, for a few minutes). The script checks every 15 seconds and continues when Maven gets 403; don't start Part 2's build before it does |
| `run-demo.sh upstream` or `lightwell` says `BUILD FAILURE (not a firewall block)` | Read the `[ERROR]` lines; usually the network or the Cloudsmith login (`CLOUDSMITH_USER`) |
| `exempt` prints `WAIT ... not scanned yet` | Cloudsmith hasn't scanned the build yet: wait a minute and rerun |
| `exempt` prints `KEEP` for `rhlw-00001` or `rhlw-00007` | Cloudsmith reports a CVE Red Hat's advisory doesn't list, or the provenance check failed. That is the check working; read the line before presenting |
| Someone asks why the Woodstox build (or `rhlw-00003`) shows as uploaded rather than fetched from the upstream | "Cloudsmith serves those builds from the Lightwell upstream but doesn't cache them yet, so setup copies Red Hat's unchanged builds into the repository, after verifying Red Hat's signature; org.json `rhlw-00007` shows the normal upstream path." Details and the reproduction are in [setup.md](setup.md), step 5 |
| Someone asks why a script and a tag, not a Cloudsmith policy | The trial includes Cloudsmith's standard policies, not policy as code. The check runs in [lightwell-advisories.py](lightwell-advisories.py) against Cloudsmith's own scan results and checksums; run it after scans or advisories change, for example on a schedule. The policy only skips builds the script has verified |
| Someone asks who can add the tag | Anyone with write access to the repository; in production, give that permission only to the account that runs the check. A tag on a build that isn't Red Hat's, or whose CVEs aren't covered, is removed on the next run |
| Someone asks about the Lightwell feeds in the app's `pom.xml` | The Maven mirror in `settings.xml` sends those through Cloudsmith too; builds never contact the feeds directly |
| Someone asks where the advisories come from in production | Red Hat publishes them to osv.dev (ecosystem `Red Hat Lightwell:Maven`): `lightwell-advisories.py --source osv.dev` reads them there. To verify provenance from the production feed, set `LIGHTWELL_FEED=https://packages.redhat.com/lightwell/java/remediated` and the Lightwell service account (`LW_USER`, `TOKEN`) |
