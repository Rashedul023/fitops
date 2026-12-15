# ci/: the steps of the Jenkins pipeline

The `Jenkinsfile` only calls these scripts, so each step can also be run by hand inside the DEV VM (`vagrant ssh`, `cd /vagrant`).

| Script | Stage | What it does |
| --- | --- | --- |
| `lib.sh` | (shared) | The image list, where each Dockerfile is, the tag (git SHA, 7 characters), the version check |
| `aws-role.sh` | (shared) | Turns the CI user's key into role-ci credentials for 1 hour (DR-23) |
| `changed-services.sh` | Changed services | Which images changed. A branch compares with main; main with its last good build. Jenkins' own promotion commits build nothing |
| `test.sh` | Unit tests | Tests inside a throw-away container made from the image's own base |
| `build.sh` | Build | `docker build --pull --no-cache` once, tag `fitops-ci/<image>:<sha>` |
| `scan.sh` | Trivy gate | HIGH/CRITICAL with a fix blocks the build (DR-24) |
| `push.sh` | Push to ECR | main only: assume role-ci, push the scanned image, record the digests |
| `promote.sh` | Deploy DEV / Promote PROD | Pins `deploy/overlays/<env>` to the pushed digests in a commit by "FitOps CI"; Flux deploys it (DR-25) |
| `verify-dev.sh` | Deploy DEV | Flux applies now; every DEV pod runs the pushed digest; the app answers with the new version |
| `verify-prod.sh` | Promote PROD | Finds the PROD IP as role-ci and waits until PROD answers with the new version |
| `digests-for-tag.sh` | (by hand) | Writes `reports/digests.txt` for a tag already in ECR |
| `cleanup.sh` | after every build | Removes the build's images and Docker's build cache |

By hand, for example: `bash ci/test.sh class-service && bash ci/build.sh class-service && bash ci/scan.sh class-service`
