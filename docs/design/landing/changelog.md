# Landing page

A one-page site for people who might install Elapse. Time passes as you scroll: the hero sits at dusk, the middle of
the page is night, and the install section returns to a glow at the horizon. Base: `92ab4b8`.

## Round 1 · agent brief

Asked: the desktop and phone pages, the hero's animation frames, the visitor's pill and
the control states, in a new `Landing` frame. Changed: one new top-level frame; no existing frame or component.

- [x] Landing (`WCDXO`): new frame below `README`, header code letter `L`.
- [x] Landing / Button primary (`Q2PiLn`), Button GitHub (`LrBgr`), Link quiet (`wtLvB`), Copy button (`XBjGQ`),
      Section heading (`dKNym`), Code block (`XgdE8`), Code block · compact (`AxBVe`, 12 px commands for 390 wide):
      new components.
- [x] Landing / Visitor pill · counting (`Km7Ix`), · paused (`aeIRb`), · break (`REBzO`): new components, instances of
      `Pill / work`, `Pill / paused`, `Pill / break` with `THIS PAGE` instead of `WORK`, no `TODAY` column, labels
      `#FFFFFFA6` for 4.5:1.
- [x] `L1 · Landing · desktop` (`hNNcF`): nav, hero, Pomodoro and threshold drawings, the day section (round 4),
      History, Settings with four facts, privacy promises, install with Homebrew block, footer.
- [x] `L2 · Landing · phone` (`N6xPAD`): the same page at 390, the day section stacked down the left margin (round 4),
      windows cropped, no menu button.
- [x] `L3 · Hero · key moments` (`GP0kJ`): working, paused, on a break, out of sight (round 4).
- [x] `L4 · Visitor's pill and controls` (`euK08`): pill states, hovered with close and note, placement in a 1440 × 900
      view, controls idle, hovered, focused, and Copied.

## Round 2 · agent brief

Asked: make the page memorable without making it loud: a closer camera on the hero,
a night that changes while scrolling, bigger moments (45 minutes, the statement), the README's R3 and R4 shots, copy
fixes. Changed: `L1` first, then carried to `L2`, `L3` and `L4`. The scaled parts are rebuilds of the app's
components: a node cannot be scaled in Pen, so each is its own component, drawn from the original's resolved tree.

- [x] Landing / Pill ×2 · work (`NYnnR`): new component, `Pill / work` at 2×, with a second, wider soft shadow.
- [x] Landing / Code block (`XgdE8`): `$` prompts removed; the compact one follows.
- [x] R3 · History window (`yiwBV`), R4 · Settings window (`qNcmk`): made reusable, unchanged in look, so the page
      shows exactly those images. R3 shows Monday 21 September (5h 16m): the brief's overrides (Thursday 24 September,
      today 1h 40m) do not exist in the file, so none were invented.
- [x] `L1` sections: one continuous night, each section's gradient starting where the last ended: violet afterglow at
      Pomodoro, darkest at the day section, blue returning through History, Settings and Private, dusk at Install,
      brightest at the bottom of the Footer. All section hairlines removed. Footer links `#FFFFFFA6` → `#FFFFFF`
      (4.5:1 on the glow).
