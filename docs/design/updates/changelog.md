# Updates

Elapse updates itself silently and installs during a real break. The design adds what is still worth seeing: the
running version, whether it is current, that an update waits for the next break, and a check by hand. Base: `57c0cd3`.

## Round 1 · agent brief

Asked: an `UPDATES` card in Settings in four states, and the menu bar menu with and without an update waiting.
Changed: four `S` screens in the window's frame, a new frame for the menu with two `M` screens, new components.

- [ ] `Settings — components` (`rxrve`): new component `Card UPDATES` (`b22kJ`), built from `CardHeader`, two
  `SettingsRow` and `Button`; the status row carries a hidden spinner (`loader-circle`).
- [ ] `Window with navigation` (`ohw2l`): new `Row — updates` (`sVQdV`) with `S1 · Settings · up to date` (`SzXQL`),
  `S2 · Settings · checking` (`zRTZQ`), `S3 · Settings · update waiting` (`z0wjJT`),
  `S4 · Settings · couldn't check` (`h5x6R`) and `Decision 06` (`NX5kC`).
- [ ] `Window with navigation` header (`dpNSa`): the spec line names the code letter `S`; "settings fit without
  scrolling" → "settings stand in two columns", because the page now scrolls.
- [ ] `Menu bar menu` (`hxVQj`): new frame with `M1 · Menu` (`cE8bO`), `M2 · Menu · update waiting` (`GSfZL`) and the
  components `Menu item / label, shortcut` (`XZ5Fz`), `Menu / Elapse` (`Ei2Mq`), `Menu bar / Elapse open` (`c1cFh`).

Choices the brief left open or that differ from it:

- `S1` is drawn at the default 1120 × 804, scrolled to the end. The content is 1130 pt tall, so at the top of the page
  the card is entirely below the window's edge.
- The error row is `$on-glass-3`, not the app's `SettingsPalette.danger`: that red has no variable in the file, and
  the brief rules out new colours.
- The menu uses the catalogue's `en` copy (`History…`, `Start the session over`), not the brief's shorthand.

## Round 2 · agent brief

Asked: the menu bar item shows only the number during work, as `docs/spec.md` §24 decided; round 1 had drawn a clock
glyph beside it. Changed: the glyph is gone from the component, so from `M1` and `M2`; the highlighted background stays.

- [ ] `Menu bar / Elapse open` (`c1cFh`): `Glyph` (`Z73qX`) removed from `Elapse item` (`kXm46`), clock and `23m` →
  `23m` alone; the item is 68 → 46 pt wide.
- [ ] `M1 · Menu` (`cE8bO`) and `M2 · Menu · update waiting` (`GSfZL`): the menu (`RL9UH`, `FgfJn`) moves from x 235 to
  257, so it still opens at the left edge of the narrower item.
