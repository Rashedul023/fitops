# DR-9 · Manifests: plain YAML with Kustomize; Helm only for add-ons

**Status:** Accepted · Wed 2 Dec 2026

**Problem.** The same workloads run in DEV and PROD with a few differences (namespace, replicas, resources, image digests, autoscaler).

**Options.**

| Option | Pros | Cons |
| --- | --- | --- |
| **Kustomize base + overlays** (chosen) | One source for DEV and PROD; real YAML; a release is a one-line digest change; built into kubectl and Flux | One small file per folder to learn |
| Two copies of plain YAML | Nothing to learn | Every change twice; DEV and PROD drift apart |
| Script templates (`envsubst`) | One source | Homemade tool; templates can't be applied directly |
| Own Helm chart | Shows Helm chart skills | Templating for only two environments; harder to review |

Add-ons (Prometheus stack, External Secrets) use their official Helm charts through Flux.

**Decision.** FitOps workloads are plain manifests in `deploy/base`, with `deploy/overlays/dev` and `prod` changing only `namespace`, `replicas`, `images` and a few patches. Third-party add-ons (Prometheus stack, External Secrets) use their official Helm charts through Flux `HelmRelease` files with pinned versions.

**Why.** One source for both environments; real YAML in Git; a release is a one-line digest change; built into `kubectl` and Flux. Helm where it saves the most work.

**Consequences.** Use only basic Kustomize features to keep it readable.
