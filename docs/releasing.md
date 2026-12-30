# Releasing

There is no manual step. A push to `main` runs the `Release` workflow (`.github/workflows/release.yml`): checks,
then `bun elapse release plan` reads the Conventional Commit subjects since the last `v*` tag and picks the
version. If one is due, the workflow builds, signs and notarizes `Elapse.app`, creates the tag `v<version>` and a
GitHub Release holding `Elapse.dmg`, `Elapse-<version>.zip` and `appcast.xml`, pushes the cask to
`kedrzu/homebrew-tap` and installs it from there on a clean runner. Installed copies find the release through the appcast
(`https://github.com/kedrzu/elapse/releases/latest/download/appcast.xml`) and install it during a break. Design:
`decisions/a-release-per-conventional-commit-on-main.md`, `decisions/sparkle-updates-installed-on-a-break.md`.

The same app is in both files. `Elapse.dmg` is for people: opened, it shows where to drag Elapse. Its name has no
version, so `https://github.com/kedrzu/elapse/releases/latest/download/Elapse.dmg` is always the newest one; the README
links to it. The zip is for Sparkle and Homebrew.

## What releases

Squash-merged PRs land on `main` with the PR title as the subject, which is why `pr-title.yml` rejects titles that
are not Conventional Commits.

| Subject                | Bump                          |
| ---------------------- | ----------------------------- |
| `feat:`                | minor                         |
| `fix:`, `perf:`        | patch                         |
| `!` (breaking)         | minor while the major is 0    |
| `docs:`, `chore:`, ... | nothing                       |

**A change to the site only** (`packages/site`) takes a type that releases nothing: `docs:` for its content, `chore:`,
`build:` or `refactor:` for the rest. `feat:` or `fix:` would ship an app release with nothing new in it.

The first release is `v0.1.0`. The version lives only in tags; nothing is committed back.

To see what the next release will be:

```sh
bun elapse release plan --notes /tmp/n.md
```

It prints the next tag (nothing when no release is due) and writes the release notes to the file.

## The site

`https://kedrzu.github.io/elapse/` is built and published by the `Site` workflow (`.github/workflows/site.yml`) each time
`Release` finishes on `main`, whatever its result: after a merge that released nothing, and after a release, when the
Download button moves to the new `Elapse-<version>.zip`. A PR builds and tests the site without publishing.

- **The build needs a release to point at.** `packages/site/release/fetchLatest.ts` reads the latest one and stops the build when it
  has no `Elapse-<version>.zip`; the last good page stays up.
- **To publish again** (a failed run, a page out of date): re-run the last `Site` run on `main`:
  `gh run list --workflow site.yml --event workflow_run`, then `gh run rerun <id>`.

## Dry run on a PR

A PR that touches the release machinery (`scripts/`, `packaging/`, `Tools/VerifyAppcast.swift`, `release.yml`,
`project.yml`, `Makefile`, `Info.plist`) runs the same checks, build, notarization, appcast, cask and disk image under version
`0.0.<run number>` and uploads them as the run's artifacts. It creates no tag, no release and no tap commit. It
rides on `pull_request` because `workflow_dispatch` works only for a workflow already on the default branch.

## Secrets

Repository secrets, set from Bitwarden with `bun secrets push-github`. Which ones and how they were made:
`secrets.md`.

## When a run fails

- **Before `publish`** (checks, plan, build, notarization): nothing was published. Fix and push again; every push
  recomputes the plan from the tags, so nothing is lost.
- **After `publish`, before `tap` finishes:** the tag exists. Re-run the failed jobs; or push the cask by hand:
  `gh release download v<version> -p '*.zip' -D /tmp/elapse-release`, then
  `scripts/cask.sh <version> "$(shasum -a 256 /tmp/elapse-release/Elapse-<version>.zip | cut -d' ' -f1)"`, and
  commit `build/release/elapse.rb` as `Casks/elapse.rb` to the tap with the message `elapse <version>`.
- **A broken release:** release the fix as the next version. Never move or reuse a published tag.

## Checklist for the first two releases

**v0.1.0**

1. The run is green, including `tap` and `brew-verify`.
2. `gh release view v0.1.0` lists `Elapse-0.1.0.zip` and `appcast.xml`.
3. `kedrzu/homebrew-tap` has an `elapse 0.1.0` commit.
4. On the owner's Mac, `brew trust --cask kedrzu/tap/elapse`, then `brew install --cask --force kedrzu/tap/elapse`
   replaces the local `make install` build.
   Settings shows 0.1.0.

**v0.1.1** (a small `fix:`), the first real update, on the owner's Mac:

1. Keep working; wait for a real break. The update installs on it.
2. `~/Library/Application Support/Elapse/events/<day>.jsonl` shows `appStopped` (the clean marker), then
   `appStarted`.
3. The day's total is intact, and the login item still starts the app.
4. Settings shows 0.1.1.

A local `make install` gets the last released version, so the next release overwrites a local build. That is
intended: merged code wins.
