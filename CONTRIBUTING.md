# Contributing to FitOps

How every change is made, so each one can be traced to a Redmine ticket and reviewed.

## 1. Start from a ticket

Every change starts from a Redmine **Task**. No ticket, no change.

## 2. Branch

```bash
git switch main && git pull
git switch -c feature/RM-<task #>-<short-name>
```

| Rule | Example |
| --- | --- |
| One branch per Task | `feature/RM-659852-repo-standards` |
| Lowercase, hyphens | `feature/RM-659114-docker-compose` |
| `fix/` for a fix found after merge | `fix/RM-659900-readyz-timeout` |

Branches are kept after merging, as a record.

## 3. Commit

```bash
git commit -m "refs #<task #> <what changed, in the imperative>"
```

- Every commit message starts with `refs #<task #>`, so Redmine links it to the ticket.
- One logical change per commit; write what changed, not "update" or "fix".
- **Never commit secrets**: no `.env`, keys, tokens or passwords. Only `.env.example` with placeholders.

## 4. Pull request

- Title: `RM-<task #> <task subject>`.
- Fill in the template: ticket, what changed, how it was tested, evidence.
- Merge into `main` with **Create a merge commit**. No squash, no rebase merge.
- Attach the PR link to the Redmine task.

## 5. Never

- Never push directly to `main`.
- Never rewrite pushed history: no `git push --force`, no rebasing shared branches. Fix a mistake with a new commit or `git revert`.
- Never change PROD by hand. PROD changes only through the pipeline and Git (Flux).

## 6. Done means

1. The "Done when" evidence of the task exists and is attached in Redmine.
2. The change is merged into `main` through a PR.
3. Nothing secret is added; images changed by the task have no HIGH or CRITICAL findings.
4. Any manual step is automated or written in the runbook.
5. Time and AI hours are logged on the task.

## 7. Naming

Resources, images and files follow the naming conventions in [docs/assumptions.md](docs/assumptions.md). AWS resources are named `trainee-30251-fitops-<type>-<role>[-<nn>]` and created only by Terraform.
