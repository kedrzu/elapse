---
name: git-workflow
description: >-
  How a change to Elapse moves from a branch to `main` — branch, commit, push, pull request, merge.
  The dev pipeline relies on it (contract `git-workflow`). Reach for it also whenever committing,
  pushing or opening a PR in this repository.
---

# git-workflow — Elapse

Fulfils the dev pipeline's `git-workflow` contract. A basic pull-request workflow: one branch per
change, one PR per branch into `main`, no stacks, no tracker.

Remote: `origin` → `https://github.com/kedrzu/elapse.git` (private, default branch `main`), driven
with `gh`, which is logged in on this machine.

## Start

```bash
git switch main && git pull --ff-only
git switch -c <slug>          # e.g. daily-output — short, English, kebab-case
git push -u origin <slug>
```

No PR is opened here — it is opened once, at **Publish**. No tracker issue: this project has none.

## Checkpoint

**Message convention** (from `git log`): Polish, subject `Elapse: <co się zmieniło>` — what the
user now gets, not which files moved. Body in Polish prose explaining the why, then `- ` bullets
for the notable mechanics, with code identifiers in backticks. End with the co-author line:

```text
Elapse: <temat>

<dlaczego, prozą>

- <ważny szczegół>

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>
```

A milestone marker, when the pipeline asks for one, goes right after the prefix:
`Elapse: M2: <temat>`.

**Commit everything and push:**

```bash
git add -A
git commit -F <message-file>
git push
```

**Commit only a given set of files** (several groups → one commit each):

```bash
git reset -q                  # nothing staged
git add -- <path> <path>…
git diff --cached --stat      # confirm only those paths are staged
git commit -F <message-file>
```

**Push what is already committed**, no new commit: `git push`.

**Confirm the push landed:** `git status -sb` shows no `ahead`, or
`git rev-parse HEAD` equals `git rev-parse @{u}`.

Nothing has to be published separately first — no submodules, no sibling repositories.

## Publish

Open the PR ready for review (not a draft — whether the owner's GitHub plan allows drafts on a
private repository was not confirmed):

```bash
gh pr create --base main --title "Elapse: <temat>" --body-file <description-file>
```

The description is written in Polish. If the PR already exists, replace its description with
`gh pr edit <number> --body-file <description-file>`. There is no tracker to comment on.

## Stack

**Unsupported.** This project lands each change as one PR; a change too large to review in one PR
is split into separate branches merged one after another, not into a dependent chain. The pipeline
must not cut a stack here. (Upward propagation, checking out the tip or a node `k`, and
bottom-node paths therefore do not apply.)

## Land

Done by the owner, never by an agent:

```bash
gh pr merge <number> --squash --delete-branch
```

Squash keeps `main` at one `Elapse: …` commit per change, as its history has always been. Then,
locally: `git switch main && git pull --ff-only`, and — per `CLAUDE.md` — `make test && make install`
so the running app picks it up.