- [x] `L1` Pomodoro drawing (`NJRlf`): bars 14 → 20 px; break `$rest` (the Elapse row is round 4's).
- [x] `L1` 45 minutes (`yYcaZ`): the time line rebuilt full-bleed 1440 (`qj7sF`), faint up to 45:00, amber after,
      `Pill ×2` standing on it.
- [x] `L1` Your day (`LsFEa`): an instance of R3 (`IYkiU`), 1280 wide.
- [x] `L1` Tuned (`P9pFO`): heading and the four facts in one column on the left, R4 (`ZlCTr`) in an 856 px picture
      running off the right edge.
- [x] `L1` Private (`XCLes`): body "Everything stays on your Mac."; permissions, analytics and Apple promises
      rewritten as briefed; under "No permissions to grant.": "No key logging and no screenshots either." (round 3).
- [x] `L2`: the same gradients and hairline removal; thicker Pomodoro lines; 45 minutes full-bleed with `Pill ×2`;
      History crop of R3; privacy copy as `L1`; the Settings section shows the four facts (round 3) and the pill
      sizes (round 4).
- [x] `L4` (`euK08`): placement view shows the new 45-minute section; `PAUSED` label opacity 0.7 → 1 (4.4 → 7.9:1).
- [x] All Landing copy: curly apostrophes and quotes.

## Round 3 · agent brief

Asked: polish only — hour labels, slivers at the hero's bottom and the phone's menu bar, the phone's Settings picture,
two copy lines. Entries for parts that round 4 removed (the desktop scene, the three pills, the ×1.4 pills) are gone.

- [x] `L1` 45 minutes (`qj7sF`), `L4` placement (`J6rjx`): tick label `60:00` → `1:00:00`, centred on the 1320 tick.
      `L2` shows no hour label.
- [x] `L2` Tuned (`R3LZrh`): Settings crop (`YZxCp`) removed.
- [x] `L1` (`q2tDGi`), `L2` (`osx1J`) privacy: "Elapse never asks for access to anything." → "No key logging and no
      screenshots either."
- [x] `L2` 45 minutes copy (`P6HbZB`): first sentence restored, "Elapse counts on its own while you work and stays
      out of sight."

## Round 4 · owner's review

Asked, in the owner's words:

- the hero's pill is hard to see, "overwhelmed by the big screen in the picture"; make it more symbolic, a MacBook
  notch, "without heavy elements like pictures of another screen"; "our pill has to be at the centre of what we show
  on the page";
- the Pomodoro comparison wrongly says that with Elapse you work in one long stretch: "we work flexibly, as it suits
  us: short, long";
- the huge "Nothing to start, stop or confirm" is too big and explains nothing.

Changed: the hero follows a throwaway motion prototype (sizes and colours from its CSS):
the page is the Mac's screen, the pill at 3× under the notch, the time that has passed as a tape under it. The two
middle sections became one day along a vertical tape. `L3` shows the new hero's moments.

- [x] Landing / Pill ×3 · work (`fKGMH`), · paused (`v9kPMJ`), · break (`xf3or`), Pill ×1.55 · work (`xs2d5`),
      Pill ×1.5 · work (`ynMWx`),
      · paused (`aXOpd`), · break (`S7jk9`), Pill ×1.4 · work (`htaP2`), Pill ×1 · work (`LIShl`), · paused
      (`AoG8g`), · break (`N79bz`), Pill ×0.7 · work (`S0ll9R`): new components on the app's metrics (all multiples
      of the text size, 20 px at 1×), values sized to their text.
- [x] Landing / Button primary · small (`qStMN`): new component, the menu bar's Download, 14 px, padding 8 × 16.
- [x] Landing / Pause control (`L2xX6`): new variants, `action` pause | play × `state` idle | hovered | focused ×
      `shape` label (desktop) | icon (phone, round).
- [x] Landing / Hero scene (`TTgDa`), · phone (`RQoyz`): new components: menu bar, notch (212 × 40 desktop, 118 × 20
      phone), glow, pill slot, tape, the line of text, Pause.
- [x] `L1` Hero (`Z37vn`): rebuilt: 10 px black bezel, `Screen` with 16 px top corners and the prototype's dusk
      gradient (ending `#1B1625` to meet Pomodoro), `Hero scene`, headline 72 px, lead 19 px, Download for Mac without
      its icon, Homebrew link white, facts 13.5 px. The old nav, copy and picture are gone.
- [x] `L2` Hero (`e8LDa`): rebuilt on `Hero scene · phone`: black bar as the navigation with the GitHub mark, notch
      under it, pill ×1.55, round Pause beside the line; headline 46 px left-aligned; facts `#FFFFFFE6` and Homebrew
      link white for 4.5:1 on the rose band.
- [x] `L1` (`NJRlf`), `L2` (`CgKAN`) Pomodoro: Elapse row 18, 9, 31, 17, 12, 6, 38, 14, 24, 11 minutes, sessions
      `$elevated` and breaks `$rest` in turn; stopping-point line and label removed; captions "The clock decides when
      you stop." and "You do. Short or long, whatever suits you." under the rows.
