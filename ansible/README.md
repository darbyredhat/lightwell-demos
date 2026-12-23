# Ansible: Podman demos on OpenShift

These playbooks set up the [Nexus + Trivy](../demos/01-artifact-repositories/nexus-trivy/openshift/openshift.md) and [SonarQube reporting](../demos/02-remediation-techniques/sonarqube-reporting/openshift/openshift.md) demos on an OpenShift cluster, instead of Podman on a laptop. On the cluster, the demo steps run as OpenShift Pipelines runs that you start from the console.

| Playbook | Creates |
|---|---|
| [nexus-trivy.yml](nexus-trivy.yml) | Project `lightwell-nexus-trivy`: Nexus Repository CE with the Lightwell repositories, and the Pipeline `lightwell-nexus-trivy` |
| [sonarqube-reporting.yml](sonarqube-reporting.yml) | Project `lightwell-sonarqube`: SonarQube Community Build with the Lightwell gate, and the Pipeline `lightwell-sonarqube` |

Both install the OpenShift Pipelines operator if the cluster doesn't have it. Each playbook is safe to rerun.

## Requirements

- An OpenShift 4.14+ cluster, logged in with cluster-admin (`oc login ...`; `oc whoami` works). A default StorageClass. The cluster reaches Docker Hub, quay.io, registry.access.redhat.com, github.com, packages.redhat.com, Maven Central, and mirror.gcr.io (Trivy's database).
- Route certificates your laptop trusts (true for demo.redhat.com and most managed clusters): the playbooks call the Nexus and SonarQube APIs through their Routes.
- About 4 GiB of free memory per demo, and 20 GiB of storage.
- On your laptop: `oc`, ansible-core 2.16+, and the Python `kubernetes` library in Ansible's Python.

## Install (once)

Run from the repo root:

```sh
brew install ansible                                     # or: pip install ansible-core
"$(brew --prefix ansible)/libexec/bin/pip" install kubernetes   # or: pip install kubernetes (same Python as Ansible)
ansible-galaxy collection install -r ansible/requirements.yml -p ansible/collections
```

The collection goes into `ansible/collections` (gitignored), next to the playbooks, so your global Ansible setup doesn't change.

## Run

```sh
oc login ...
ansible-playbook ansible/nexus-trivy.yml
ansible-playbook ansible/sonarqube-reporting.yml
```

The first run asks for a new admin password (hidden) for Nexus or SonarQube. Passwords and tokens are kept only in Secrets on the cluster (`nexus-admin`, `sonarqube-token`); the SonarQube admin password isn't stored. The Nexus playbook stops once for you to accept the Nexus Community Edition EULA in its UI; then run it again. The last task prints the URLs to open.

| Command | What it does |
|---|---|
| `ansible-playbook ansible/PLAYBOOK.yml` | Provision, or bring back to the expected state |
| `ansible-playbook ansible/PLAYBOOK.yml --tags reset` | Before each presentation: delete the PipelineRuns (and, for SonarQube, start the project over) |
| `ansible-playbook ansible/PLAYBOOK.yml -e state=absent` | Teardown: delete the demo's project. The OpenShift Pipelines operator stays |

## Layout

| Path | What |
|---|---|
| `roles/demo_namespace` | Login check, OpenShift Pipelines, the project, the `lightwell-cache` PVC, and the shared Tasks in `files/tekton` (clone, prepare the app, Maven, Trivy scan) |
| `roles/openshift_pipelines` | The OpenShift Pipelines Subscription (same as the Tekton demo's `setup-cluster.sh`) |
| `roles/nexus`, `roles/sonarqube` | Deployment, PVC, Service, Route, and the admin setup |
| `demos/.../openshift/tekton/` | Each demo's Pipeline (and the SonarQube import Task) |

The Pipelines clone [github.com/darbyredhat/lightwell-demos](https://github.com/darbyredhat/lightwell-demos) at `main` on every run and use the app, scripts, and VEX file from it, so changes take effect once pushed.
