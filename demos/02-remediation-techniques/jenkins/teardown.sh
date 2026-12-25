#!/usr/bin/env bash
# Removes the Jenkins demo from Podman: the container, its volume (jobs, build history, Maven cache),
# the image, and the Podman secrets. Leaves the Keychain items, Nexus, and the GitHub repo.
#
# Usage: demos/02-remediation-techniques/jenkins/teardown.sh
set -euo pipefail

podman rm -f lightwell-jenkins >/dev/null 2>&1 && echo "OK    removed container lightwell-jenkins" || true
podman volume rm lightwell-jenkins-home >/dev/null 2>&1 && echo "OK    removed volume lightwell-jenkins-home" || true
podman rmi localhost/lightwell-jenkins >/dev/null 2>&1 && echo "OK    removed image localhost/lightwell-jenkins" || true
for secret in lightwell-jenkins-github-token lightwell-jenkins-admin-password lightwell-jenkins-nexus-password; do
  podman secret rm "$secret" >/dev/null 2>&1 && echo "OK    removed Podman secret $secret" || true
done
echo "Kept: the Keychain items, Nexus (and its user lightwell-jenkins), and the GitHub repo."
