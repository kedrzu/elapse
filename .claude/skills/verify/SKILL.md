---
name: verify
description: >-
  How a change to Elapse is proven to work — a scoped check after each task and the full protocol
  before a change is done. The dev pipeline relies on it (contract `verify`). Reach for it also
  whenever asked to "check", "make it green" or confirm a change before installing it.
---

# verify — Elapse

Fulfils the dev pipeline's `verify` contract. Commands run from the repository root; the
`Makefile` pins `DEVELOPER_DIR`, so no `xcode-select` is needed. Wrap `make test` and `make build`
in `bun nzyme quiet-run` (`CLAUDE.md`, "Keep command output out of context").

## Scoped

```bash
bun nzyme quiet-run make test
```

XcodeGen regenerates the project, then the whole XCTest suite runs, hosted by the app itself
(`AppDelegate` builds no environment under tests, so it never touches the live event log). It is
cheap — about 5 s incremental — so there is no narrower scope worth having: run it after every
task and after `prune`.

If the change touched how something looks (`Sources/Elapse/HUD/`, `Sources/Elapse/UI/`), also
render the preview for that surface and look at the PNG — the previews draw the real views from
the real model and write no state:

| Touched | Command | Output |
|---|---|---|
| the pill | `make hud-preview` | `Tools/out/hud.png` |
| Settings | `make settings-preview` | `Tools/out/settings.png`, `settings-narrow.png` |
| History | `make history-preview` | `Tools/out/history.png`, `history-narrow.png` |
| menu bar glyph | `make menubar-preview` | `Tools/out/menubar.png` |

If the change touched `design.pen`, run `bun pen check`.

If the change touched the site or what it is built from (`packages/site/`, `docs/images/`, `icon.png`, the README's
Homebrew block, the `nzyme` pin, `bun.lock`), run its quick checks; for a change to the site alone they replace
`make test`:

```bash
bun nzyme quiet-run bun run site typecheck
bun nzyme quiet-run bun run site test
```

The site also holds a hand-made copy of the pill, which these checks cannot compare with the app: after a change to the
pill's look or time format in Swift, update it (`ui-design` skill) and run them.

For a change to how the page looks or moves, also `bun run site generate` and look at it in a browser at 1440, 1024 and
390 px: `bun packages/site/e2e/serve.ts` serves it at `http://localhost:4173/elapse/`.

The previews compile explicit file lists from the `Makefile` (`hud-preview`, `WINDOW_SOURCES`): a
new source file a previewed view depends on has to be added there, or the preview fails to build.

## Full

In order, all must pass:

1. `make test` — `** TEST SUCCEEDED **`. Includes `LocalizationCatalogueTests`: every new string
   key must exist, non-blank, in all languages of `Sources/Elapse/Resources/Localizable.xcstrings`.
2. `make build` — Release build, `** BUILD SUCCEEDED **`. This is what `make install` ships, and
   Release can fail where the Debug test build did not.
3. `make hud-preview`, `make settings-preview`, `make history-preview` — each builds and writes
   its PNGs; look at the ones for surfaces the change touched.
4. `bun run lint:check` — `bun pen check` on `design.pen`: conflict markers, duplicate ids,
   instances of missing components, undefined variables.
5. `bun run site check`, when the change touched the site or what it is built from (listed above): compiles the nzyme
   packages, type-checks, runs the unit tests, generates the page and runs the browser tests on it. It needs
   Chromium (`bun run --cwd packages/site playwright install chromium`, once).

Not part of verification: `make install`. It replaces the app the owner is running all day (see
`CLAUDE.md`, "Elapse runs live here") and is done only on green, as `CLAUDE.md` describes —
never as a way to test.
