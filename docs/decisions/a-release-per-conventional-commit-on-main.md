# A release per Conventional Commit on main

## Status

Accepted

## Context

- Every change reaches `main` as a squash-merged PR whose title is a Conventional Commit (`git-workflow` skill).
- The owner wants a change in his hands without a ritual, and Sparkle needs a feed that always has the newest
  version (`sparkle-updates-installed-on-a-break.md`).
- GitHub offers `workflow_dispatch` only for a workflow that already exists on the default branch, so a release
  workflow cannot be rehearsed by hand from a branch that introduces it.
- The githq repo ships two streams, stable and development. Elapse has one user.

## Options Considered

- **One channel, a release per releasable commit on `main`.** Chosen.
- **Stable plus development streams (as githq).** Two feeds and two builds for a single user; nothing to gain.
- **A manual dispatch, with the version bumped in a committed file (as leukocyte).** A ritual per release, and a
  bump commit for every one.

## Decision

A push to `main` computes the next version from the Conventional Commit subjects since the last `v*` tag: `feat`
minor, `fix` and `perf` patch, `!` minor while 0.x, other types nothing; the first release is `v0.1.0`. Releasable
commits release; the rest do not. The version exists only as a tag, so nothing is committed back.

Because the subjects come from squash-merged PR titles, `pr-title.yml` rejects a title that is not a Conventional
Commit. PRs that touch the release machinery run a dry run (version `0.0.<run number>`, nothing published) on
`pull_request`, since a dispatch is unavailable before the workflow is on `main`.

## Consequences

- Merging is releasing; there is no manual step and no way to hold a releasable commit back except not merging it.
- A bad title means a wrong version or a skipped release, so PR titles are load-bearing.
- A run that fails before `publish` publishes nothing, and the next push recomputes from the tags. A broken
  release is fixed by the next release; tags are never moved.
- A local `make install` build takes the last tag's version and is replaced by the next release.
