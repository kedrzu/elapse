# Elapse architecture

Elapse is a passive macOS monitor of continuous work at the computer: it counts how long you have worked without a
real break and shows a small translucent pill once that runs long. It is one native app with no server and one
external dependency (Sparkle, for updates); the product and its activity model are in `README.md`, the reasoning behind each decision in
`docs/spec.md`.

## Stack

- **App:** Swift 6 with complete strict concurrency, AppKit and SwiftUI, macOS 26. One Swift package, Sparkle 2, in `project.yml`; only `Sources/Elapse/System/Updates/AppUpdater.swift` imports it.
- **Project:** XcodeGen; `project.yml` is the source of truth and `Elapse.xcodeproj` is generated.
- **Build and tests:** `make`, driving `xcodebuild` with a pinned `DEVELOPER_DIR`; XCTest hosted by the app.
- **Tooling:** Bun, with Bun workspaces, for the design tooling only. The `@nzyme/*` packages come from the `nzyme/`
  git submodule and run from TypeScript source, with no build step.
- **Design:** Pen, in `design.pen` at the repo root.
- **Distribution:** a notarized zip on GitHub Releases, the cask `kedrzu/tap/elapse`, and Sparkle updates from the
  release's `appcast.xml`; not the Mac App Store. `make install` still puts a locally signed build into
  `/Applications`.

## Layout

|Path|Owns|
|-|-|
|`Sources/Elapse`|The app: `Core` (the activity engine, sessions, history), `HUD` (the pill), `UI` (the window, Settings, History, the menu bar), `Persistence`, `System`, `App`, `Resources` (`Localizable.xcstrings`, the asset catalog).|
|`Tests/ElapseTests`|The unit tests.|
|`Tools`|Swift programs that render the app icon, the menu-bar glyph and previews of the real views to `Tools/out/` (`make hud-preview`, `make settings-preview`, `make history-preview`, `make menubar-preview`).|
|`packages/cli`|`@elapse/cli`, the `elapse` binary: the `pen` commands for `design.pen` (`bun pen …`), `release plan` (the next version from commit subjects) and `secrets` (Bitwarden).|
|`scripts`, `packaging`|The release build (`release-build.sh`: sign, notarize, zip), `appcast.sh`, `cask.sh` and the cask template.|
|`.github/workflows`|`checks.yml` (every PR), `pr-title.yml`, `release.yml` (push to `main`).|
|`docs`|`spec.md` (design decisions by section), `design/<feature>/` (feature designs and their Pen logs), `decisions/` (ADRs).|

## Tooling and workflow

- **Setup:** `zsh setup.sh` registers the Pen merge driver, catches a worktree up with `main`, copies the local files
  (`CLAUDE.local.md`, `.claude/settings.local.json`), checks out the pinned submodule, runs `bun install` and installs
  the Claude Code plugins. Paseo runs it for every worktree (`paseo.json`).
- **Checks:** `make test` and `make build`, plus `bun run lint:check` (`bun pen check`); the `verify` skill is the
  protocol. CI runs them on every PR (`checks.yml`).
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

- **Bun and nzyme are tooling, not part of the app.** The app's only dependency is Sparkle; the submodule and
  `packages/cli` exist for the Pen design flow and the agent tooling.
- **No Nx, TypeScript checks, oxlint or oxfmt.** The only TypeScript is the few lines of `packages/cli`, which Bun
  runs from source; `lint` runs only `bun pen check`.
- **No `setup.build.sh`.** With no CI and nothing to compile beyond what `make` builds, `bun install` is the whole
  tooling build, done in `setup.sh`.
- **No nzyme practice skills besides design.** nzyme's practice documents (code conventions, IoC, logging, testing)
  are about TypeScript; the Swift code follows `docs/spec.md` and `CLAUDE.md`.
- **No weekly package updates.** Sparkle is pinned in `project.yml` and moved by hand; the Bun tooling moves with the nzyme pin.
