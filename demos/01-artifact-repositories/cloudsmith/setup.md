# Cloudsmith demo setup (once per presenter)

Cloudsmith is SaaS: the demo runs in a Cloudsmith workspace (a free 14-day trial works). No Lightwell credentials are needed for the public demo feeds. Run every command from the repo root.

## 1. Tools

- Java 17, Maven, Python 3.10 or later, `curl` (see [docs/setup.md](../../../docs/setup.md)).
- cosign: `brew install cosign` (verifies Red Hat's signed provenance; verified with 3.1.6).

## 2. Workspace

1. Start a trial at [cloudsmith.com](https://cloudsmith.com) and create a workspace (this repo's scripts were verified with `lightwell-demo`).
2. Note your workspace slug (from `app.cloudsmith.com/<workspace>`) and your user slug (avatar > profile, shown as `@<user>`).

The trial includes 500 MB of storage and 1 GB of bandwidth. The demo's builds cache about 590 MB in Cloudsmith (over the plan limit; the trial allows up to 4 GB) and download about 70 MB per clean build. Preflight prints both.

The demo uses Cloudsmith's standard vulnerability policies, which the trial includes. Policy as code (Rego) needs a paid plan, so the advisory check runs in a script instead (see the README's Troubleshooting).

## 3. API key and `cloudsmithenv`

Create a key under avatar > **Personal API keys**. Cloudsmith shows it once. In a terminal (not an AI chat or a shared screen), store it in the macOS Keychain:

```sh
read -rs "CS_KEY?Cloudsmith API key: " && echo && \
security add-generic-password -U -a "$USER" -s lightwell-cloudsmith-api-key -w "$CS_KEY"; unset CS_KEY
```

Add this function to `~/.zshrc` with your slugs, then open a new terminal:

```sh
cloudsmithenv() {
  export CLOUDSMITH_WORKSPACE="<workspace>"
  export CLOUDSMITH_USER="<user>"
  export CLOUDSMITH_API_KEY="$(security find-generic-password -a "$USER" -s lightwell-cloudsmith-api-key -w)"
  [ -n "$CLOUDSMITH_API_KEY" ] && echo "Cloudsmith variables loaded for $CLOUDSMITH_WORKSPACE" || echo "Cloudsmith API key not found in the Keychain" >&2
}
```

Run `cloudsmithenv` in the demo terminal. Don't save the key in `~/.zshrc`, a file in this repo, or IDE terminal settings.

## 4. Repository and upstreams

```sh
demos/01-artifact-repositories/cloudsmith/setup-repos.sh
```

| Result | Notes |
|---|---|
| `acmebank-java-repo` | Private repository: the company repository, like `acmebank_java_repo` in the Nexus demo |
| Upstream 1: `lightwell-java-remediated` | Public Lightwell demo feed, Cache and Proxy |
| Upstream 2: `lightwell-java-validated` | Public Lightwell demo feed, Cache and Proxy |
| Upstream 3: `maven-central` | Maven Central, Cache and Proxy |

Cloudsmith tries upstreams in priority order (lowest number first). The script is safe to rerun: it skips the repository and any upstream whose URL is already set up, and changes nothing that exists.

[settings.xml](settings.xml) sends every Maven download through `acmebank-java-repo`, so the app's `pom.xml` stays unchanged.

## 5. Import two Lightwell builds (workaround)

```sh
demos/01-artifact-repositories/cloudsmith/import-lightwell-build.sh
```

The script imports `woodstox-core 6.0.3.rhlw-00001` (the app's build) and `json 20220320.0.0.rhlw-00003` (the older org.json build Part 4 keeps out). For each, it downloads the jar and pom from the public Lightwell feed, checks them against the feed's `.sha256` files, verifies the jar against Red Hat's signed SLSA provenance with cosign ([pnc-provenance-signing-key-1.pub](pnc-provenance-signing-key-1.pub), Red Hat PNC Provenance Signing Key 1), and uploads them unchanged. It skips a build that is already there. Cloudsmith's edge cache can keep serving the earlier proxied copy for up to 10 minutes after the import.

**Why (found 2026-12-26):** Cloudsmith serves these builds from the Lightwell upstream but never caches them. A package that isn't cached isn't scanned or covered by policies, so the firewall couldn't see it. org.json's `rhlw-00007` build, from the same upstream, caches normally. Not yet reported: Cloudsmith support is closed over the 2026 holidays. Until it's fixed, run this step.

**Likely trigger:** both uncached builds have `.sha256` files but no `.sha512`. `json 20220320.0.0.rhlw-00007` has both and caches; Maven Central's `woodstox-core 6.5.0` has neither and caches.

**Reproduction** (with `cloudsmithenv` loaded):

1. Create a repository `lw-cache-test` with one Maven upstream, Cache and Proxy, to `https://packages.redhat.com/lightwell/public-lightwell-demo/java/remediated/`.
2. Fetch both builds through it:
   ```sh
   D="https://dl.cloudsmith.io/basic/$CLOUDSMITH_WORKSPACE/lw-cache-test/maven"
   for p in com/fasterxml/woodstox/woodstox-core/6.0.3.rhlw-00001/woodstox-core-6.0.3.rhlw-00001 \
            org/json/json/20220320.0.0.rhlw-00007/json-20220320.0.0.rhlw-00007; do
     for e in pom jar; do curl -s -o /dev/null -u "$CLOUDSMITH_USER:$CLOUDSMITH_API_KEY" -w "%{http_code} $p.$e\n" "$D/$p.$e"; done
   done
   ```
3. After a few minutes, the repository's packages list only `json 20220320.0.0.rhlw-00007`. Both builds return 200, but Woodstox responses keep the header `x-upstream: packages.redhat.com` (passed through, not cached). Nothing is marked failed in the package list or the audit log.

What was ruled out: the feed serves the Woodstox jar, pom, `.sha1`, `.md5`, `.sha256` and `.asc`, and all checksums and the ETag (SHA-256) match the files. HEAD, gzip and range requests behave the same as for org.json. The pom's coordinates are correct, and its parent (`com.fasterxml:oss-parent:37`) is on Maven Central.

**When it's fixed:** delete the two uploaded packages from `acmebank-java-repo`, fetch each once through the repository, and check that they're listed without running this step.

## 6. Warm the caches and do a dry run

```sh
demos/01-artifact-repositories/cloudsmith/run-demo.sh warm
demos/01-artifact-repositories/cloudsmith/preflight.sh
```

`warm` builds both versions of the app through Cloudsmith with the firewall off (about 90 seconds the first time, 15 seconds after), so the demo's builds take seconds. Then run the demo's commands once in order (`firewall.sh on`, `run-demo.sh upstream`, `run-demo.sh lightwell`, `run-demo.sh exempt`, `run-demo.sh lightwell`) and `reset.sh`.

## Troubleshooting setup

| Symptom | Fix |
|---|---|
| `Set CLOUDSMITH_API_KEY (run cloudsmithenv)` | Run `cloudsmithenv` in this terminal |
| `cloudsmithenv` says the key isn't in the Keychain, or every call returns 401 | Store the key again (step 3); `-U` replaces the existing item. An empty item means the paste didn't reach the prompt |
| `setup-repos.sh` fails creating the repository | Check the workspace slug in `app.cloudsmith.com/<workspace>` |
| Maven gets `401 Unauthorized` | `CLOUDSMITH_USER` isn't your user slug, or `cloudsmithenv` wasn't run |
| A build fails resolving `woodstox-core:6.0.3.rhlw-00001` | Rerun `import-lightwell-build.sh` (step 5) |
| `import-lightwell-build.sh` fails `doesn't match Red Hat's signed provenance` | Don't upload the build. Check the feed URL and rerun; if it persists, the feed's jar isn't the one Red Hat signed |
