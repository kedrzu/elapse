# README shots

The images of `README.md`, designed as marketing shots of the app on a Mac desktop: the menu bar, the pill in its
states, and the History and Settings windows as real macOS windows. Rendered to `docs/images/` by
`bun run readme:images`, which names the screens by id: a re-created screen needs its id updated in
`package.json`. Base: `98d292b`.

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

## Round 3 · agent brief

Asked by the review of PR #6: make the shots one moment of one day; show the EXCLUSIONS card in the Settings shot;
add a GitHub social preview. Changed: the hero and the pill states moved half an hour later in the same session,
which grows the History and Settings shots' 23-minute session (14:32, today `1h 11m`) to 52 minutes (15:01, today
`1h 40m`). The Settings shot is taller. `R5` is new.

- [ ] `R1 · Hero` (`uLTvE`): menu-bar clock `14:32` → `15:01`; TODAY `4h 07m` → `1h 40m`.
- [ ] `R2 · Pill states` (`dGVY7`): TODAY `4h 07m` → `1h 40m` in all three pills.
- [ ] `R4 · Settings window` (`qNcmk`): 1280×751 → 1280×1032, ending 32 px below the EXCLUSIONS card; the UPDATES
  card is hidden in this shot only (it starts 16 px below EXCLUSIONS); the window keeps only its tight shadow to
  stay under 600 KB.
- [ ] `R5 · Social preview` (`Yp423`): new, 1280×640: the app icon, "Elapse" and the headline on the left, the pill
  on the right, on `Desktop / dusk`.

## Round 4 · agent brief

Asked: the social preview's pill was a speck at 400 px wide. Changed: a larger pill and the right end of the menu
bar behind it; round 5 rebuilt both from the ordinary components.

## Round 5 · agent brief

Asked by the review of PR #7: build the social preview from the real components instead of 2× copies of the pill
and the menu bar. Changed: `R5` is laid out at half size and rendered at scale 2 like the other shots, so its PNG
stays 1280×640; `readme:images` renders all five screens in one call.

- [ ] `R5 · Social preview` (`Yp423`): 1280×640 → 640×320, every size inside halved (icon 80, name 52, headline
  26, margins 40); the pill → a `Pill / work` instance (`v65rfv`); the menu bar → a `Menu bar / desktop` instance
  (`d9VEZ`, 640 wide, its app menu `l4eN7` hidden), running the full width instead of fading out before the text.
- [ ] README header (`uqFEK`) and the `R5` caption: `R5 640 × 320`; margins 80 → 40 pt.
