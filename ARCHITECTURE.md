# Elapse architecture

Elapse is a passive macOS monitor of continuous work at the computer: it counts how long you have worked without a
real break and shows a small translucent pill once that runs long. It is one native app with no server and one
external dependency (Sparkle, for updates); what it does is in `docs/how-it-works.md`, the reasoning behind each decision in `docs/spec.md`, and
`README.md` is the page for people installing it.

## Stack

- **App:** Swift 6 with complete strict concurrency, AppKit and SwiftUI, macOS 26. One Swift package, Sparkle 2, in `project.yml`; only `Sources/Elapse/System/Updates/AppUpdater.swift` imports it.
- **Project:** XcodeGen; `project.yml` is the source of truth and `Elapse.xcodeproj` is generated.
- **Build and tests:** `make`, driving `xcodebuild` with a pinned `DEVELOPER_DIR`; XCTest hosted by the app.
- **Site:** the landing page, one page prerendered with Nuxt 4 and published to GitHub Pages at
  `https://kedrzu.github.io/elapse/`. Playwright and axe test the generated page.
- **Tooling:** Bun, with Bun workspaces, for the design tooling and the site. The `@nzyme/*` packages come from the
  `nzyme/` git submodule and run from TypeScript source; only the site needs three of them compiled, which its
  `dev`, `generate` and `typecheck` scripts do first (`packages/site/build-nzyme.sh`).
- **Design:** Pen, in `design.pen` at the repo root.
- **Distribution:** a notarized disk image on GitHub Releases, the cask `kedrzu/tap/elapse`, and Sparkle updates from the
  release's `appcast.xml`; not the Mac App Store. `make install` still puts a locally signed build into
  `/Applications`.

## Layout