- [x] `L1` (`xOEyk`), `L2` (`LBKXw`) "Nothing to start": the pause-or-break section renamed and retitled "Nothing to
      start, stop or confirm." with the no-timers line; three pills (`QRxDZ`, `FJfi0`) and the statement sections
      (`jOYPq`, `LGAxE`) removed. New `A day` (`hQlx7`, `kWD32`): a vertical tape dim amber, amber, grey, blue, dim
      amber with a dot per moment; what you do at 28 px (22 px phone) on the left, the pill ×1.5 (×1 phone) and one line
      on the right; on the phone the tape runs down the left margin. Gradient `#0B0C12` → `#06070A`.
- [x] `L2` Tuned (`R3LZrh`): new `Sizes picture` (`NcFTS`) on the dusk gradient, Pill ×0.7, ×1, ×1.4, no captions.
- [x] `L3` (`GP0kJ`): four 1440 × 440 views on `Hero scene` (tape, glow, pill and line overridden): "You’re
      working.", "You stop to read. It pauses.", "That’s a real break.", "Short sessions. Nothing to show." without the
      pill; captions say what moves. Sheet caption rewritten.
- [x] `L4` (`euK08`): Pause and Play rows (label and icon shapes, idle, hovered, focused) in Controls; the placement
      view's sticky nav (`go4qH`) restyled as the new menu bar.
- [x] Removed components: Desktop scene · close (`CLxx4`), Menu bar ×1.5 (`dIWab`), Pill ×1.5 · work, paused, break
      (`fy0cF`, `xKtEO`, `cuL6B`), Pill ×1.4 · work, paused, break (`edngY`, `K5QtR0`, `YcB6P`).
- [x] Captions: `L1` (`D1gCb`), `L2` (`ZIsbo`), Landing header (`y7pX5a`) describe the new hero.

## Round 5 · agent brief

Asked: a clean-up of round 4. The file must stand on its own without the tape script; the seam under the hero, the
spacing of the day's moments and the last Pomodoro sentence fixed; the unused phone pill replaced by a phone view in
`L3`.

Changed:

- [x] Landing / Hero scene (`TTgDa`) Tape (`ajfIt` → `bxHLg`), · phone (`RQoyz`) Tape (`AWMY6` → `oIQPo`): the script
      nodes became plain 26 px frames of rectangles. Runs back from the present (amber `on`, dim amber `dim`, grey
      `pause`, blue `rest`, 6.19 px a minute on the desktop, 2.4 on the phone), 2 px between runs, each run a linear
      gradient that fades over the outer 14 % of the width, a faint white line ahead, the present as a 14 px dot.
- [x] `L3` Moments 2, 3, 4 (`w4iw1g`, `nqvzr`, `XDT9E`): their tape overrides are now replaced frames drawn the
      same way from their old runs, instead of script inputs.
- [x] `L1` Hero Screen (`MmrHd`), `L2` Hero (`e8LDa`): the gradient's tail from `#8A5660` to `#1B1625` eases out in
      eight stops instead of two, so it arrives flat at the Pomodoro section and the bend no longer shows as a line.
- [x] `L1` A day (`hQlx7`): the five moments at 40, 238, 435, 633, 830 (were 40, 220, 450, 640, 830), the tape's
      segments and each moment's text and pill moved with them.
- [x] `L2` Pomodoro copy (`zQLZX`): "When to take a break stays your call." added, as on `L1`.
- [x] Landing / Pill ×1.55 · paused (`mmIi5`): deleted, it had no instances.
- [x] `L3` (`GP0kJ`): new third row, `Moment 5 · Phone, paused` (`kyrxU`): `Hero scene · phone` at 390 × 300 with a
      grey glow, Pill ×1.5 · paused (`aXOpd`) showing `PAUSED 2:55`, `WORK 56:20` with the `TODAY` column hidden, the
      paused tape; caption "5 · On a phone TODAY steps aside while the tile shows."
- [x] Landing header (`y7pX5a`): the sentence about the tape script removed.

