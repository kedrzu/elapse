# Landing page

A one-page site for people who might install Elapse. Time passes as you scroll: the hero sits at dusk, the middle of
the page is night, and the install section returns to a glow at the horizon. Base: `92ab4b8`.

## Round 1 · agent brief

Asked: the desktop and phone pages, the hero's animation frames, the visitor's pill and
the control states, in a new `Landing` frame. Changed: one new top-level frame; no existing frame or component.

- [ ] Landing (`WCDXO`): new frame below `README`, header code letter `L`.
- [ ] Landing / Button primary (`Q2PiLn`), Button GitHub (`LrBgr`), Link quiet (`wtLvB`), Copy button (`XBjGQ`),
      Section heading (`dKNym`), Code block (`XgdE8`), Code block · compact (`AxBVe`, 12 px commands for 390 wide):
      new components.
- [ ] Landing / Visitor pill · counting (`Km7Ix`), · paused (`aeIRb`), · break (`REBzO`): new components, instances of
      `Pill / work`, `Pill / paused`, `Pill / break` with `THIS PAGE` instead of `WORK`, no `TODAY` column, labels
      `#FFFFFFA6` for 4.5:1.
- [ ] `L1 · Landing · desktop` (`hNNcF`): nav, hero, Pomodoro and threshold drawings, three pills, statement, History,
      Settings with four facts, privacy promises, install with Homebrew block, footer.
- [ ] `L2 · Landing · phone` (`N6xPAD`): the same page at 390, desktop cropped to the pill, pills stacked, windows
      cropped, no menu button.
- [ ] `L3 · Hero · key moments` (`GP0kJ`): working, paused, on a break, under the threshold.
- [ ] `L4 · Visitor's pill and controls` (`euK08`): pill states, hovered with close and note, placement in a 1440 × 900
      view, controls idle, hovered, focused, and Copied.

## Round 2 · agent brief

Asked: make the page memorable without making it loud: a closer camera on the hero,
a night that changes while scrolling, bigger moments (45 minutes, the statement), the README's R3 and R4 shots, copy
fixes. Changed: `L1` first, then carried to `L2`, `L3` and `L4`. The scaled parts are 1.5× and 2× rebuilds of the app's
components: a node cannot be scaled in Pen, so each is its own component, drawn from the original's resolved tree.

- [ ] Landing / Pill ×1.5 · work (`fy0cF`), · paused (`xKtEO`), · break (`cuL6B`), Landing / Pill ×2 · work
      (`NYnnR`): new components, `Pill / work`, `/ paused`, `/ break` at 1.5× and 2×, with a second, wider soft shadow.
- [ ] Landing / Menu bar ×1.5 (`dIWab`): new component, `Menu bar / desktop` at 1.5×, 1800 wide, with hidden Lucide
      `pause` (`tyO3e`) and `coffee` (`iSUgc`) icons before the time.
- [ ] Landing / Desktop scene · close (`CLxx4`): new component, 1200 × 640, the desktop at 1.5× anchored top-right,
      cut by the left and bottom edges; pill ~250 px wide, right edge at 1172 in every state; hairline edge `#FFFFFF1F`;
      no warm light behind the pill.
- [ ] Landing / Code block (`XgdE8`): `$` prompts removed; the compact one follows.
- [ ] R3 · History window (`yiwBV`), R4 · Settings window (`qNcmk`): made reusable, unchanged in look, so the page
      shows exactly those images. R3 shows Monday 21 September (5h 16m): the brief's overrides (Thursday 24 September,
      today 1h 40m) do not exist in the file, so none were invented.
- [ ] `L1` Hero (`Z37vn`): dusk gradient slate → violet → rose/amber band behind the lower picture → night; the
      picture is `CLxx4`.
- [ ] `L1` sections: one continuous night, each section's gradient starting where the last ended: violet afterglow at
      Pomodoro, darkest at "Nothing to start", blue returning through History, Settings and Private, dusk at Install,
      brightest at the bottom of the Footer. All section hairlines removed. Footer links `#FFFFFFA6` → `#FFFFFF`
      (4.5:1 on the glow).
- [ ] `L1` Pomodoro drawing (`NJRlf`): bars 14 → 20 px; Elapse session `$elevated`, second session `$elevated` at 40 %,
      break `$rest`; note "The break comes when the clock says so."
- [ ] `L1` 45 minutes (`yYcaZ`): the time line rebuilt full-bleed 1440 (`qj7sF`), faint up to 45:00, amber after,
      `Pill ×2` standing on it.
- [ ] `L1` Three pills (`QRxDZ`): `Pill ×1.4` (round 3), 440 high, hairline edge, 60 px from each side, 36 px between pills.
- [ ] `L1` Statement (`jOYPq`): centred, 166 px across the content width, one line of copy under it.
- [ ] `L1` Your day (`LsFEa`): an instance of R3 (`IYkiU`), 1280 wide.
- [ ] `L1` Tuned (`P9pFO`): heading and the four facts in one column on the left, R4 (`ZlCTr`) in an 856 px picture
      running off the right edge.
- [ ] `L1` Private (`XCLes`): body "Everything stays on your Mac."; permissions, analytics and Apple promises
      rewritten as briefed; under "No permissions to grant.": "No key logging and no screenshots either." (round 3).
- [ ] `L2`: the same gradients and hairline removal; hero crop on `CLxx4`; thicker Pomodoro lines with amber;
      45 minutes full-bleed with `Pill ×2`; statement centred at 64 px; History crop of R3; privacy copy as `L1`; the
      Settings section shows only the four facts (round 3). The three pills stay 1×: 1.5× does not fit 350.
- [ ] `L3` (`GP0kJ`): four moments on `CLxx4`; paused shows the pause sign before `52m`, the break the cup and `12m`.
- [ ] `L4` (`euK08`): placement view shows the new 45-minute section; `PAUSED` label opacity 0.7 → 1 (4.4 → 7.9:1).
- [ ] All Landing copy: curly apostrophes and quotes.

## Round 3 · agent brief

Asked: polish only — hour labels, room around the three pills, slivers at the hero's
bottom and the phone's menu bar, the phone's Settings picture, two copy lines. Round 2's entries for the three pills,
`L2`'s Settings crop and the privacy copy are corrected above.

- [ ] Landing / Pill ×1.4 · work (`edngY`), · paused (`K5QtR0`), · break (`YcB6P`): new components, the ×1.5 pills
      rebuilt at 1.4×, in `Shelf · close-ups` after the ×1.5 ones.
- [ ] `L1` Three pills (`QRxDZ`): pills `Pill ×1.5` → `Pill ×1.4`; outer margins 23/24 → 60/59 px, gaps 36 px.
- [ ] `L1` 45 minutes (`qj7sF`), `L4` placement (`J6rjx`): tick label `60:00` → `1:00:00`, centred on the 1320 tick.
      `L2` shows no hour label.
- [ ] Landing / Desktop scene · close (`CLxx4`): code lines 16–19 (`Ok4w1`, `V3WAhE`, `gCXRP`, `ArvnW`) hidden; line 16
      showed as slivers on the bottom edge in `L1` and `L3`.
- [ ] `L2` hero (`NNOh5`): menu bar battery icon hidden; the bar starts with Wi-Fi.
- [ ] `L2` Tuned (`R3LZrh`): Settings crop (`YZxCp`) removed.
- [ ] `L1` (`q2tDGi`), `L2` (`osx1J`) privacy: "Elapse never asks for access to anything." → "No key logging and no
      screenshots either."
- [ ] `L2` 45 minutes copy (`P6HbZB`): first sentence restored, "Elapse counts on its own while you work and stays
      out of sight."