|Path|Owns|
|-|-|
|`Sources/Elapse`|The app: `Core` (the activity engine, sessions, history), `HUD` (the pill: panel, drawing, time formatting, position anchoring), `UI` (the window, Settings, History, the menu bar), `Persistence` (on-disk state, restoring after restart, settings), `System` (idle source, session state, system notifications, autostart, updates), `App` (bootstrap, delegate, composition root), `Resources` (`Localizable.xcstrings`, the asset catalog).|
|`Tests/ElapseTests`|The unit tests.|
|`Tools`|Swift programs that render the app icon, the menu-bar glyph and previews of the real views to `Tools/out/` (`make hud-preview`, `make settings-preview`, `make history-preview`, `make menubar-preview`).|
|`packages/cli`|`@elapse/cli`, the `elapse` binary: the `pen` commands for `design.pen` (`bun pen …`), `release plan` (the next version from commit subjects) and `secrets` (Bitwarden).|
|`packages/site`|`@elapse/site`, the landing page: `app` (the page; `hero` and `visitor` hold the two pills' logic as pure functions of time), `e2e` (browser tests). Its images come from `docs/images` and `icon.png`.|
|`scripts`, `packaging`|The release build (`release-build.sh`: sign, notarize, zip), `appcast.sh`, `cask.sh` with the cask template, and `dmg.sh` with the disk image's window (its picture: `make dmg-background`).|
|`.github/workflows`|`checks.yml` (every PR), `pr-title.yml`, `release.yml` (push to `main`), `site.yml` (every PR; publishes the site on push to `main`).|
|`docs`|`how-it-works.md` (the product's behaviour), `spec.md` (design decisions by section), `images/` (the images of the README and the site and the GitHub social preview, rendered from `design.pen` by `bun run readme:images`), `design/<feature>/` (feature designs and their Pen logs), `decisions/` (ADRs).|

`Sources/Elapse/Core/` imports **only Foundation** — no AppKit, no CoreGraphics. All access to the system goes
through four injected protocols (`MonotonicClock`, `IdleTimeSource`, `SessionStateSource`, `WallClock`), which
allows testing the engine as pure arithmetic.

## Building

Needs Xcode 26+ and [XcodeGen](https://github.com/yonaskolb/XcodeGen) installed.

```sh
# once, if xcodebuild refuses because of the license
sudo DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild -license accept

make gen        # generate Elapse.xcodeproj from project.yml (the project is not in git)
make test       # unit tests (they do not touch state in Application Support)
make run        # run the Debug build with ELAPSE_FAST=1
make install    # build Release and install to /Applications
```

With `DEVELOPER_DIR` pinned there is no need to switch `xcode-select` and break the rest of the tooling.

## `ELAPSE_FAST=1`

Divides all thresholds by 60: 45 min → 45 s, 2 min → 2 s, 5 min → 5 s. The full cycle
`ACTIVE → SHORT_IDLE → REAL_BREAK → new session` can be walked through by hand in a minute instead of an hour.

## Icon

```sh
make icon              # render the icon into the asset catalog
make icon-concepts     # sheet of rejected case shapes
make icon-palettes     # the same clock on twelve backgrounds
make menubar-preview   # the menu bar glyph at 1x–8x, on a light and a dark bar
```

The icon depicts a Vienna regulator: a brass case with a domed top, a cream dial
and a pendulum caught off-axis, on an amber → pink → violet gradient. A pendulum clock, because it runs
without being touched — exactly like the app.

File layout:

| file | role |
|---|---|
| `Tools/IconKit.swift` | canvas, squircle, materials (gradients, highlights, shadows), sheets |
| `Tools/Regulator.swift` | the clock itself: `RegulatorStyle`, `elapseRegulator`, `elapseBackground` |
| `Tools/RenderAppIcon.swift` | write to `Assets.xcassets` |

The clock is defined **once**, in `Regulator.swift`, so the comparison sheets and the production icon
cannot draw two different clocks.

**Below 32 px a different frame is drawn, not a downscale.** The case, glazed window, dial
and pendulum are four objects fighting over sixteen pixels — the result was a brass smudge.
At that size only the dial remains, at full scale, with the pendulum under it; the ingredients are the same,
the frame changes. That is why every size is rendered from scratch rather than scaled down from 1024.

The menu bar glyph has a single copy — `MenuBarController.glyph()`. `make menubar-preview` compiles
and calls **that very function**, not an equivalent of it; previously the glyph existed in parallel in code
and in SVG, and the two drifted into two different marks. The pause and break glyphs in the bar are not separate
drawings, but the pill's SVGs (`pause`, `coffee` from `Resources/Icons`) passed through
`MenuBarController.breakGlyph` — the preview renders them next to the clock.

**What is still missing:** the icon is a painted raster and has not been vectorised, so there is no
`icon.json`, it has not been through **Icon Composer** and does not get the system
light/dark/clear/tinted variants on macOS 26. That is a separate step — first trace the outline into vector layers, then
a single pass through Icon Composer and a commit of the resulting `icon.json`. The old layers
from `Design/IconLayers/` described the previous concept (a dot in two rings) and were
removed so they would not mislead.

## Tooling and workflow

- **Setup:** `zsh setup.sh` registers the Pen merge driver, catches a worktree up with `main`, copies the local files
  (`CLAUDE.local.md`, `.claude/settings.local.json`), checks out the pinned submodule, runs `bun install` and installs
  the Claude Code plugins. Paseo runs it for every worktree (`paseo.json`).
- **Checks:** `make test` and `make build`, plus `bun run lint:check` (`bun pen check`); the `verify` skill is the
  protocol. CI runs them on every PR (`checks.yml`).
- **Site:** `bun run site dev` to work on it, `bun run site check` for everything CI checks (once per machine:
  `bun run --cwd packages/site playwright install chromium`). It has a workflow of its own, so a broken page cannot stop
  a release. How it is published: `docs/releasing.md`; why it lives here: `docs/decisions/landing-page-from-this-repository.md`.
- **Releases:** every push to `main` is planned from its Conventional Commit subjects and, when releasable, built,
  signed, notarized, published and pushed to the tap. Version comes from tags only. `docs/releasing.md`; secrets in
  `docs/secrets.md`.
- **Updates:** Sparkle checks the appcast and installs a downloaded update only during a break
  (`Sources/Elapse/System/Updates/`). Never started under tests, in Debug or with `ELAPSE_FAST`.
- **Design:** Elapse designs in [Pen](https://pen.dev), in `design.pen`, on every branch that needs it.
  `.gitattributes` routes `*.pen` to the `bun pen merge` driver, which merges the file node by node. Design rounds and
  renders run the pinned `@pen.dev/cli` (a dev dependency) and need `bunx pen login` once per machine. How: the
  `ui-design` skill.
- **Git:** one change, one branch, one squash-merged pull request into `main` with a Conventional Commits title in
  English (`git-workflow` skill); the owner merges. A commit that moves the `nzyme` gitlink moves the pin.
- **Agents:** `CLAUDE.md`, the skills under `.claude/skills/` (`verify`, `git-workflow`, `ui-design`), and the shared
  settings in `.claude/settings.json`.

## Decisions

- **Bun and nzyme are not part of the app.** The app's only dependency is Sparkle; the submodule and `packages/cli`
  exist for the Pen design flow and the agent tooling, `packages/site` for the landing page.
- **No Nx, oxlint or oxfmt.** The TypeScript is `packages/cli`, which Bun runs from source, and `packages/site`, the one
  package that is type-checked (`bun run site typecheck`); `lint` runs only `bun pen check`.
- **No `setup.build.sh`.** `setup.sh` stops at `bun install`; the site's scripts compile what they load.
- **No nzyme practice skills besides design.** nzyme's practice documents (code conventions, IoC, logging, testing)
  are about TypeScript; the Swift code follows `docs/spec.md` and `CLAUDE.md`.
- **No weekly package updates.** Sparkle is pinned in `project.yml` and moved by hand, and so are the versions and hashes in `packaging/dmg-requirements.txt`; the site's own packages are pinned in `packages/site/package.json` and moved by hand too; the rest of the Bun tooling moves with the nzyme pin.