## Round 6 · agent brief

Asked: three small fixes. The Pause control's `variants` node, which `bun pen check` does not know, becomes ordinary
components; the hairline of the hero's black fill under `L1`'s screen goes; the present's dot in `L3` Moment 4 takes the
colour of the tape's end.

- [x] Landing / Pause control (`L2xX6`): deleted. New components `Landing / Pause control · label` (`L1MKGe`) and
      `· icon` (`j12Kn`), the idle Pause of the old variants, on a `Pause controls` plate (`FjLQl`, the old `#343653`)
      in Shelf · controls. Its 14 instances repointed: the Hero scene's Pause (`fvWMP`), the phone scene's (`rHElq`)
      and the `L4` Pause and Play rows. On `L4`, hovered is the instance with fill `#FFFFFF1F`, stroke `#FFFFFF3D`,
      glyph and label white; focused is a `Focus ring` frame (2 px white, padding 3, was 4) around the idle instance;
      Play overrides the glyph with the play triangle and the label with "Play".
- [x] `L1` Hero (`Z37vn`): fill `#000000` → `#1B1625`; new `Bezel` rectangle (`HRNVe`), black, 1440 × 40, behind the
      Screen, so its 16 px top corners still sit on black. `L2`'s hero has no bezel, and the `L3` views have no section
      below them; both unchanged.
- [x] `L3` Moment 4 tape (`XDT9E`), Now (`Gk5zk`): `#5BC8FA` → `#8C7450`, the dim amber of the run it ends.

## Round 7 · agent brief

Asked: the owner likes the design, "but the pill is a bit too big on desktop". The desktop pill goes from 3× to 2.25× the
app's size and the hero closes up around it; the numbers were judged in a browser. The phone (`L2`, the phone scene,
`L3` Moment 5) and every section below the hero are unchanged.

- [x] Landing / Pill ×3 · work (`fKGMH`), · paused (`v9kPMJ`), · break (`xf3or`): renamed `×2.25`; every metric × 0.75
      in place: height 195 → 146.25, radius 42 → 31.5, gap 42 → 31.5, padding 54/42 → 40.5/31.5, label 25.5 → 19.125
      (tracking 2.55 → 1.9125), main value 60 → 45 (−1.5 → −1.125), side values 39 → 29.25 (−0.98 → −0.735), column gap
      15 → 11.25, rules 90 → 67.5 tall, tile 120 → 90 (radius 36 → 27), glyph 75 → 56.25, shadows 30/84 → 22.5/63 and
      6/18 → 4.5/13.5. Hairline stays 1 px. Work 376 wide, paused and break 611.5.
- [x] Landing / Hero scene (`TTgDa`): height 422 → 354; Pill slot y 96 → 90; Tape 341 → 274 (also in the three `L3`
      instances that replace it); Moment text 382 → 313; Pause slot 374 → 305; Glow 1500 × 720 at (−30, −134) →
      1240 × 580 at (100, −114), the instances' colour overrides follow it.
- [x] `L1` Hero copy (`uytIq`): y 422 → 354, padding-top 34 → 42. Screen (`MmrHd`) height 1020 → 960, Hero (`Z37vn`)
      1030 → 970; gradient stops from the third on moved up 60 px (positions rescaled to 960), the eased tail still
      ends flat at `#1B1625`.
- [x] `L3` Moments 1–4 Views (`b1727z`, `UHNzK`, `ogqEG`, `fFcw8`): height 440 → 372, their Screens 430 → 362.
- [x] `L1` caption Body (`D1gCb`): "the pill at 3×" → "the pill at 2.25×".

## Round 8 · agent brief

Asked: the owner wants the tape under the hero's pill gone ("Remove that progress bar from the hero, it is misleading").
Passing time is carried by the pill itself: its running digits, its changes of state, the glow behind it and the line of
text. Nothing takes the tape's place. The numbers were judged in a browser; everything below the hero is unchanged.

