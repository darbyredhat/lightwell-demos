# payments-service GitOps

What Argo CD (OpenShift GitOps) deploys for payments-service, in the OpenShift project `lightwell-argocd`. Part of the [Argo CD demo](https://github.com/darbyredhat/lightwell-demos/tree/main/demos/02-remediation-techniques/argocd/).

| File | What |
|---|---|
| `kustomization.yaml` | The image to run. `newTag` is the app commit the image was built from |
| `deployment.yaml`, `service.yaml`, `route.yaml` | The app, on port 8080, at an HTTPS Route |

Nobody edits `newTag` by hand: after a merge to the app's `main`, the `build-and-deploy` pipeline builds the image and commits the new tag here, and Argo CD rolls it out. To roll back, revert that commit.

The running app reports its library versions at `/api/libraries`.
