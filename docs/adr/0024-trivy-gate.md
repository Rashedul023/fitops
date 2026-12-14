# DR-24 · Trivy gate: block HIGH/CRITICAL findings that have a fix

**Status:** Accepted · Mon 14 Dec 2026 · Makes DR-2 ("no HIGH/CRITICAL findings") exact

**Problem.** Every image must be scanned before it can reach ECR. Debian and Alpine base images often carry HIGH vulnerabilities that have no fix yet. A gate that blocks those would fail every build, and a gate that never blocks isn't a gate.

**Options.**

| Option | Pros | Cons |
| --- | --- | --- |
| **Block HIGH/CRITICAL that have a fix; list unfixed ones in the report; exceptions only in `.trivyignore` with a reason and an expiry date** (chosen) | Blocks exactly what I can act on (update a package or the base); every exception is written down and expires | An unfixed HIGH can ship (it's visible in the report) |
| Block every HIGH/CRITICAL, fixed or not | Strictest | Builds stay red for issues nobody can fix; people learn to ignore red builds |
| Report only, never block | Never stops work | Not a gate; Must-have 4 says "blocked" |
| Rely on ECR scan-on-push | Already on, free | Runs after the push: too late to stop the image |

**Decision.** `ci/scan.sh` runs `trivy image --scanners vuln --severity HIGH,CRITICAL --ignore-unfixed --ignorefile .trivyignore --exit-code 1` on the image just built. It scans all images of the build, then fails if any was blocked. Reports are kept with the build (`reports/trivy-<image>.txt`). Trivy is pinned in `dev/versions.env` and checked against its checksum at install. Builds use `docker build --pull`, so each starts from the newest base with its latest fixes.

**Why.** A gate people trust has to be red only when there is something to do.

**Consequences.** A blocked build is fixed by updating the package or the base image named in the report, or, if it can't be fixed and isn't reachable, by a `.trivyignore` entry with a reason and `exp:` date, reviewed in the PR. ECR's scan-on-push stays on as a second look.

**First real block (14 Dec).** The first main build was blocked: glibc (the fix was missed because the apt upgrade step came from Docker's cache), setuptools copied inside pip, and nginx 1.30.6 in the stable image. Fixes: builds use `--no-cache` (and the build cache is cleared after each build); the Python runtime images remove pip after installing packages (as class-service removes npm); the frontend uses nginx mainline until the stable image has the fix.
