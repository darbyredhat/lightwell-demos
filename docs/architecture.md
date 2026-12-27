# Architecture

How the pieces in the fourteen demos fit together. All fourteen use the public Lightwell demo feeds.

## Artifactory and Xray

The Xray part (Custom Issues, watch, ignore rule) is paused until Q1 2027: JFrog Xray isn't fully compatible with Lightwell yet. The Artifactory part works.

```mermaid
flowchart LR
    subgraph Dev["Developer (no app code changes)"]
        APP["payments-service<br/>pom.xml: woodstox.version<br/>6.0.3 to 6.0.3.rhlw-00001"]
        SETTINGS["settings.xml<br/>mirror: acmebank_java_repo"]
    end

    subgraph ART["JFrog Artifactory"]
        ACME["acmebank_java_repo<br/>(company virtual)"]
        subgraph LW["lightwell-java (virtual)"]
            REM["1. lightwell-java-remediated<br/>(remote)"]
            VAL["2. lightwell-java-validated<br/>(remote)"]
        end
        MC["maven-central<br/>(remote)"]
    end

    subgraph XR["JFrog Xray"]
        CI["Custom Issues<br/>(Lightwell OSV)"]
        W["Watch + policy<br/>lightwell-demo-watch"]
        IR["Ignore rule<br/>XRAY-255585 on 6.0.3.rhlw-00001"]
    end

    subgraph RH["Red Hat Lightwell (packages.redhat.com)"]
        RHREM["java/remediated/"]
        RHVAL["java/validated/"]
        OSV["OSV advisories"]
    end

    CENTRAL["Maven Central"]

    APP --> SETTINGS --> ACME
    ACME -->|"first"| LW
    ACME -->|"then"| MC
    REM --> RHREM
    VAL --> RHVAL
    MC --> CENTRAL
    OSV -->|"lightwell-xray-sync"| CI
    W -. "scans" .-> REM
    W -. "scans" .-> VAL
```

1. **Remotes per Lightwell tier:** `lightwell-java-remediated` and `lightwell-java-validated`. On production feeds, the Lightwell service account is set once on each remote. Predisclosure (production only) would be a third remote, first in order.
2. **`lightwell-java` virtual:** remediated first, then validated.
3. **Company virtual `acmebank_java_repo`:** `lightwell-java` first, then `maven-central`, so ordinary dependencies still resolve.
4. **Developers** keep one Maven mirror pointing at the company repository. To adopt a fix, they change one version in `pom.xml`.
5. **Xray** gets Red Hat's Lightwell OSV advisories as Custom Issues (`tools/lightwell-xray-sync`), so it shows the Lightwell fix version next to the upstream one. An ignore rule records that JFrog's version-based finding doesn't apply to the Lightwell build.

## GitHub plugin

```mermaid
flowchart LR
    subgraph PLUGIN["OWNER/lightwell-demo-plugin"]
        WF["Lightwell Remediate<br/>(workflow)"]
        CAT["catalog.json"]
    end
    subgraph APPREPO["OWNER/lightwell-demo-payments-service"]
        POM["pom.xml"]
        PR["Pull request<br/>lightwell/remediations"]
        BUILD["Build (mvn verify)"]
        BADGE["Badge sync<br/>lightwell/badge"]
    end
    OSV["Lightwell OSV<br/>(CVEs fixed)"]

    WF -->|"scan"| POM
    CAT --> WF
    OSV --> WF
    WF -->|"opens"| PR
    PR --> BUILD
    PR -->|"merge"| BADGE
```

1. The plugin's workflow checks out the app, scans its poms against the catalog, and looks up the CVEs each Lightwell build fixes.
2. It pushes the version bumps to `lightwell/remediations` and opens a pull request with the CVE and CVSS table.
3. The app's CI builds and tests the Lightwell versions on the PR.
4. After merge, the app's badge sync rescans and updates the README badge.

## Dependabot alerts

```mermaid
flowchart LR
    subgraph PLUGIN["OWNER/lightwell-demo-plugin"]
        WF["Lightwell Remediate<br/>(workflow)"]
    end
    subgraph APPREPO["OWNER/lightwell-demo-payments-dependabot"]
        POM["pom.xml"]
        PR["Pull request<br/>lightwell/remediations"]
        BUILD["Build (mvn verify)"]
        SUB["Dependency submission<br/>(on push to main)"]
    end
    GRAPH["Dependency graph"]
    ALERTS["Dependabot alerts<br/>(GitHub Advisory Database)"]

    WF -->|"opens"| PR
    PR --> BUILD
    PR -->|"merge"| POM
    POM --> SUB
    SUB --> GRAPH
    GRAPH --> ALERTS
```