- [x] Landing / Hero scene (`TTgDa`): Tape (`bxHLg`) deleted with its dot and line, and with it the three `L3` instances'
      replacements of it; height 354 → 312; Pill slot y 90 → 98; Moment text y 313 → 272; Pause slot (`ixxE6`, the
      centred label control) → the round icon (`Landing / Pause control · icon`) at (874, 263), its right edge on the
      working pill's; it stays there when the pill is wider.
- [x] Landing / Hero scene · phone (`RQoyz`): Tape (`oIQPo`) deleted, also from `L3` Moment 5; height 300 → 264; Moment
      text y 272 → 236; Pause y 263 → 227.
- [x] `L1` Hero copy (`uytIq`): y 354 → 312; Screen (`MmrHd`) height 960 → 918, Hero (`Z37vn`) 970 → 928; gradient stops
      from the third on moved up 42 px (positions rescaled to 918), the eased tail still ends flat at `#1B1625`.
- [x] `L2` Hero copy (`T0cDr`): y 330 → 294; Hero (`e8LDa`) height 880 → 844; gradient stops from the third on moved up
      36 px, the tail still ends flat at `#1B1625`.
- [x] `L3` Moments 1–4 Views (`b1727z`, `UHNzK`, `ogqEG`, `fFcw8`): 372 → 330, their Screens 362 → 320; Moment 5 View
      (`ULdyw`) 300 → 264.
- [x] `L3` Moment 4 (`XDT9E`, title `Xk19X`): "4 · Short sessions. Nothing to show." → "4 · You’re back. It counts, out
      of sight."; the line of text in the picture the same; glow violet → amber at half Moment 1's strength.
- [x] `L3` captions: 1 (`ZFnOQ`) "The digits run; amber light behind the pill."; 2 (`qk2YK`) "…the light turns grey.";
      3 (`ROtKW`) "Five minutes away: the tile and the light turn blue."; 4 (`OnQQ3`) "The pill slips up under the notch
      for about two seconds while the light warms from nothing to amber; at 45:00 it comes back."
- [x] `L3` caption Body (`oJ84p`): "the pill, the tape, the glow and the line of text" → "the pill, the glow and the
      line of text".
- [x] `L4` Controls (`tMaA8`): the Pause and Play rows show only the round icon; heading "… PAUSE AND PLAY SHOW LABEL
      (DESKTOP) AND ICON (PHONE)" → "… PAUSE AND PLAY ARE A ROUND ICON".
- [x] Landing / Pause control · label (`L1MKGe`): deleted, no use left.

## Round 9 · agent brief

Asked: bring the file in line with the page as built in `packages/site`, where the two differed on purpose. The page is
built from the state this round leaves; entries above that a later round replaced are ticked together with it.

- [x] `L1` (`JaCi9`, `Ic0nJ`, `G6m4t2`), `L2` (`sLOl7`, `oWnAW`, `Uly5Z`, `IoTtb`, `IozR9`), `L4` placement (`i53VlU`):
      section headings break into balanced lines, so none ends in a lone word ("Why not a / Pomodoro timer?").
- [x] `L4` Hovered or focused (`AEn82`, `X8cWu`, `ip82D`): the privacy note below the pill → to its left, 12 px away. The
      pill sits 24 px from the window's edge, where a note below would have to push it up.
- [x] `L2` footer (`A0NID`, `K02mnY`): "How Elapse works" before "Issues", as on `L1`.

## Round 10 · agent brief

Asked: the Settings fact on excluded apps said only the time spent in one is left out; Elapse counts no work for as
long as one is running (`docs/how-it-works.md`, "Excluded apps"). The owner approved the wording. The sentence takes
two lines on both pages.

- [x] `L1` Fact body (`X6wq9`): "Like a video player: time in them isn’t work." → "Like a video player: while one is
      open, nothing counts as work."
- [x] `L2` Fact body (`RPbzO`): the same change.

## Round 11 · agent brief

Asked: releases now hold a disk image, `Elapse.dmg`, and the page's Download leads to it, so the install text no longer
says to unzip.

- [x] `L1` (`fZyWY`), `L2` (`PVdEf`) install note: "Unzip it and move Elapse.app to Applications before you open it." →
      "Open it and drag Elapse to Applications."
