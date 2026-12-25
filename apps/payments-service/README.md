# payments-service

[![Lightwell library updates](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2FOWNER%2Flightwell-demo-payments-service%2Flightwell%2Fbadge%2Flightwell-badge.json)](https://github.com/OWNER/lightwell-demo-payments-service/pulls?q=is%3Apr+is%3Aopen+label%3Alightwell)

A small demo Maven app (`com.example.payments`) with typical open source dependencies, used by every demo. Not a production payments product.

Originally written by Anurag Saran ([anurag-saran/payments-service](https://github.com/anurag-saran/payments-service)); see [CREDITS.md](https://github.com/darbyredhat/lightwell-demos/blob/main/CREDITS.md) for what changed.

## Build

JDK 17 and Maven:

```sh
mvn -B verify
```

`pom.xml` uses community versions (for example `woodstox-core 6.0.3`) and declares the two public Lightwell demo feeds, so the Lightwell builds resolve when a demo switches to them.

## Run

```sh
java -jar target/payments-service.jar
```

It serves `/health`, `/api/smoke`, and `/api/libraries` on port 8080 (set `PORT` to change it). `/api/libraries` reports the woodstox-core and org.json versions recorded in the running jar, for example `6.0.3` or the Lightwell build `6.0.3.rhlw-00001`.

## Used by

| Demo | How |
|---|---|
| [Lightwell walkthrough](https://github.com/darbyredhat/lightwell-demos/tree/main/demos/00-getting-started/lightwell-walkthrough/) | The plugin's scanner reads this `pom.xml` |
| [Artifactory and Xray](https://github.com/darbyredhat/lightwell-demos/tree/main/demos/01-artifact-repositories/artifactory-xray/) | Built through Artifactory (a Maven mirror in that demo's `settings.xml`) |
| [Nexus](https://github.com/darbyredhat/lightwell-demos/tree/main/demos/01-artifact-repositories/nexus-trivy/) | Built through Nexus Repository (a Maven mirror in that demo's `settings.xml`) |
| [Dependabot](https://github.com/darbyredhat/lightwell-demos/tree/main/demos/02-remediation-techniques/dependabot/) | Copied into a GitHub repo with Dependabot alerts on; the GitHub plugin opens a pull request on it |
| [GitHub plugin](https://github.com/darbyredhat/lightwell-demos/tree/main/demos/02-remediation-techniques/github-plugin/) | Copied into its own GitHub repo; the plugin opens a pull request on it |
| [GitLab plugin](https://github.com/darbyredhat/lightwell-demos/tree/main/demos/02-remediation-techniques/gitlab-plugin/) | Copied into a GitLab project; the GitLab plugin opens a merge request on it |
| [Bitbucket plugin](https://github.com/darbyredhat/lightwell-demos/tree/main/demos/02-remediation-techniques/bitbucket-plugin/) | Copied into a Bitbucket repo; the Bitbucket plugin opens a pull request on it |
| [Renovate](https://github.com/darbyredhat/lightwell-demos/tree/main/demos/02-remediation-techniques/renovate/) | Copied into a GitHub repo; Renovate opens a pull request on it |
| [OpenRewrite](https://github.com/darbyredhat/lightwell-demos/tree/main/demos/02-remediation-techniques/openrewrite/) | Copied into a GitHub repo; an OpenRewrite recipe rewrites the pom and a workflow opens a pull request on it |
| [SonarQube reporting](https://github.com/darbyredhat/lightwell-demos/tree/main/demos/03-scanning/sonarqube-reporting/) | Copied locally; Trivy scans it and SonarQube gates on the findings |
| [Tekton](https://github.com/darbyredhat/lightwell-demos/tree/main/demos/02-remediation-techniques/tekton/) | Copied into a GitHub repo; OpenShift Pipelines opens a pull request on it |
| [Jenkins](https://github.com/darbyredhat/lightwell-demos/tree/main/demos/02-remediation-techniques/jenkins/) | Copied into a GitHub repo with a Jenkinsfile; a Jenkins job opens a pull request on it and Jenkins builds it through Nexus |
| [Argo CD](https://github.com/darbyredhat/lightwell-demos/tree/main/demos/02-remediation-techniques/argocd/) | Copied into a GitHub repo with a Containerfile; OpenShift Pipelines opens a pull request, builds the image after the merge, and Argo CD deploys it. `/api/libraries` shows the running versions |
| [Trivy scanning](https://github.com/darbyredhat/lightwell-demos/tree/main/demos/03-scanning/trivy/) | Copied locally three times (as it is, upstream fix, Lightwell builds) and built through Nexus; Trivy scans the copies |

In the GitHub plugin demo repo, `.github/workflows/build.yml` runs `mvn verify` on every push and pull request, and `lightwell-badge-sync.yml` refreshes the badge above after `pom.xml` changes on `main`. `OWNER` in this file and the workflows is replaced by `create-demo-repos.sh`.