1. On every push to `main`, the app's **Dependency submission** workflow submits the resolved Maven dependencies (GitHub's own pom parsing doesn't resolve the `${...}` version properties).
2. Dependabot raises alerts from GitHub's advisory data, which recommends upgrades (woodstox `6.4.0`).
3. The GitHub plugin opens a pull request with the Lightwell builds of the same versions; CI builds and tests it, and a person merges.
4. The graph then shows the Lightwell versions, but the alerts stay open: GitHub compares version numbers. A person dismisses each one as "Inaccurate", citing Red Hat's Lightwell advisory.

Dependabot version updates can't open the Lightwell PR themselves: Dependabot only proposes versions with the same suffix as the current one.

## Snyk

```mermaid
flowchart LR
    subgraph PLUGIN["OWNER/lightwell-demo-plugin"]
        WF["Lightwell Remediate<br/>(workflow)"]
    end
    subgraph APPREPO["OWNER/lightwell-demo-payments-snyk"]
        POM["pom.xml"]
        PR["Pull request<br/>lightwell/remediations"]
        BUILD["Build (mvn verify)"]
    end
    subgraph SNYK["Snyk (app.snyk.io)"]
        PROJ["Project pom.xml<br/>(issues, ignores)"]
        CHECK["security/snyk<br/>(pull request check)"]
    end

    WF -->|"opens"| PR
    PR --> BUILD
    PR -->|"webhook"| CHECK
    PR -->|"merge"| POM
    POM -->|"Retest now"| PROJ
```

1. Snyk imports the repo through its GitHub integration and reads `pom.xml` directly (it resolves the `${...}` version properties). Its issues recommend upgrades (woodstox `6.4.0`); its fix PR for SnakeYAML 2.0 fails the build.
2. The GitHub plugin opens a pull request with the Lightwell builds of the same versions; the build and Snyk's check (no new issues) pass, and a person merges.
3. After a retest, Snyk still flags the Lightwell versions: it compares version numbers. A person ignores each issue as "Not vulnerable", citing Red Hat's Lightwell advisory. Snyk's ignores are per issue, not per version.

## Provenance

Every Lightwell build is published with a CycloneDX SBOM, a Sigstore bundle with signed SLSA provenance, and a GPG signature. `demos/00-getting-started/lightwell-walkthrough/verify-provenance.sh` downloads them and uses `cosign verify-blob-attestation` with Red Hat's provenance public key to check that the JAR's digest matches the signed statement.

## Nexus Repository and Trivy

The same layout as the Artifactory and Xray demo's Artifactory part, with Nexus proxies and groups, and Trivy as the scanner. Nexus Repository Community Edition and Trivy run locally in Podman.

```mermaid
flowchart LR
    subgraph Dev["Developer (no app code changes)"]
        APP["payments-service<br/>pom.xml: woodstox.version<br/>6.0.3 to 6.0.3.rhlw-00001"]
        SETTINGS["settings.xml<br/>mirror: acmebank_java_repo"]
    end

    subgraph NX["Nexus Repository (Podman, localhost:8081)"]
        ACME["acmebank_java_repo<br/>(company group)"]
        subgraph LW["lightwell-java (group)"]
            REM["1. lightwell-java-remediated<br/>(proxy)"]
            VAL["2. lightwell-java-validated<br/>(proxy)"]
        end
        MC["maven-central<br/>(proxy, Nexus default)"]
    end

    subgraph RH["Red Hat Lightwell (packages.redhat.com)"]
        RHREM["java/remediated/"]
        RHVAL["java/validated/"]
    end

    CENTRAL["Maven Central"]

    APP --> SETTINGS --> ACME
    ACME -->|"first"| LW
    ACME -->|"then"| MC
    REM --> RHREM
    VAL --> RHVAL
    MC --> CENTRAL
```

1. **Proxies per Lightwell tier:** on production feeds, the Lightwell service account is set once on each proxy (HTTP Authentication).
2. **Groups:** `lightwell-java` (remediated, then validated) inside the company group `acmebank_java_repo`, before `maven-central`.
3. **SSRF protection** stays on, with `packages.redhat.com` allowed, because it resolves to private addresses on the Red Hat network.

