# Nexus + Trivy on OpenShift

The same demo as [README.md](../README.md), on an OpenShift cluster instead of Podman: Nexus runs in the project `lightwell-nexus-trivy`, and the steps run as the OpenShift Pipeline `lightwell-nexus-trivy`. The talking points and expected numbers are the same; only where you click changes.

## Setup (once per cluster)

Follow [ansible/README.md](../../../../ansible/README.md) (install), then:

```sh
oc login ...
ansible-playbook ansible/nexus-trivy.yml
```

1. It asks for a new Nexus admin password (hidden) and keeps it in the Secret `nexus-admin`.
2. It stops and asks you to accept the Nexus Community Edition EULA: open the Nexus URL it prints, sign in as `admin`, and accept it. The playbook doesn't accept it for you.
3. Run the playbook again. It creates the Lightwell repositories (with [setup-repos.sh](../setup-repos.sh)) and prints the Nexus and Pipeline URLs.

Dry run once: both PipelineRuns below, then the reset.

## Before the demo

- [ ] `ansible-playbook ansible/nexus-trivy.yml --tags reset` (deletes old PipelineRuns).
- [ ] Browser tabs: the Nexus URL (signed in as admin, Browse > `acmebank_java_repo`) and the Pipeline page from the playbook's last message.

## Presenting

| README part | On OpenShift |
|---|---|
| 1. The setup | Nexus UI: the same repositories (`acmebank_java_repo` > `lightwell-java` > remediated, validated; then `maven-central`) |
| 2. Baseline scan | Pipeline > Actions > **Start**: `lightwell` = `false`, workspace `shared` = PersistentVolumeClaim `lightwell-cache`. Open the run: **resolve-through-nexus**, then **scan-baseline** logs `78 findings in total; 4 in the libraries Lightwell covers` |
| 3. Lightwell builds | Start again with `lightwell` = `true`. **prepare-app** logs the two version changes; **verify-through-nexus** logs `Tests run: 9` and `BUILD SUCCESS`. In Nexus, the `.rhlw-` jars are now cached in `lightwell-java-remediated` |
| 4. Scan with VEX | **scan-without-vex**: still 78 (scanners compare version numbers). **scan-with-vex**: 74, then `Findings: baseline 78, remediated without VEX 78, with VEX 74` |
| 5. Wrap-up | The recap slide, as in the README |

From a terminal instead of the console:

```sh
tkn pipeline start lightwell-nexus-trivy -n lightwell-nexus-trivy -p lightwell=false -w name=shared,claimName=lightwell-cache --showlog
tkn pipeline start lightwell-nexus-trivy -n lightwell-nexus-trivy -p lightwell=true -w name=shared,claimName=lightwell-cache --showlog
```

The first run takes a few minutes longer: the cluster pulls the images, Maven fills the cache through Nexus, and Trivy downloads its database. Later runs take about 2 minutes.

## Reset and teardown

```sh
ansible-playbook ansible/nexus-trivy.yml --tags reset      # before each presentation
ansible-playbook ansible/nexus-trivy.yml -e state=absent   # delete the project
```

A baseline run (`lightwell=false`) also starts the reports over, so you can present again without a reset.

## Troubleshooting

| Symptom | Fix |
|---|---|
| Playbook: `Log in to the cluster with cluster-admin first` | `oc login` as a cluster-admin; `oc whoami` must work |
| Playbook waits for Nexus, then fails | `oc logs deploy/nexus -n lightwell-nexus-trivy`. If it can't write to `/nexus-data` as OpenShift's random UID, rerun with `-e nexus_anyuid=true` |
| PVCs stay `Pending` | The cluster has no default StorageClass; set one (`oc get storageclass`) |
| Pods in `ImagePullBackOff` for `docker.io/...` | Docker Hub rate limit; wait, or add a pull secret for Docker Hub to the project |
| Playbook: certificate errors calling the Route | Your laptop doesn't trust the cluster's ingress certificate; add its CA to your trust store |
| `resolve-through-nexus` fails with 401 | The Secret `nexus-admin` doesn't match the Nexus password; delete the Secret and the Nexus data PVC, then rerun the playbook (or teardown and provision) |
| `verify-through-nexus` fails with 403 | The EULA isn't accepted yet; accept it in the Nexus UI |
| Pipeline uses old scripts | The runs clone `main` from GitHub; push your changes, or set the `revision` parameter |
