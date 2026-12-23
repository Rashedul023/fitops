# DR-36 · Repository standards: one branch per Redmine task, merge commits, no rewritten history

**Status:** Accepted · Wed 23 Dec 2026 (in use since the start of the project) · Task #660696 · Records the rules in `CONTRIBUTING.md`

**Problem.** Every change must be traceable to a Redmine task and reviewable later by someone else, and PROD is deployed from `main` by Flux, so `main` must only change through reviewed pull requests.

**Options.**

| Option | Pros | Cons |
| --- | --- | --- |
| **One branch per task, `refs #<task>` commits, PR with a merge commit** (chosen) | Redmine links every commit; the PR shows the whole change and its checks; history shows when each change reached `main` | More branches and merge commits in the history |
| Squash merge | Short, tidy history | The commit that reached `main` no longer matches the commits linked in Redmine |
| Push straight to `main` | Fastest | No review and no Jenkins scan before Flux deploys it |

**Decision.**
- Branch `feature/RM-<task>-<short-name>` (or `fix/…` for a fix after a merge), kept after the merge.
- Every commit message starts with `refs #<task>`; PR title `RM-<task> <subject>`.
- Merge with **Create a merge commit**; never squash, rebase-merge or force-push; mistakes are fixed with a new commit or `git revert`.
- No secrets in Git: `.env`, `secrets.env`, `dev/.secrets/`, `*.tfvars`, Terraform state and plans and `.build/` are ignored; the secret scan runs in Jenkins and in the security review.
- PROD changes only through Git (Flux) and the pipeline, never by hand. Exceptions are written in the runbook (for example, scaling Grafana in DR-34).

**Why.** Redmine, GitHub and the cluster tell the same story: each task has its commits, its PR, its merge and, through Flux, the moment it reached DEV and PROD.

**Consequences.** Releases and rollbacks are commits (DR-25). The Jenkins commits "Promote … to DEV/PROD" are the only commits made by a tool. Anyone continuing the project follows `CONTRIBUTING.md`.