```mermaid
flowchart LR
    OSV["Lightwell OSV advisories<br/>(RHLW-..., Red Hat Lightwell:Maven)"]
    GEN["vex/generate-vex.py"]
    VEX["lightwell.openvex.json<br/>(status fixed, per build PURL)"]
    M2["Maven repository<br/>(filled through Nexus)"]
    TRIVY["Trivy fs --offline-scan<br/>(Podman)"]
    APP["payments-service copy<br/>(baseline, remediated)"]

    OSV --> GEN --> VEX
    APP --> TRIVY
    M2 --> TRIVY
    VEX -->|"--vex"| TRIVY
```

4. **Trivy** scans a copy of the app offline, reading poms from the Maven repository Nexus filled, so it never calls Maven Central.
5. **Without VEX**, Trivy still flags the Lightwell builds: it compares version numbers, and `6.0.3.rhlw-00001` sorts below the upstream fix `6.4.0`.
6. **With VEX**, each Lightwell advisory becomes OpenVEX statements with status `fixed` for that exact build, and Trivy drops those findings (78 to 74 for payments-service).

## GitLab plugin

```mermaid
flowchart LR
    subgraph PLUGIN["GROUP/lightwell-demo-plugin"]
        PIPE["Lightwell Remediate<br/>(.gitlab-ci.yml, Run pipeline form)"]
        CAT["lightwell/catalog.json<br/>(same as the GitHub plugin)"]
    end
    subgraph APPPROJ["GROUP/lightwell-demo-payments-service"]
        POM["pom.xml"]
        MR["Merge request<br/>lightwell/remediations"]
        VERIFY["Pipeline (mvn verify)"]
    end
    OSV["Lightwell OSV<br/>(CVEs fixed)"]

    PIPE -->|"scan"| POM
    CAT --> PIPE
    OSV --> PIPE
    PIPE -->|"opens (LIGHTWELL_TOKEN)"| MR
    MR --> VERIFY
```

1. The plugin's pipeline clones the app with `LIGHTWELL_TOKEN` and runs the GitHub plugin's scanner, CVE lookup, and pom edits, unchanged.
2. It pushes the version bumps to `lightwell/remediations` and opens a merge request through the GitLab API (`open_mr.py`), with the CVE and CVSS table.
3. The app's pipeline builds and tests the Lightwell versions on the merge request.

## Bitbucket plugin

```mermaid
flowchart LR
    subgraph PLUGIN["WORKSPACE/lightwell-demo-plugin"]
        PIPE["custom: lightwell-remediate<br/>(bitbucket-pipelines.yml, Run pipeline variables)"]
        CAT["lightwell/catalog.json<br/>(same as the GitHub plugin)"]
    end
    subgraph APPREPO["WORKSPACE/lightwell-demo-payments-service"]
        POM["pom.xml"]
        PR["Pull request<br/>lightwell/remediations"]
        VERIFY["Pipeline (mvn verify)"]
    end
    OSV["Lightwell OSV<br/>(CVEs fixed)"]

    PIPE -->|"scan"| POM
    CAT --> PIPE
    OSV --> PIPE
    PIPE -->|"opens (LIGHTWELL_TOKEN)"| PR
    PR --> VERIFY
```

1. The plugin's custom pipeline clones the app with `LIGHTWELL_TOKEN` (an Atlassian API token, secured variable) and runs the GitHub plugin's scanner, CVE lookup, and pom edits, unchanged.
2. It pushes the version bumps to `lightwell/remediations` and opens a pull request through the Bitbucket REST API (`open_pr.py`), with the CVE and CVSS table.
3. The app's pull request pipeline builds and tests the Lightwell versions.

## Renovate

```mermaid
flowchart LR
    subgraph APPREPO["OWNER/lightwell-demo-payments-renovate"]
        CFG["renovate.json<br/>(Red Hat preset java-remediated)"]
        POM["pom.xml<br/>(renovate: annotations)"]
        WF["Renovate workflow<br/>(RENOVATE_TOKEN)"]
        PR["Pull request<br/>renovate/lightwell"]
        BUILD["Build (mvn verify)"]
    end
    PRESET["lightwell-experience/<br/>renovate-config"]
    FEED["Lightwell public demo feed<br/>(maven-metadata.xml)"]

    PRESET -->|"extends"| CFG
    CFG --> WF
    WF -->|"reads"| POM
    WF -->|"looks up"| FEED
    WF -->|"opens"| PR
    PR --> BUILD
```

