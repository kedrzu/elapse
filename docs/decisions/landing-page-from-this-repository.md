# The landing page, from this repository on github.io

## Status

Accepted

## Context

- Elapse needed a page that shows a non-developer what it is and lets them download it.
- `elapse.github.io` belongs to another GitHub user. `elapse-app` is the name of another product called elapse
  (elapseapp.com).
- Any public repository can publish a site at `<account>.github.io/<repository>`. A separate repository is needed only for
  an address of the form `<account>.github.io`.
- GitHub redirects a `github.io` address to a custom domain set on the same repository, but not to another account.

## Options Considered

- **`kedrzu.github.io/elapse`, from this repository.** The design file, the images, the release and the page change in one
  PR. The address carries the owner's login.
- **A new organisation** (`elapsehq` was free) with a repository `elapsehq.github.io`. A nicer address; a second repository
  with its own nzyme submodule and setup, and a page built away from its design.
- **A bought domain**, on top of the first option.

## Decision

`kedrzu.github.io/elapse`, from `packages/site`. A bought domain can be added when it is wanted.

## Consequences

- Links to the address spread, so moving to another account later would break them. Moving to a bought domain would not.
- The page lives under `/elapse/`: every asset and link carries that base path, and the browser tests serve the site the
  same way.
- Merging to `main` publishes the page (`releasing.md`), and a change to the page alone must not release the app.
- An app release does not rebuild the page. Download is a fixed link to the newest `Elapse.dmg`, so every release has to
  hold a file of that name.
- The root `bun.lock` now holds the site's dependencies as well as the release tooling's.
