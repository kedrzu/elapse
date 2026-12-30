---
name: git-workflow
description: >-
  How a change to Elapse moves from a branch to `main` — branch, commit, push, pull request, merge.
  The dev pipeline relies on it (contract `git-workflow`). Reach for it also whenever committing,
  pushing or opening a PR in this repository.
---

# git-workflow — Elapse

Fulfils the dev pipeline's `git-workflow` contract. A basic pull-request workflow: one branch per
change, one PR per branch into `main`, no stacks, no tracker. `main` takes no direct pushes from
agents: `.claude/git.json` lists it as protected.

Remote: `origin` → `https://github.com/kedrzu/elapse.git` (private, default branch `main`), driven
with `gh`, which is logged in on this machine.

## Start

```bash
git switch main && git pull --ff-only
git switch -c <type>/<slug>   # e.g. feat/daily-output — a Conventional Commits type, short English kebab-case
git push -u origin <type>/<slug>
```

In a Paseo worktree the branch already exists and `zsh setup.sh` has caught it up with `main`.
No PR is opened here — it is opened once, at **Publish**. No tracker issue: this project has none.

## Checkpoint

**Message convention:** Conventional Commits in English, `<type>: <summary>` — imperative,
lowercase, no trailing period, no scope (the repo is one app). Types: feat, fix, perf, refactor,
docs, test, build, ci, chore. The summary says what the user now gets, not which files moved. Body
in prose explaining the why, then `- ` bullets for the notable mechanics, with code identifiers in
backticks. End with the co-author line:

```text
feat: <summary>

<why, in prose>

- <notable detail>

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>
```

A milestone marker, when the pipeline asks for one, goes right after the type:
`feat: M2: <summary>`.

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

**The nzyme submodule:** a change inside `nzyme/` is a pull request to `kedrzu/nzyme`, merged
there first (`nzyme/CLAUDE.md`); this repo then commits the moved gitlink. Never commit a gitlink
that points at an unpushed nzyme commit. Nothing else is published separately.

## Publish

Open the PR ready for review (not a draft — whether the owner's GitHub plan allows drafts on a
private repository was not confirmed):

```bash
gh pr create --base main --title "<type>: <summary>" --body-file <description-file>
```

The title follows the commit convention, since it becomes the squash commit; a change to the site only takes a type
that releases nothing (`docs/releasing.md`, "What releases"). The description is
written in English: what changed and why. If the PR already exists, replace its description with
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

Squash keeps `main` at one Conventional Commit per change. Then,
locally: `git switch main && git pull --ff-only`, and — per `CLAUDE.md` — `git submodule update --checkout`, then `make test && make install`
so the running app picks it up.