1. The workflow runs Renovate on the repo. `renovate.json` extends Red Hat's preset, which keeps the upstream version and allows only Lightwell builds of it.
2. Renovate reads the annotated version properties, looks up each library on the public demo feed, and groups the Lightwell builds it finds into one pull request.
3. The app's CI builds and tests the Lightwell versions on the pull request.

## OpenRewrite

```mermaid
flowchart LR
    subgraph APPREPO["OWNER/lightwell-demo-payments-openrewrite"]
        RECIPE["rewrite.yml<br/>(UpgradeDependencyVersion)"]
        POM["pom.xml<br/>(version properties)"]
        WF["OpenRewrite workflow<br/>(OPENREWRITE_TOKEN)"]
        PR["Pull request<br/>openrewrite/lightwell"]
        BUILD["Build (mvn verify)"]
    end
    FEED["Lightwell public demo feed<br/>(maven-metadata.xml)"]

    RECIPE --> WF
    WF -->|"rewrites"| POM
    WF -->|"looks up"| FEED
    WF -->|"opens"| PR
    PR --> BUILD
```

1. The workflow runs the OpenRewrite Maven plugin with the recipe in `rewrite.yml`. Each step keeps the upstream version and picks its newest Lightwell build (`.rhlw-` pattern).
2. OpenRewrite looks up each library on the repositories the pom declares (the public demo feeds) and updates the version properties.
3. `peter-evans/create-pull-request` commits `pom.xml` to `openrewrite/lightwell` and opens one pull request, with the token so the app's CI builds and tests the Lightwell versions on it.

## GitHub Copilot

```mermaid
flowchart LR
    DEV["Developer<br/>(plain-language request)"]
    subgraph LAPTOP["Laptop"]
        COPILOT["GitHub Copilot<br/>(VS Code, agent mode)"]
        SKILL["~/.copilot/skills/lightwell-transform<br/>(SKILL.md, pom-compare.py,<br/>git-workflow.py, catalog.json)"]
        CLONE["~/lightwell-copilot-demo/<br/>lightwell-clones"]
    end
    subgraph APPREPO["OWNER/lightwell-demo-payments-copilot"]
        PR["Pull request<br/>lightwell-remediation-updates"]
        BUILD["Build (mvn verify)"]
    end

    DEV --> COPILOT
    COPILOT -->|"follows"| SKILL
    SKILL -->|"clones, audits, edits"| CLONE
    CLONE -->|"push and gh pr create"| PR
    PR --> BUILD
```

