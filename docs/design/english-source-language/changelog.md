# English source language

The app's source language is now English, with Polish kept as one of its localisations. `design.pen` follows: every
node name and every text in it is English, and the mockups show the app's English source copy (the `en` values of
`Localizable.xcstrings`). Only names and text change; ids, layout, sizes, colours and structure stay. Base: `90bf8d1`.

## Round 1 · agent brief

Asked: translate every Polish `name` and `content` (overrides included) through a fixed Polish → English table of
456 strings, app copy taken from the catalogue; change nothing else; list any text that no longer fits.
Changed: 2,882 names and 613 texts across all eight top-level frames; nothing Polish is left. Pen saved the file in
format 2.26, which wraps the top-level frames in a page (`page`, "Page 1"): the frames and their ids are unchanged,
only their parent.

- [ ] Page 1 (`page`): new page node wrapping the eight top-level frames, written by Pen's format upgrade (2.21 → 2.26).
- [ ] `HUD` (`VIds0`): 18 names, 52 texts; `Kierunek A`–`E` → `Direction A`–`E` (`n0CEvh`, `ZYGj8`, `k4znuP`,
  `T7NUWc`, `n4wuhh`), `KIERUNEK C2` → `DIRECTION C2`, state captions and pill labels (`PRACA` → `WORK`,
  `PRZERWA` → `BREAK`, `PAUZA` → `PAUSED`, `DZIŚ` → `TODAY`).
- [ ] `Ustawienia — komponenty` → `Settings — components` (`rxrve`): 1 name, 5 texts.
- [ ] `Ustawienia` → `Settings` (`nb3v6`): 15 names, 28 texts (23 in overrides): section titles, row titles and
  descriptions now the catalogue's `en` copy.
- [ ] `Historia` → `History` (`m6bRP7`): 81 names, 46 texts: `Poniedziałek, 21 września` → `Monday 21 September`,
  weekdays `PN`…`ND` → `MO`…`SU`, stats, legend, session gaps (`przerwa 11 min` → `break 11 min`), notes.
- [ ] `Okno z nawigacją` → `Window with navigation` (`ohw2l`): 197 names, 129 texts (27 in overrides), both window
  mockups (`Okno — Historia` → `Window — History`, `Okno — Ustawienia` → `Window — Settings`, `cOPpx`).
- [ ] `HUD — statystyki dnia (kierunki)` → `HUD — day stats (directions)` (`c79xO`): 111 names, 71 texts.
- [ ] `HUD — GitHub w kwadracikach (warianty)` → `HUD — GitHub in squares (variants)` (`aMgSd`): 1,425 names,
  251 texts; `Runda N` → `Round N` (`wc1Ei`, `f95M5A`, `P7016`, `f1cQbz`), `Wariant E1`…`G9` → `Variant E1`…`G9`
  (`sR8CV` `Variant G6`, `k1ZCd` `Variant G7`, and the rest), pros and cons, notes.
- [ ] `HUD — dorobek dnia, kapsuła obok pigułki` → `HUD — the day's output, a capsule beside the pill` (`jfdpL`):
  1,034 names, 31 texts; kicker `ROUND 7 · THE DAY'S OUTPUT · SQUARES FIRST`.

Left as they are, per the brief (English is wider; nothing was resized):

- `TODAY` is wider than `DZIŚ` and now touches or overlaps the percentage beside it in 49 pills: touching at `69%` and
  `18%` in 4 places in `c79xO` (directions D and E, e.g. `DTmZa`) and 27 in `aMgSd` (e.g. `rJF1i`), overlapping by
  5 pt at `128%` in the 18 "good day" pills of `aMgSd` (e.g. `O5H1h6`).
- `Window — Settings` (`cOPpx`): the longer descriptions grow its content (`ftxZJ`) to 945 pt in a 930 pt window;
  the cards still show whole, the bottom margin shrinks from 28 to 13 pt.
