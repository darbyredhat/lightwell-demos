# SonarQube reporting on OpenShift

The same demo as [README.md](../README.md), on an OpenShift cluster instead of Podman: SonarQube runs in the project `lightwell-sonarqube`, and the steps run as the OpenShift Pipeline `lightwell-sonarqube`. The talking points and expected numbers are the same; only where you click changes.

## Setup (once per cluster)

Follow [ansible/README.md](../../../../ansible/README.md) (install), then:

```sh
oc login ...
ansible-playbook ansible/sonarqube-reporting.yml
```

It asks for a new SonarQube admin password (hidden; 12+ characters with upper and lower case, a digit, and a symbol). The password isn't stored: keep it in your password manager to sign in to the UI. The playbook creates the gate **Lightwell**, the project `lightwell-payments-service`, and a token in the Secret `sonarqube-token` for the Pipeline. It prints the SonarQube and Pipeline URLs.

Dry run once: both PipelineRuns below, then the reset.

## Before the demo

- [ ] `ansible-playbook ansible/sonarqube-reporting.yml --tags reset` (empty project, no PipelineRuns).
- [ ] Browser tabs: the SonarQube dashboard (signed in as admin), Quality Gates > **Lightwell**, and the Pipeline page from the playbook's last message.

## Presenting

| README part | On OpenShift |
|---|---|
| 1. The setup | SonarQube: Quality Gates > **Lightwell** |
| 2. Baseline: red gate | Pipeline > Actions > **Start**: `lightwell` = `false`, workspace `shared` = PersistentVolumeClaim `lightwell-cache`. Open the run: **scan-baseline** logs about 80 findings (83 on 2026-12-24); **import-baseline** logs `4 issues for SonarQube` and `Quality gate FAILED: 4 security issues`. Refresh the dashboard: Failed, 4 security issues on `pom.xml` |
| 3. Apply Lightwell builds | Start again with `lightwell` = `true`. **prepare-app** logs the two version changes and `No Java code changed` |
| 4. Rescan: still red | **scan-without-vex**, then **import-without-vex**: `Quality gate FAILED: 4 security issues`. Refresh the dashboard: still Failed |
| 5. Rescan with OpenVEX: green gate | First show the VEX statement: open `vex/lightwell.openvex.json` on GitHub and find CVE-2022-40152 (the fields to point at are in the README's Part 5). **scan-with-vex**: 0, then the totals (83, 83, 79 on 2026-12-24). **import-lightwell**: `Quality gate PASSED: 0 security issues`. Dashboard: Passed; the CVE-2022-40152 issue: Fixed; Activity: three analyses, marked Failed on the first and Passed on the third |
| 6. Wrap-up | The recap slide, as in the README |

From a terminal instead of the console:

```sh
tkn pipeline start lightwell-sonarqube -n lightwell-sonarqube -p lightwell=false -w name=shared,claimName=lightwell-cache --showlog
tkn pipeline start lightwell-sonarqube -n lightwell-sonarqube -p lightwell=true -w name=shared,claimName=lightwell-cache --showlog
```

The first run takes a few minutes longer: the cluster pulls the images, Maven fills the cache, and Trivy downloads its database. Later runs take about 2 minutes.

## Reset and teardown

```sh
ansible-playbook ansible/sonarqube-reporting.yml --tags reset      # before each presentation
ansible-playbook ansible/sonarqube-reporting.yml -e state=absent   # delete the project
```

## Troubleshooting

| Symptom | Fix |
|---|---|
| Playbook: `Log in to the cluster with cluster-admin first` | `oc login` as a cluster-admin; `oc whoami` must work |
| Playbook: `SonarQube rejected the password` | Use 12+ characters with upper and lower case, a digit, and a symbol, and rerun |
| Playbook asks for the admin password again | The stored token stopped working (for example, revoked in the UI); enter the password and it creates a new one |
| SonarQube pod restarts | `oc logs deploy/sonarqube -n lightwell-sonarqube`. Usually memory: the node needs 4 GiB free for it |
| PVCs stay `Pending` | The cluster has no default StorageClass; set one (`oc get storageclass`) |
| Pods in `ImagePullBackOff` for `docker.io/...` | Docker Hub rate limit; wait, or add a pull secret for Docker Hub to the project |
| Gate passes at baseline | The project had earlier analyses; run the reset |
| `import-*` fails with 401 | The token in `sonarqube-token` is wrong; rerun the playbook (it checks the token and asks for the password to replace it) |
| Pipeline uses old scripts | The runs clone `main` from GitHub; push your changes, or set the `revision` parameter |
