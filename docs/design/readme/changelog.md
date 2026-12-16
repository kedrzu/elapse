# README shots

The images of `README.md`, designed as marketing shots of the app on a Mac desktop: the menu bar, the pill in its
states, and the History and Settings windows as real macOS windows. Rendered to `docs/images/` by
`bun run readme:images`. Base: `98d292b`.

## Round 1 · agent brief

Asked: a `README` frame with four marketing shots: the pill on a desktop, the pill in work, pause and break, and
the History and Settings windows as macOS windows on that desktop. Everything reuses the existing pills and window
screens. Changed: the pills and the two window screens became components in place, nothing visible in their
frames changed. The new desktop, menu bar and window-frame components; four screens.

- [ ] HUD · States (`o55ba`, `H4YYbi`, `rA5oJ`): made reusable and renamed `HUD arrival` / `HUD paused` /
  `HUD break` → `Pill / work` / `Pill / paused` / `Pill / break`.
- [ ] Window with navigation (`XKNhr` `Window — History`, `SzXQL` `S1 · Settings · up to date`): made reusable.
- [ ] README (`jpcIR`): new frame, code `R`, with `R1 · Hero` (`uLTvE`), `R2 · Pill states` (`dGVY7`),
  `R3 · History window` (`yiwBV`), `R4 · Settings window` (`qNcmk`).
- [ ] README · Components: new `Desktop / dusk` (`jdN3C`, the backdrop gradient), `Menu bar / desktop` (`Th4tv`,
  a full-width menu bar ending in `Menu bar / Elapse open`), `Window / macOS` (`oibks`, edge and shadow; the
  window screens already draw the traffic lights, so no title bar).

## Round 2 · agent brief

Asked: the hero's pill read too small and its desktop empty; the Settings shot cut through a row of text; the PNGs
were over 600 KB. Changed: the hero is 960×540 with an abstract code editor window behind the pill; the pill states
shot is 1100×300; History is cropped below the week card; Settings is cropped in the gap below the GENERAL card. The
desktop gradient is flatter.

- [ ] `R1 · Hero` (`uLTvE`): 1280×720 → 960×540; blurred blob → abstract editor window, no readable text.
- [ ] `R2 · Pill states` (`dGVY7`): 1280×420 → 1100×300.
- [ ] `R3 · History window` (`yiwBV`): cropped about 40 px below the `THIS WEEK` card.
- [ ] `R4 · Settings window` (`qNcmk`): cropped 12 px below the `GENERAL` card; the PREVIEW card's picture uses the
  shots' flatter gradient (in this shot only).
- [ ] `Desktop / dusk` (`jdN3C`): fewer, broader tones.