1. Copilot matches the request to the skill and follows `SKILL.md`: it clones the repo and runs `pom-compare.py` against `catalog.json` (generated from the shared catalog, in the Lightwell console's format).
2. It asks which scope to change, edits the version properties, and reruns the audit.
3. With approval, `git-workflow.py` commits to `lightwell-remediation-updates`, pushes with the presenter's `gh` login, and opens the pull request. The app's CI builds and tests the Lightwell version on it.

## On OpenShift (Nexus + Trivy, SonarQube reporting)

The two Podman demos can also run on an OpenShift cluster. An Ansible playbook ([ansible/README.md](../ansible/README.md)) deploys Nexus or SonarQube, and the demo steps run as an OpenShift Pipeline the presenter starts twice (`lightwell=false`, then `true`).

```mermaid
flowchart LR
    LAPTOP["Laptop<br/>oc login + ansible-playbook"]
    subgraph OCP["OpenShift project (lightwell-nexus-trivy or lightwell-sonarqube)"]
        SVC["Nexus or SonarQube<br/>(Deployment, PVC, Route)"]
        SECRET["Secret<br/>nexus-admin or sonarqube-token"]
        subgraph PIPE["Pipeline (Tekton)"]
            CLONE["clone lightwell-demos"] --> PREP["prepare-app<br/>(Lightwell builds if lightwell=true)"]
            PREP --> MVN["Maven"] --> TRIVY["Trivy scans<br/>(with VEX if lightwell=true)"]
            TRIVY --> IMPORT["SonarQube import<br/>(SonarQube demo)"]
        end
        CACHE["PVC lightwell-cache<br/>(Maven repo, Trivy DB)"]
    end

    LAPTOP -->|"provisions"| SVC
    LAPTOP -->|"stores"| SECRET
    MVN -->|"through Nexus (Nexus demo)"| SVC
    IMPORT --> SVC
    SECRET --> PIPE
    PIPE --- CACHE
```

## SonarQube reporting

```mermaid
flowchart LR
    APP["payments-service copy<br/>(~/.cache/lightwell-sonarqube)"]
    TRIVY["Trivy 0.74.0<br/>(Podman, --offline-scan)"]
    VEX["lightwell.openvex.json<br/>(from Lightwell's OSV feed)"]
    CONV["trivy-to-sonar.py<br/>(Generic Issue Import)"]
    subgraph SQ["SonarQube Community Build (Podman, localhost:9000)"]
        PROJ["lightwell-payments-service"]
        GATE["Gate: Lightwell<br/>security issues > 0 fails"]
    end

    APP --> TRIVY
    VEX -->|"--vex (verify step)"| TRIVY
    TRIVY -->|"JSON report"| CONV
    CONV -->|"mvn sonar:sonar<br/>externalIssuesReportPaths"| PROJ
    PROJ --> GATE
```

1. Trivy scans a copy of the app. The converter keeps the findings in the libraries Lightwell remediates and writes them as external security issues on `pom.xml`.
2. The Maven scanner sends them to SonarQube with the analysis. At baseline, the Lightwell gate fails.
3. After the copy moves to Lightwell builds, Trivy still flags them (it compares version numbers) until it reads the Lightwell OpenVEX file. With it, no issues are imported and the gate passes.

## Trivy scanning

```mermaid
flowchart LR
    subgraph PREP["prep.sh (off camera)"]
        NEXUS["Nexus acmebank_java_repo<br/>(Lightwell feeds, then Maven Central)"]
        M2["Demo Maven repository<br/>(~/.cache/lightwell-trivy-scanning/m2)"]
        COPIES["baseline/, upstream-fix/, lightwell/"]
    end
    TRIVY["Trivy 0.74.0<br/>(Podman, --offline-scan)"]
    VEX["lightwell.openvex.json<br/>(from Lightwell's OSV feed)"]
    SBOM["lightwell.cdx.json<br/>(CycloneDX)"]

    NEXUS -->|"mvn"| M2
    COPIES --> TRIVY
    M2 --> TRIVY
    VEX -->|"--vex"| TRIVY
    TRIVY -->|"--format cyclonedx"| SBOM
    SBOM -->|"trivy sbom --vex"| TRIVY
```

1. Off camera, `prep.sh` makes three copies of the app (as it is; SnakeYAML at Trivy's fix, 2.0; Lightwell builds), resolves them through Nexus into a demo Maven repository, and refreshes Trivy's database.
2. On camera, Trivy scans the copies: the baseline, then the Lightwell copy without and with the Lightwell OpenVEX file. `--show-suppressed` lists the CVEs the VEX cleared.
3. The same VEX on the upstream baseline clears nothing, and a CycloneDX SBOM of the Lightwell copy gives the same result as the scan.

## OpenShift Pipelines

```mermaid
flowchart LR
    subgraph GH["GitHub"]
        APPREPO["OWNER/lightwell-demo-payments-tekton<br/>(no workflows)"]
        PR["Pull request<br/>lightwell/remediations"]
        HOOK["Webhook<br/>(pull_request)"]
    end
    subgraph OCP["OpenShift project lightwell-demo"]
        REM["Pipeline lightwell-remediate<br/>(started by hand)"]
        EL["Route + EventListener<br/>github-listener"]
        VER["Pipeline pr-verify<br/>(mvn verify, warm Maven cache)"]
        SEC["Secrets<br/>lightwell-github-token,<br/>github-webhook-secret"]
    end
    SCRIPTS["lightwell-demos at tag demo-tekton-v1<br/>(scan_poms.py, catalog)"]

    SCRIPTS -->|"cloned"| REM
    APPREPO -->|"cloned"| REM
    REM -->|"pushes, opens"| PR
    PR --> HOOK
    HOOK -->|"signed event"| EL
    EL -->|"starts"| VER
    VER -->|"commit status tekton/mvn-verify"| PR
    SEC -.-> REM
    SEC -.-> VER
```

1. `lightwell-remediate` clones the app and the GitHub plugin's scripts, runs the same scanner, CVE lookup, and pom edits, pushes `lightwell/remediations`, and opens the pull request through the GitHub API.
2. GitHub's webhook posts the `pull_request` event to the EventListener's Route; the `github` interceptor checks its signature against `github-webhook-secret`.
3. `pr-verify` marks the commit pending, runs `mvn verify` on the persistent `maven-cache` volume (dependencies stay between runs), and reports success or failure as the check `tekton/mvn-verify` on the pull request.
4. A repository ruleset makes `tekton/mvn-verify` required on `main`, so the pull request can't merge until it passes.

## Argo CD

```mermaid
flowchart LR
    subgraph GH["GitHub"]
        APPREPO["OWNER/lightwell-demo-payments-argocd<br/>(Containerfile, no workflows)"]
        PR["Pull request<br/>lightwell/remediations"]
        GITOPS["OWNER/lightwell-demo-payments-gitops<br/>(kustomization.yaml: newTag)"]
    end
    subgraph OCP["OpenShift project lightwell-argocd"]
        REM["Pipeline lightwell-remediate<br/>(started by hand)"]
        EL["Route + EventListener<br/>github-listener"]
        VER["Pipeline pr-verify"]
        BUILD["Pipeline build-and-deploy<br/>(mvn package, Buildah)"]
        REG["Internal registry<br/>payments-service:commit"]
        DEP["Deployment payments-service<br/>Route: /api/libraries"]
    end
    ARGO["Argo CD<br/>(openshift-gitops)"]

    REM -->|"pushes, opens"| PR
    PR -->|"webhook: pull_request"| EL
    EL --> VER
    VER -->|"commit status tekton/mvn-verify"| PR
    PR -->|"merged: webhook push"| EL
    EL --> BUILD
    BUILD --> REG
    BUILD -->|"commits newTag"| GITOPS
    GITOPS -->|"webhook: push"| ARGO
    ARGO -->|"syncs"| DEP
    REG -.->|"image"| DEP
```

1. `lightwell-remediate` and `pr-verify` are the Tekton demo's Pipelines, applied as they are: the pull request with the Lightwell builds, and the required check `tekton/mvn-verify`.
2. The merge's `push` event starts `build-and-deploy`: `mvn package` (tests included) on the persistent `maven-cache` volume, a Buildah image pushed to the internal registry and tagged with the commit's first 7 characters, and a commit of that tag to the GitOps repo.
3. The GitOps repo's webhook tells Argo CD, which syncs the Application `lightwell-payments-service` (automated, prune, self-heal) and rolls out the new image.
4. The app's `/api/libraries` reads the library versions from its own jar, so the running pod shows `woodstox-core 6.0.3`, then `6.0.3.rhlw-00001`.
5. `ansible/argocd.yml` sets it all up (operators, project, Tekton, baseline image, Application, webhooks, ruleset); `--tags reset` moves both repos back to `demo-start`, and Argo CD rolls back.

## Jenkins

```mermaid
flowchart LR
    subgraph GH["GitHub"]
        APPREPO["OWNER/lightwell-demo-payments-jenkins<br/>(Jenkinsfile: mvn verify)"]
        PR["Pull request<br/>lightwell/remediations"]
    end
    subgraph POD["Podman on the laptop"]
        subgraph JEN["Jenkins (localhost:8090)"]
            REM["Job lightwell-remediate<br/>(started by hand; scripts in the image)"]
            MB["Multibranch job payments-service<br/>(polls GitHub every minute)"]
        end
        NEXUS["Nexus: acmebank_java_repo<br/>(Lightwell feeds, then Maven Central)"]
    end

    APPREPO -->|"cloned"| REM
    REM -->|"pushes, opens"| PR
    PR -->|"found by polling"| MB
    MB -->|"mvn, read-only user"| NEXUS
    MB -->|"commit status jenkins/mvn-verify"| PR
```

1. `lightwell-remediate` clones the app and runs the GitHub plugin's scanner, CVE lookup, and pom edits (baked into the image by `start.sh`), pushes `lightwell/remediations`, and opens the pull request through the GitHub API.
2. The multibranch job `payments-service` (GitHub Branch Source) finds the pull request on its next scan and runs the app's own `Jenkinsfile`. Maven settings for every job send downloads through `acmebank_java_repo` on the Nexus demo's Nexus.
3. The build reports `jenkins/mvn-verify` as a commit status, and a repository ruleset makes it required on `main`.
4. Jenkins is configured as code (Configuration as Code and Job DSL); the GitHub token and passwords come from the macOS Keychain as Podman secrets.
