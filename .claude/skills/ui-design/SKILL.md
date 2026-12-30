---
name: ui-design
description: >-
    Elapse's design in Pen: `design.pen`, its frames, screen codes, the visual direction from `docs/spec.md`, the
    design logs. Use before changing design.pen, starting a design round, building a screen from it or resolving a
    design.pen merge conflict.
---

# UI design

Why Elapse designs in Pen, and how the file merges: `ARCHITECTURE.md#tooling-and-workflow`. What the product is, for
a brief: `README.md`; how it behaves: `docs/how-it-works.md`.

## Paths

- **The file:** `design.pen` at the repo root. Each worktree has its own copy.
- **One top-level frame per surface,** each starting with a `Header`: `HUD` (the pill in every state),
  `Settings` and its `Settings — components`, `History`, `Window with navigation` (the window's sidebar), and one
  frame per HUD exploration (`HUD — …`). A new surface gets a new frame; frames never overlap.
- **Feature designs:** `docs/design/<feature>/`: `README.md` (what and why), `DECISIONS.md`, `JOURNAL.md` and the
  briefs in `ui/`, from `/dev:design`. The design log for that feature's Pen rounds is
  `docs/design/<feature>/changelog.md`.
- **The code side:** colours in `Sources/Elapse/HUD/HUDPalette.swift` and `Sources/Elapse/UI/Settings/SettingsTheme.swift`,
  the window's cards in `Sources/Elapse/UI/Window/Card.swift`, icons in `Sources/Elapse/HUD/HUDIcons.swift`. Icons are
  Lucide, named in Swift as the file names them.

## Naming

- **The file is in English:** frame and node names, headers, kickers, notes and captions, and the copy in the mockups,
  which is the app's English source text (the `en` values in `Sources/Elapse/Resources/Localizable.xcstrings`).
  Other languages, Polish included, live only in the catalogue.
- **Frames and their variants keep their names** (`Direction A`, `Variant G6`): documents cite them.
- **New screens take a code:** `H` HUD, `S` Settings, `HS` History, `W` the window, `M` the menu bar; a new surface
  takes letters no other uses. The first round that adds a coded screen to a frame writes the letters into its
  `Header`.

## Direction and brand

- **The visual direction is decided in `docs/spec.md`**, section by section (the pill's colour of state only on its
  tile, neutral dark glass, one session colour, one layout). A change against a section there is a big change: ask
  first, and the section is rewritten when it is accepted.
- **The app icon and the menu-bar glyph are settled.** They are drawn by `Tools/` (`make icon`, `make menubar-preview`),
  not in Pen.

## The design follows the implementation, here

- **Compare against the real views:** `make hud-preview`, `make settings-preview`, `make history-preview` and
  `make menubar-preview` render the app's own views to `Tools/out/`; `bun pen render design.pen <id…>` renders the
  design. Look at both before calling a screen built.
- **A colour changed in Swift** to pass contrast (`HUDPalette.increasedContrast` included) is changed in the file's
  variable in the same PR.
- **The landing page has its own copy of the pill,** made by hand: `packages/site/app/pill/` (proportions, opacities, time
  format) and the state colours in `packages/site/app/styles/_tokens.scss`. A change to the pill's colours, metrics or
  time format in Swift is made there in the same PR; no check notices the difference.

If the practice document isn't inlined below, read `nzyme/docs/practice/design.md` before changing the design.

Links in the document below are relative to `nzyme/docs/practice/`; package READMEs are `nzyme/packages/<pkg>/README.md`.

!`cat nzyme/docs/practice/design.md`
