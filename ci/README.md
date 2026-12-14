# ci/: the steps of the Jenkins pipeline

The `Jenkinsfile` only calls these scripts, so each step can also be run by hand inside the DEV VM (`vagrant ssh`, `cd /vagrant`).

| Script | What it does |
| --- | --- |
| `lib.sh` | Shared: the image list, where each Dockerfile is, the tag (git SHA, 7 characters) |
| `changed-services.sh` | Which images changed: main compares with the last successful build, a branch compares with main |
| `test.sh` | Unit tests inside a throw-away container made from the image's own base |
| `build.sh` | `docker build` once, tag `fitops-ci/<image>:<sha>` |
| `scan.sh` | Trivy gate: HIGH/CRITICAL with a fix blocks the build (DR-24) |
| `push.sh` | main only: assume role-ci, push the scanned image to ECR, record the digest (DR-23) |
| `cleanup.sh` | Remove this build's local images |

By hand, for example: `bash ci/test.sh class-service && bash ci/build.sh class-service && bash ci/scan.sh class-service`
