# Elapse — product specification

Source document: decisions of 2026-09-17. What the app does is described in `how-it-works.md`; the reasoning behind the decisions lives here.

## 1. Problem

The earlier mode: Pomodoro 45/5 on a physical Mini Timer. It worked as prevention against sitting for hours on end, but stopped fitting irregular, agent-driven work:

- work is sometimes interrupted after 30 minutes, and on return a meaningless "15 minutes to the end of the cycle" is left,
- manual pause/resume is friction that nobody sustains through a whole day,
- most apps in this category require administration (projects, categories, confirmations),
- there is no need to track **what** the work is on with any rigour.

The real need:

> "I want to know how long I've been actively sitting at the computer without a proper break, and I want
> subtle feedback when I start sitting for too long."

## 2. Goal

An automatic, passive monitor of how long the computer has been in continuous use, which appears subtly when the user starts sitting for too long. It does not force a break — it restores the awareness of time.

**Success criterion**: a whole day of use without a single conscious interaction with the interface.

## 3. Activity model

Source of truth: the macOS system idle time (`hs.host.idleTime()` in the prototype; HID/Quartz in the native version). No event tap recording events.

```
idle < IDLE_PAUSE_THRESHOLD        → ACTIVE       continuousWorkTime grows
IDLE_PAUSE ≤ idle < REAL_BREAK     → SHORT_IDLE   counter stands still, session continues
idle ≥ REAL_BREAK_THRESHOLD        → REAL_BREAK   continuousWorkTime = 0, HUD disappears
                                                  session saved, shortened to the last input
first input after REAL_BREAK       → new session from zero, automatically
```

Proven absence (system sleep, display sleep, lock screen, user switch, a running excluded app — §23) goes straight into `SHORT_IDLE`, skipping the `IDLE_PAUSE` grace period, and moves into `REAL_BREAK` after the same `REAL_BREAK_THRESHOLD` — except for an excluded app, for which `IDLE_PAUSE` is enough. Details in §10.

Thresholds are configurable. Defaults are 120 s and 300 s.

**Why two thresholds**: 2 minutes without the keyboard is often reading a document — counting that as a break would spoil the measurement. 5+ minutes of silence is a sensible approximation of walking away from the computer.

**The grace period is revoked when a break is recognised.** As long as the session lives, `IDLE_PAUSE` counts as work. When the silence exceeds `REAL_BREAK_THRESHOLD`, it turns out those two minutes did not happen after all — so `longestSessionToday` and `todayActiveSeconds` get the time up to the last real input. Only what was actually credited is revoked: absence freezes the counter at its own moment, so it gives back `min(IDLE_PAUSE, absentSince − lastInput)`, not the full two minutes. Details in §10.

**Time counting**: `delta = now - lastTick`, added only in the `ACTIVE` state. Never `+1` per tick — the timer gets throttled, and the system gets put to sleep.

App state: `continuousWorkSeconds`, `lastTick`, `isInRealBreak`, `todayActiveSeconds`.

## 4. HUD

MVP:

```
continuousWorkTime < HUD_SHOW_THRESHOLD  → hidden
continuousWorkTime ≥ HUD_SHOW_THRESHOLD  → visible, counter keeps growing
```

Format: `45:00`, `52:13`, `1:04:37` (or the shortened `52m`, if the seconds are distracting).

Requirements: always-on-top, small, semi-transparent, no frame or a very light background, click-through, does not take focus, zero required interaction, does not cover any important part of the interface, visible above fullscreen where possible. Position: top-right or bottom-right corner + offset.

Intensity progression: below the threshold **silence** → at the threshold the full pill (session time and the day's total at once) → +15 min a heavier font → +30 min additionally a short, gentle "breath". Nothing before the threshold: a pill that appears earlier, greyed out and missing half its content, reads as a glitch, and it spends the one moment of attention this app may ask for on a number nobody has asked about yet.

**Forbidden**: fullscreen overlay, modal windows, a forced break countdown, "Skip break", blocking input, having to click anything, depending on the menu bar — the bar is sometimes hidden (auto-hide, notch, fullscreen), so whatever it shows is an addition to the HUD and never the only channel.

## 5. Data and privacy

The MVP does not require statistics. Optionally, locally: `todayActiveTime`, `longestContinuousSession`, `numberOfBreaks`; a minimal view like `47m / today 4h12`.

We do not log keys, do not store content, do not take screenshots, do not collect per-app activity. No account, cloud or backend.

## 6. Implementation

### Variant A — Hammerspoon (prototype)

```lua
IDLE_PAUSE_THRESHOLD = 120
REAL_BREAK_THRESHOLD = 300
HUD_SHOW_THRESHOLD   = 2700
UPDATE_INTERVAL      = 1
```

`hs.canvas` as a floating, click-through, focus-less window; updated once per second; configuration through constants at the top of the script.

### Variant B — native app (Swift/SwiftUI/AppKit)

If the prototype holds up: an accessory app with no Dock icon (or optional), autostart at login, a borderless `NSPanel` with `canBecomeKey = false` and `ignoresMouseEvents = true`, the panel above regular windows, correct handling of Spaces/fullscreen, very low CPU usage. Idle time through HID/Quartz.

## 7. MVP configuration

| Setting | Default |
|---------|---------|
| Show reminder after | 45 min |
| Pause counting after idle | 2 min |
| Reset after idle | 5 min |
| HUD corner | top-right |
| HUD opacity | 70% |
| Launch at login | yes |

Optionally: font size, corner offset, show seconds, show today's total.

## 8. Reference scenario

| Time | What happens |
|------|--------------|
| 08:30 | work starts, HUD hidden |
| 09:15 | `45:00` — the HUD appears by itself |
| 09:22 | `52:00` — work continues, the user clicks nothing |
| 09:25 | walks away from the computer |
| 09:27 | after 2 min of idle the counter stops growing (the session is still alive) |
| 09:30 | 5 min of idle — the counter resets, the HUD disappears; the session that goes into the statistics is **55:00** (up to 09:25), not 57:00 |
| 09:34 | return; the first input starts a new session from zero |

## 9. Out of scope for v1

A "work / personal" classification by the foreground app:

```
work:     Claude, Terminal, VS Code, Xcode, Cursor, Slack, Linear
non-work: Lightroom, Photos, Chess, Steam
```

A browser would require classifying domains. To be considered only if it turned out to be exceptionally simple — the user judged it a side feature relative to the main goal.

---

## 10. Changes made during implementation (2026-09-17)

The specification above describes the product intent and remains in force. Below is what changed during the build — with the reasoning, because that is the value of this document.

**The Hammerspoon prototype stage is dropped.** We build the native app right away. Reason: `NSGlassEffectView` and free dragging of the panel have no equivalent in `hs.canvas`, so the prototype would answer questions we are not asking anyway.

**The HUD shows two numbers, vertically.** The current session on top, today's total underneath. They tell themselves apart without any label — by type size, weight, colour and format (`:` versus `h`).

**The HUD is draggable.** This collided with the click-through requirement, because a window that catches the mouse does not let clicks through. The solution: the panel is transparent to clicks until the cursor **rests on it for 180 ms**. A cursor passing over the HUD never activates it, and if the switch is late by a frame, the click flies through to the window underneath — that is, where the user was aiming. A safe direction of failure.

**Corner + offset from the configuration replaced by a free position.** Stored as `(monitor UUID, corner, offset)`, not as an absolute point — a point does not survive a resolution change or a monitor being replugged.

**The pill is always dark**, regardless of the system mode. Following the system appearance produced, in Light mode, dark text on glass sampling the dark window underneath — unreadable. Verified live, not deduced.

**Seconds disappear after an hour.** `52:13` → `1h04`. A ticking seconds digit draws peripheral vision most strongly exactly when the session is longest and calm matters most to us.

**The day starts at 4:00**, not at midnight — otherwise a session past midnight loses its daily total in the middle of work.

**Display sleep stops the counter immediately, but becomes a break only after `REAL_BREAK`.** Originally it was "immediately as a break" and that was too harsh: closing the lid for a minute to move to another chair wiped out the session. Absence is therefore subject to the same time logic as keyboard silence — with one difference: the `IDLE_PAUSE` grace period is not extended, because two minutes of leniency are for someone reading at a desk, not for a closed laptop.

**The grace period is leniency for a running session, not a bonus to its recorded length.** Originally `IDLE_PAUSE` stayed in the counter forever: walking away from the desk after 20 minutes of work recorded a 22-minute session, because nobody subtracted those two minutes. So when a break is recognised, the session is rolled back to the last real input — in `longestSessionToday` and in the daily total. A consequence to accept: the daily total on the HUD can, at that one moment, step back by up to two minutes.

What is subtracted is what was really credited, not a flat amount. With keyboard silence the full `IDLE_PAUSE` comes out, because the counter had time to count it. With absence the counter froze at the moment of the event, so it gives back `min(IDLE_PAUSE, absentSince − lastInput)`: a lid closed 40 seconds after the last click gives back 40 seconds. A flat amount would steal a minute of real work there.

**Absence is ended by the first input, not by a wake notification.** `willSleep`/`didWake` and `screensDidSleep`/`screensDidWake` have no pollable counterpart, so trusting them without end means one lost wake freezes the counter until the app restarts — and a dark wake, which generates notifications without any input, would roll back the 5-minute countdown. Therefore system sleep and display sleep only *start* absence; it is sustained solely by the lock screen and the console state, read from the windowing session at every tick. An exception to the rule "input proves presence": when a hard reason holds us, input is the password on the lock screen or a second user typing, so it proves nothing.

**We do not read the lid state.** `screensDidSleep` fires only when all displays go to sleep, and `willSleep` in clamshell mode does not fire at all — so working with the lid closed on an external monitor keeps counting, and so it should. `AppleClamshellState` would be true exactly when the user is working normally.

**One wake-up instead of polling.** During absence the counter stands still and nothing can move it until the break threshold, so the scheduler asks for exactly one tick — at that moment. The timer is never the source of truth: `DispatchTime` deadlines stand still during sleep, so long waits go on the wall clock, and every tick recomputes the difference from `CLOCK_MONOTONIC_RAW` anyway.

**The menu bar carries the time, but does not replace it.** The original rule was "the menu bar is a gateway to settings, never a carrier of time"; it yielded, because a counter next to the icon costs not a single wake-up beyond those we take anyway — the fifteen-second beat is trimmed only to a full-minute boundary, and fifteen divides sixty — and it answers the question "how long have I been at this?" through the whole hour before the HUD has anything to say. The granularity is per-minute and only per-minute, regardless of the HUD's seconds setting: a flickering seconds digit in a bar the eye returns to hundreds of times a day would be exactly the distraction the whole app avoids. The counter is always present, in a break too (`0m`) — disappearing text would shift all the other icons of the bar sideways and back. A click no longer shows any numbers in the menu itself — it raises the pill (§15); a fresh reading right before the menu opens stays, because with the HUD hidden the last one can be fifteen seconds old, and the button's title is visible throughout the expansion. The rule "we do not rely on the menu bar" remains intact: the bar is sometimes hidden, so the HUD stays the only guaranteed channel, and the counter itself can be turned off with one switch. There are two routes to settings: the bar's menu and a right click on the HUD — reopen from §18 raises the pill, not the settings window.

**Two presence guards that the specification did not foresee and that turned out to be mandatory:** the lock screen (typing the password is HID input, so it would zero the idle time) and user switching (the idle counter is system-wide, so a second person's typing would be added to our time).

**Bundle identifier: `dev.kedrzu.Elapse`.**

---

## 11. Changes made after the first day of use (2026-09-18)

**The "whisper" tier before the threshold removed.** The HUD appeared five minutes before the set time, at 50% opacity and without the daily total — `hudWhisper = hudShow − 5 min`. The idea was that reaching the threshold would be "an arrival, not an event". In practice it read as a glitch: the app showing up not when told to, greyed out and missing half its content. Now there is nothing below the threshold, and at the threshold there is everything at once. A pathology disappeared along the way: with the threshold set to the minimum (5 min), `max(0, hudShow − 300)` gave zero, so a session of zero length already qualified as visible and the pill never left the screen — during breaks as well.

**The break has its own counter.** When the session counter freezes, the pill switches to the duration of the break. It shows **always**, even after a short session: "how long have I not been sitting" is a question a ten-minute session raises as often as a forty-five-minute one. The cost is that the pill appears after every two minutes of silence — including silence spent reading — so a `Show break timer` switch was added.

**HUD visibility no longer follows from the counter.** It could not: `endSessionIfAny` zeroes `continuousWorkSeconds` exactly at the moment the break becomes worth showing, so whatever asked the counter put out the pill just when it had something to say. The engine now publishes a ready decision (`HUDPresentation`), and the view does not derive it again.

**The break summary lives in the engine, not in the HUD controller.** It was tempting to latch onto the *transition* "break → nothing" on the view side. It does not work: an absence lasting the whole night is recognised, booked and closed inside a single `tick()`, so a transition observer never sees the break state even once — exactly when "you were away from the computer for nine hours" is worth saying. State in the snapshot survives that.

**The wake cap keys on "screen is off", not on "HUD visible".** The 60 s limit existed in case of a lost `didWake`, which would leave a frozen clock in the corner of the screen. With the break pill, `shouldShowHUD` is true for the whole absence, so a lid closed for the night would take a wake-up every minute for ten hours. `screenIsOff` (a non-empty set of absence reasons) is an honest predicate and still applies the cap in the one case it was written for.

**The activity assertion covers the live break counter.** During a break the state is `.realBreak`, which is exactly the moment when the assertion is normally released — and a timer throttled by App Nap would show a counter that jumps instead of ticking.

**Colour and icons enter the pill.** The rule "no tint, ever" was knowingly broken: a break really *is* a different state, and telling it apart from a running session at a glance is the whole point of this change. The boundaries that remained: a temperature ramp (white → warm bone → amber), never red; the break in a cool blue, outside the session ramp; background tint ≤ 0.12 opacity and never on the tier at which the pill arrives. The tint goes as a `backgroundColor` layer inside the glass, not through `NSGlassEffectView.tintColor` — the latter is not animatable, and a jump of hue on the largest coloured patch on the screen is the same "motion attractor" this app avoids.

**`make hud-preview`.** The pill in each of its states, over white and black backgrounds, rendered with the real `HUDModel` and the real `HUDContentView` — not a copy. A copy is exactly the drift that the menu bar glyph preview was created against, and this composition has many more moving parts.

**Seconds return after an hour — and this reverses the decision from §10.** That one said: `52:13` → `1h04`, because a ticking seconds digit draws peripheral vision most strongly when the session is longest. After a day of use it turned out to be inconvenient in the other direction: a counter that stops ticking stops looking alive, and it loses resolution exactly where one most wants to know how long exactly one has been sitting. The session and break counter is now a clock along its whole length — `1:22:05` — and `keepSecondsPastHour` disappeared as a setting, because its "off" state ceased to exist.

The grammar sharpened along the way and came out better for it: **what is alive is a clock (colons only); what stands still carries units (`4h 07m`)**. The menu bar stays at minutes regardless of the seconds setting — there the argument from §10 still applies in full.

---

## 11. Rebuilding the HUD into a micro-panel (2026-09-18)

The pill was redesigned on the `design.pen` canvas (direction **C2 — Micro-panel with a status icon**, node `VIds0`). The "Diagnosis and shared rules" frame in the same file lists what did not work in the previous layout; below is what followed from it for the code. Three decisions from §10 are reversed, and that is exactly the content of this chapter.

**The HUD is horizontal, not vertical — reversing "The HUD shows two numbers, vertically" from §10.** A square tile with the state on the left, next to it columns `LABEL / number` separated by vertical hairlines. The reason is geometric: vertically the widget had one line, then two, then three, so its height jumped at every transition and the eye had to look for the main number anew. Now the height comes from the tile (12 + 40 + 13 = 65 pt) and is **identical in all states** — the `heightIsConstant` test guards it.

**The window's anchor point has three states horizontally, not two — `HUDPlacement.Corner` goes away.** The pill's width changes when the context column arrives or leaves, so the window has to grow in the direction that leaves alone what the user actually set. At the left edge it grows right, at the right edge left, and **parked in the middle of the screen it grows both ways at once** — otherwise a HUD nicely centred on the monitor would slide off the axis at every entry into a break. The assignment is decided by splitting the screen into three parts: the pill's centre in an outer third is an edge, everything in between is the middle. The vertical axis stayed two-state, because nothing changes height there. The old four-corner encoding still decodes — the offsets mean the same, and a failed decode would throw the user's HUD back to the default corner.

**The main number has a fixed anchor point.** Its distance from the edge the window is pinned to is padding + tile + gap — nothing that depends on the number of columns. At the left edge it was enough to count from the left. At the right the layout is **mirrored**: the tile at that edge, the columns read toward the centre, the text in a column pushed to the right. `HUDContentView.layout` walks the elements from the anchor side, so that the slack from rounding the window width lands on the opposite side and not under the number. A centred pill is not mirrored and has nothing to anchor there — the window's axis is pinned, not an edge, and mirroring the layout while dragging across the centre of the screen would be motion for its own sake. The mirror does not change the size, so `metricsDiffer` knowingly does not see it: dragging the pill across the axis redraws it in place.

**The glass tint goes away — reversing "colour and icons enter the pill" from §10.** That decision stays halfway: colour still tells the states apart, but no longer tints the glass. The diagnosis from `design.pen` is merciless and right — amber on the digits, the background and the icon at once blended, over a bright editor, into a dirty-grey blotch instead of shouting. The rule that replaces it: **state colour only on the tile, its icon and the main number; the glass stays neutrally dark always.** Escalation is carried by the warmth of the hue (white → `#F2C275` → `#FF8A55`, never further into red) plus the tile background's opacity (0.10 → 0.12 → 0.14). Along with the tint, the `+1 pt` ramp and `.bold` on higher tiers went away: those were changes of shape, and the shape is to stand still.

**The daily total loses its own box.** The chip was a rounded background inside a rounded background — two radii and two fills on two hundred points of width. Now it is simply one more column, separated by a line and a quieter typeface. With the chip went the calendar glyph, which next to "4h 07m" carried no information beyond the `TODAY` label.

**Icons are from Lucide, not SF Symbols.** The first attempt took the nearest system names (`hourglass`, `pause`, `shoeprints.fill`) and that was a mistake: SF Symbols mix outline variants with filled ones and are optically tuned to Apple's weights, so three glyphs in the same tile came out as three different kinds of drawing. Lucide is one 24 pt grid, one 2 pt stroke and rounded ends — exactly the "one icon family and one weight" that the diagnosis frame demands. The SVGs sit in `Resources/Icons`, `NSImage` reads them natively as vectors, so the size slider costs nothing. An hourglass instead of the monitor from the sheet: the monitor says "you are looking at a screen", the hourglass says "time is passing", and the number right next to it counts it. `design.pen` was synchronised so that the sheet and the code do not drift apart.

**JetBrains Mono instead of `monospacedDigitSystemFont`.** That SF variant keeps the digits tabular but leaves the letters proportional, so `4h 07m` sat in a different rhythm than `1:04:37` beside it. In a reader built entirely of number columns, that is the whole game. Two weights (Regular 400, Medium 500) in `Resources/Fonts`, the OFL licence beside them, registration through `CTFontManagerRegisterFontsForURL` instead of `ATSApplicationFontsPath` — because `make hud-preview` compiles these sources into a tool without a bundle and is to go the same way. A missing file costs the typeface (fallback to SF Mono), not the HUD.

**The labels are localised from day one (originally written in Polish).** `WORK`, `BREAK`, `PAUSED`, `TODAY` — all nouns or participles naming a stretch of time, all in capitals. Previously "today", "sat" and "paused" appeared once after the number, once below it, each time in a different size. They go through `String(localized:defaultValue:)`, so a build without the catalogue — the preview, a test — still draws real words. The Settings window stays in English for now; that is separate work.

**`Settings.fontSize` defaults to 20, slider 12…28.** The meaning does not change — it is the size of the session counter — but in the new composition the counter is 20 pt and everything else is a proportion of it, so at 20 the HUD comes out 1:1 with the sheet. `register(defaults:)` does not write, so whoever did not touch the slider gets the new value without a migration.

**The corner radius has one definition.** It was computed in three places (`HUDHostView`, the chip in `draw(_:)`, a copy in `RenderHUDPreview`). Now `HUDContentView.cornerRadius(scale:size:)` computes it from the same scale as everything else, and the window and the preview ask it. The pill's outline is drawn by `HUDContentView` itself — so it is identical on glass and on the reduce-transparency path.

## 12. The session survives an app restart (2026-09-18)

The session was supposed to survive a restart from day one — `state.json` and `StateRecovery` exist for that. In the development loop it never did, for three reasons at once, and each had to be touched separately.

**An event journal beside the counters snapshot.** `state.json` is an aggregate captured at a random moment: every second between writes is a second of drift, and app start has to guess what happened from the age of the file. `events.jsonl` has the opposite shape — sparse, timestamped records appended at the moment of the event: `sessionStarted`, `sessionEnded`, `breakStarted`, `breakEnded`, `dayRolled`, `appStarted`, `appStopped`. One line is one record, so a line that does not parse costs one event, not the whole file — unlike a single JSON document, which `StateStore` can only set aside whole.

The event carries the timestamp of the moment **it describes**, not the moment of writing. A session ends at the last real input before silence, and the tick that notices it can come long after — a break begun and ended inside one late window is booked in a single pass. Hence also `sessionStartedWall`: a session so far had no start moment, only a growing counter, so it could not have an identity surviving a process shutdown.

**SIGTERM and SIGINT go through the normal shutdown.** AppKit installs no handler, so the default disposition killed the process before `applicationWillTerminate` could write anything. This is not an edge case: `make run` and `make install` do `pkill` on the running copy, so every rebuild threw away up to a minute of counters and — more importantly — left no trace that the app had been *asked* to exit. `signal(SIG_IGN)` before setting up the `DispatchSourceSignal` is mandatory: the source observes the signal, it does not consume it.

**A clean exit is evidence.** Recovery now distinguishes two cases. A killed or crashed process says nothing, so the gap must be shorter than a work break for the session to survive (`recoveryBreak`). A process asked to exit left `appStopped` right before the last snapshot, and that buys a wider window (`cleanRestartWindow`, 10 minutes) — because the time since then is a rebuild or an update, not an unobserved absence. The marker must belong **to that** snapshot (an older one is a leftover from another run) and must not come from an exit during an absence, because an exit with a frozen counter says nothing about whether that absence became a break.

A wider window buys continuity, not credit. How much of the gap counts as work is still answered by `ActivityAccounting.creditedSeconds`, and for an interval nobody observed that answer is at most `pause` — thirty minutes of blind gap gives two minutes, not thirty. So loosening the gate does not produce false work; the gate decides *session continuity*, the arithmetic decides the *amount of time*, and only the former needed changing.

**`recoveryBreak` and `cleanRestartWindow` are exempt from `ELAPSE_FAST`,** just as `breakLinger` was before. Acceleration exists to walk through a *behaviour* in a minute. Shortening the recovery threshold along with it made the development loop destroy exactly the state it was meant to exercise: with `realBreak = 5 s`, no rebuild fits.

**A session closed by recovery gets its end in the journal.** A launch that finds the session cannot be kept appends `sessionEnded` with `reason: "recovery"`, stamped with the last real input. The run that session belonged to no longer exists — nobody else will record it, and a journal without the end of a session lies.

**The test bundle no longer touches live state.** `ElapseTests` has `TEST_HOST = Elapse.app`, so `make test` launched the real app on the real `~/Library/Application Support/Elapse`. That cost counters and was bearable; with the journal it stopped being so — a bogus `appStarted`/`appStopped` pair affects whether a real session survives the next restart. `AppDelegate` recognises a test run by `XCTestConfigurationFilePath` and does not build the environment.

---

## 13. Returning from a pause is not a break (2026-09-19)

**Moving the mouse after a pause brought back the word `BREAK` on screen.** After two minutes of silence the pill switched to `PAUSED`, and the first input set `breakEndedAt` — and `publish()` unconditionally chose `BreakKind.returned`, which is drawn with the break label, the break glyph and the cool accent. At the moment of return the user thus got a change of word, icon and colour to "break", standing for eight seconds (`breakLinger`), while the counter behind it was already growing again.

A summary makes sense only when the break actually **closed the session**. A pause does not close it — by definition: two minutes of reading is not a break, and leniency below the threshold is credited as work. So returning from a pause is not the end of something, just a continuation. The pill returns to `WORK` at the moment of input, keeps counting and leaves the screen after `resumeLinger` (4 s) instead of `breakLinger` (8 s) — enough that it does not vanish in the same frame in which the keyboard was touched.

**The criterion is "the session survived", not "this was idleness".** A short display sleep or a lock below `realBreak` closed nothing either, so they return by the same route. One rule instead of two, and the one that is true.

**Nothing in the existing state distinguished the two cases, hence `breakClosedSession`.** `sessionBeforeBreak` is seeded from the live counter for an ordinary pause too, and a session made of leniency alone ends with length zero — so it is wrong in both directions. `continuousWorkSeconds` starts growing in the same tick that notices the return, so it would switch the state in the middle of the linger. The flag is set in `endSessionIfAny`, **after** `beginBreakDisplay()` — because a pause that grew into a break takes the early return from that call and still has to be marked.

The second term of the predicate, `sessionBeforeBreak > 0`, is not a repetition of the first: silence with no session behind it — app start on a machine idle for ten minutes — closes nothing either, and there the break is the only thing worth saying. That case keeps the summary.

**The return pill is floored at `.normal`, not published in its own tier.** This looks like a breach of the rule "below the threshold there is nothing", but it is not: the break pill by design appears below `hudShow` (§11), so this is the tail of a presence that already exists, not an arrival ahead of time. A session that managed to earn a louder tier keeps it.

**`resumeLinger` is exempt from `ELAPSE_FAST`,** like `breakLinger` and for the same reason: it is reading time for a human, not a work threshold.

**The journal does not change.** The `breakStarted`/`breakEnded` pair is written for a pause too — the journal records what happened, not what was drawn, and at the moment of `beginBreakDisplay` the engine does not know whether the silence will grow into a break. `breaksToday` still counts only the real ones.

---

## 14. One session colour, one pill layout (2026-09-19)

**The session hue ramp goes away — this reverses part of §11.** The session colour climbed white → `#F2C275` → `#FF8A55` with the tier (`normal` / `elevated` / `insistent`), and the tile's background opacity followed (0.10 → 0.12 → 0.14). The ramp asked the user to read **hue as quantity** — and that is the one thing in which hue is weak: to tell whether the pill is white or cream today, you have to remember it from half an hour ago. The two lower steps were indistinguishable in peripheral vision anyway, and the highest turned a calm reading into a warning. How long one has been sitting is told by the number — that is what it is there for.

What remains is **one warm amber `#F2C275` through the whole session**, with tile opacity 0.12. The boundaries from §11 apply unchanged: colour only on the tile, its icon and the main number, the glass neutrally dark, never red. The break still comes out in cool blue, the pause is still a fade to grey — those three colours tell **states** apart, not degrees of one state, and that is a job for which hue is suited.

**With the ramp goes all of the escalation — this reverses the progression from §5.** With colour taken from the tiers, two things remained: the window-opacity ladder (0.95 → 0.98 → 1.00, a difference not visible even side by side) and the "breath" — a slow pulsing of opacity every five minutes after 75 minutes of session. A hidden state that cannot be seen is only a hidden state; and pulsing is motion, and motion at the periphery of vision is exactly the currency this app decided not to spend. The pill looks and behaves identically from the first minute of the session to the last.

`HUDIntensity` ceased to exist, and `HUDPresentation.session` no longer has a parameter. The `elevated` and `insistent` thresholds dropped out of `Thresholds` and `Settings`, and so did `EngineSnapshot.intensity` — `Thresholds.intensity(forSession:)` replaced the `showsHUD(forSession:)` predicate, because that is the only question left. `HUDAccent` has three cases (`session`, `paused`, `rest`) instead of five, and the pill's opacity is one constant (`baseAlpha`) plus a boost on cursor hover.

**The mirrored layout at the right edge goes away — this reverses §11.** The pill at the right corner mirrored its content: the tile at the edge, the columns read toward the centre, the text pushed right. The argument was about anchoring the main number. In practice it cost more than it bought: the same pill looked like two different objects depending on the corner it stands in, and dragging it across the screen's axis rebuilt its composition on the fly — motion exactly where the app avoids it.

The layout is now one: the tile on the leading edge, columns to the right, both lines in a column flush left. The promise "the main number does not jitter" stays — its distance from the leading edge is still padding + tile + gap, regardless of the number of columns — and pinning the window's right edge when the width changes is done by `HUDPlacement`, that is the frame, not the content. `HUDPlacement.mirrored`, `HUDContentView.Model.mirrored` and `HUDController.remirror()` ceased to exist, along with the mirrored strip in `make hud-preview`.

## 15. The pill on demand (2026-09-19)

**The rows in the menu bar's menu were a worse copy of the pill.** `Session: 12m` and `Today: 4h 07m` answered the same question as the HUD, only more weakly: minutes instead of seconds, no break context, no colour, no interrupted session beside it. Two surfaces with the same numbers are two surfaces to keep in agreement. Both rows go; the counter next to the icon itself stays, because it answers a different question — "how long have I been at this?" — and it is visible without clicking.

**In exchange the pill shows on demand.** It is held by two surfaces: the Settings window and the expanded menu bar menu. The handles are a set, not a counter — the menu can be opened from inside an open Settings, and `present()` on an already open window reports a second time and under a counter would leave an orphaned handle, that is a pill on screen until the end of the day. When the last handle lets go, three seconds of grace remain: enough to close Settings and manage a glance at the corner, and too little to mistake for a new visibility rule.

**The peek overrides both silences, but erases neither.** The engine's `.hidden` means "this session has not yet earned a pill", and the *hide until next session* latch means "this session never will" — except that the user has just opened a surface that asks the very question the pill answers. So it answers and falls silent again, and after the peek the latch is exactly where it was. An exception in the other direction: "hide until next session" clicked *during* a peek drops all handles — it is an explicit dismissal and wins over any window that happens to be open. Everything the engine actually says passes unchanged, so a peek during a break shows the real break, not an invented session.

**The tick trimmed at the composition root, not in the engine.** `suggestedInterval` returns fifteen seconds while the HUD is hidden and has no right to learn what a peek is — `Core` does not know HUD concepts. The cap to one second sits in the `TickScheduler` closure, that is the only place that sees both sides. A peek lasts seconds, so a one-second tick costs nothing worth naming.

Ceased to exist: `MenuBarController.sessionRow`, `.todayRow` and `.refreshRows()`. Added: `HUDPeek` (a pure type, with its own test set), `HUDController.setPeek(_:held:)`, `.isPeeking`, `.onPeekChanged`, `MenuBarController.onMenuOpenChanged` and `SettingsWindowController.onVisibilityChanged`.

## 16. The pill that rearranges itself (2026-09-19)

**Work loses the tile — this narrows §11.** The hourglass glowed in the corner of the screen eleven hours a day and so ceased to mean anything: a sign that never changes carries no information, and this was the largest element of the pill. From now on the tile belongs to the states that are an **event** — the pause (`pause`) and the break (`coffee`). Work is not an event, it is the default state, and the default state does not deserve a badge. The session colour stays where §14 left it, minus the tile: on the main number and its label.

**The break gets a cup instead of feet.** `footprints` said "you walked away from the desk", that is, it described a movement that is no longer there — by the time the pill draws it, the user has long since stopped going anywhere. `coffee` names what a break is meant to be, not the action that started it, and as a shape it is compact and symmetric, so in a 40 pt tile it reads from the corner of the eye better than two narrow prints. The `design.pen` sheet (node `SMWLB`) carries this glyph and the code follows — one family, one weight, as the diagnosis frame from §11 demands. `footprints.svg` goes away from `Resources/Icons`.

**The promise "the main number does not jitter" narrows to states with a tile.** Without a tile there is nothing to balance with visual weight, so the asymmetric padding goes away and both sides get `padContent` — the work number sits 18 pt from the edge, the break number still 68 pt (padding + tile + gap). That is acceptable, because the promise always concerned columns arriving and leaving **within** one state, not jumps between states; at the screen edge the pill is pinned by its window frame, not its content. The tests guard both values separately (`primaryValueIsAnchoredWithinTileBearingStates`, `theTilelessPillStartsAtItsContentPadding`); `heightIsConstant` applies unchanged, because the height comes from `Metrics`, not from whether the tile is drawn.

**The layout difference is now animated, because it became visible.** Work is two columns without a tile, the break is three with a tile — fifty points of displacement which, as a redraw in place, read as a glitch. In comes `HUDRenderState`: an intermediate layer between `HUDContentView.layout` and `draw(_:)`, holding only drawing instructions with the colour decisions already made. `interpolated(from:to:t:)` **returns the same type it accepts** — and that one thing settles all the rest: the resting path and the animated one go through the same drawing code, every test is a value comparison without an AppKit harness, and a state change in flight starts from literally the pixels that are on screen, so there is no jump by construction.

**The row moves like a rigid body.** The first version let the new column in where it would land — and that was a mistake visible only on the sheet: `PAUSED` appeared exactly where `WORK` was just passing through, that is, two semi-transparent numbers on the same pixels. So an element existing on one side only slides in **from behind the leading edge**, offset by exactly as much as the surviving columns travel; the pill clips it on the way. In addition, departures finish before arrivals begin (`handover = 0.45`), so the crowded middle of the transition holds one legible layout instead of two pale ones on top of each other. This is guarded by `nothingPassesThroughAnythingElse`, which samples four transitions at twenty frames each and does not allow two legible columns to overlap.

**An element's identity is its label.** `WORK` on entering a break is not two columns swapping places, but one that changes rank: it shrinks from 20 to 13 pt, drops the Medium weight halfway (there is no typeface in between) and goes from amber to white 0.72. The tile is matched by presence and materialises in the middle of its own frame instead of flying in from a corner; the hairlines by index; two glyphs share one box and swap by opacity, because between the pause bar and the footprints there is no intermediate shape.

**The endpoints are exact, not computed.** `a + (b - a) * 1` in binary floating point is not `b` — 0.949 plus its own complement lands a few ulps past one — and a pill at rest a few ulps off its colour is a pill whose resting state is an animation frame. The interpolation returns the endpoints instead of computing them, and everything below inherits that exactness.

**One clock, one commit per frame.** The window-frame animation through `NSAnimationContext` (0.35 s) goes away; `resizeToFit` is from now on always immediate. Geometry is animated solely by `HUDController.tick`, which in a single `CATransaction` with implicit actions disabled asks the view for the size for this frame, sets the window frame from it and only then paints — otherwise the glass radius chased the window it was supposed to clip. The clock is `NSView.displayLink(target:selector:)`: it follows the refresh rate of the chosen display (the pill is dragged between 120 Hz and 60 Hz), sleeps with the screen and calls on main, so it does not need `nonisolated(unsafe)`, of which this repository has not a single one. `HUDTransition.Schedule` is arithmetic alone, with no clock and no view — progress is a function of time, not of frame count, so a dropped frame shortens the animation instead of stretching it.

**The pill must land in its final state even when not a single frame arrives.** Three independent guarantees: `retarget` writes the target model immediately, so VoiceOver, the menu header and `fittingSize` are correct from t = 0; a one-shot watchdog at `duration + 0.2 s`; `onFinish` is called exactly once per `begin`, by every exit path, and unconditionally settles the content and the frame. `begin` disarms the previous clock **without** finishing it — a re-target is a continuation, and settling at that point would pull the pill to a state it is no longer heading for.

**Who rules the window frame.** One at a time, through `FrameOwner`: slide in/out, a content transition, or dragging. The fade and the slide rule only the window's opacity and position, the transition only geometry and drawing, so they may overlap — and with a 1.2-second fade they will. A content change arriving in the middle of a slide-in or a drag is applied immediately: below 60% opacity nobody will see the rearrangement anyway, and a window animating from under the cursor is simply a bug. `hudPanelDidEndDrag` reads `panel.frame` to compute the anchor, so a slide in flight would record a position twelve points off — hence `transition.cancel()` at the start of a drag.

**Not animated: the one-second tick and the size slider.** After this change the tick is *cheaper* than it was — `Layout` depends on the model exactly through the set that `metricsDiffer` covers, so the frame cache survives a tick and no text is measured any more. This is guarded by `aTickCannotMoveAnything`, pinned at the level of pure values: a test asserting "AppKit was not called" would be testing AppKit. A change of `Settings.fontSize` settles immediately, because a slider lagging behind its own handle reads as broken, and it is the only case in which the corner radius and all the baked glyphs change at once.

**The cost of text in motion.** Type sizes between the endpoints are quantised to 0.5 pt (Core Text caches glyphs by `(face, size)`, so a fractional size different on every frame is a one-hundred-percent miss on every glyph); the quantisation sits inside a pure function, that is, it is part of the contract, not a trick of the drawing layer. Text colour interpolates for free, because Core Text caches glyph coverage, not composited pixels. The icon is the opposite case: the cache is keyed by `(name, side, colour)`, so the tint never interpolates — two glyphs baked once and cross-fading by opacity are two entries the app would bake anyway for two resting states. The cache is now keyed by `HUDColor`, not `NSColor`, because two `NSColor`s naming the same amber hash differently when they came from different colour spaces.

**Showing and hiding: fade plus a slide in a direction from the nearest edge.** The two-point drift goes away. The direction is computed by `HUDPlacement.entryOffset` from the resolved frame, not from the anchor — `clamp` can move the frame after the anchor has had its say, and a pill dragged anywhere deserves the same treatment as one standing in a named corner.

**`animator().setFrameOrigin(_:)` animates nothing and says not a word about it.** `frame` is an animatable `NSWindow` property, `frameOrigin` is not — the proxy silently swallows the call, leaving the window at its starting position until something else sets the frame. Measured, not guessed: through the proxy `setFrameOrigin` held y at 412 for the whole duration of the animation, while `setFrame` carried it 412 → 400. The two-point drift from §11 went the same way, that is, it never worked — with two points there was simply no way to see it. All window position animations go through `setFrame(_:display:)` from now on.

**The distance is one pill length, not the resting gap.** The first attempt moved by twelve points and that was a mistake worth remembering: **in twelve points there is no room from which the eye could read a curve.** Ease-out exists solely as a *change* of speed, and a change of speed needs a path; twelve points is indistinguishable from a jump, from linear motion and from no motion — and that is exactly how it was reported. The pill's height is its one dimension that does not change in any state, so "one body length" is a unit this project already has. The edge-proximity threshold is the same number: if you are close enough to an edge to have come from it, you fit within the distance you cover to arrive.

**The curves are explicit, because the named ones are too weak.** Entry decelerates `(0, 0, 0.2, 1)`, exit accelerates `(0.4, 0, 1, 1)` — the standard reading of something arriving versus something being dismissed. The named `.easeOut` is `(0, 0, 0.58, 1)`: measured over 0.6 s it gives 28% of the path in the first sixth of the time, against 48% for this curve, and the difference between those two numbers is the difference between motion that has a shape and motion read as linear.

**The slow fade from §11 is reversed: one length, one curve, one animation group.** That decision gave the fade 1.2 s, so that the pill would "materialise instead of arriving", and the slide its own shorter curve. In use it read as **two events instead of one**: on entry the pill finished moving and went on brightening in stillness, and on exit it moved, stopped and only then faded out. Motion whose parts end at different moments has no single gesture to read — and it was reported, rightly, as stiff.

What stays is **200 ms**, one curve and **one `NSAnimationContext.runAnimationGroup` for both properties**, so opacity and position have the same start, the same length and the same pace. Measured on an entry run: 0.46/0.45, 0.69/0.69, 0.85/0.84, 0.97/0.96 — the slide and the fade diverge by one percentage point at most and land together. This serves the intent of §11 better than the long fade: the pill stops asking for attention because it is **short**, not because it is slow. The Reduce Motion path takes the same length, only without the displacement.

There are three rules. **One axis, never two**: a diagonal entry is a different kind of motion — a dealt card — and doubles the path the eye has to take in. **A tie is settled by the vertical**, because the default placement is a corner with equal margins on both axes, so a tie is the typical case; the vertical is the OSD idiom on this platform, and the horizontal is the axis along which the pill grows, so reserving it for resizes keeps the two motions distinguishable. **Farther than 48 pt from every edge — fade only**, because there is then no edge to come from. `.centre` is not a special case, and that is the crux: `centre` says in which direction the pill **grows**, not in which it moves — centred horizontally but parked at the top, it has twelve points of margin and slides down; centred on both axes it has margins in the hundreds of points and only fades in. Both fall out of the geometry, without branches.

**Reduce Motion and `reduceEffects` turn off both** — motion is an effect — leaving the fade at 0.4 s / 0.3 s and zero displacement.

Added: `HUDRenderState` (with `HUDColor` and `HUDEasing`), `HUDTransition` (with `Schedule`), `HUDPlacement.entryOffset`, `HUDContentView.renderState(for:)`, `.retarget(_:)`, `.advance(to:)`, `.settle()`, `.adopt(_:)`, `.currentSize`, `.currentCornerRadius`, `.lastChangeMovedScale` and two test sets. Ceased to exist: `HUDContentView.update(_:)` and the animated variant `HUDController.resizeToFit(animated:)`. `make hud-preview` draws a third strip — five frames of the `WORK → PAUSED` transition passed through the same pure function the app calls sixty times a second.

## 17. Fast mode does not touch real data (2026-09-19)

**`ELAPSE_FAST=1` destroyed a user's session, and that was not an accident but a missing boundary.** Fast mode divides every threshold by sixty so that a whole day can be walked through in a minute — that is, it is a **different app**: it ends a session after five seconds of silence, counts breaks that never happened, and records all of it, because surviving a restart is the whole job of `StateStore`. Pointed at the real store, as it was, a single debug run reaches into the user's real day and deletes it.

On 19 September at 12:14 a fast-mode launch closed a live 68-minute session nine seconds after start — `sessionEnded reason:break seconds:4058.67` — and then for a minute kept appending sessions and breaks of a dozen seconds each. There is no undoing it, because this data is by definition the thing that survives.

**The rule is one and without exceptions: an accelerated run shares nothing with a real one.** `StorageLocation` is the only place that decides this, and all three stores ask it: the counters (`state.json`) and the journal (`events.jsonl`) go to `~/Library/Application Support/Elapse (fast)`, and the preferences to the suite `dev.kedrzu.Elapse.fast`. The directory is a sibling, not a temporary one, because fast-mode state is meant to survive its own restart — that is half of what there is to test in this mode. The preferences go separately, so that a debug run does not re-park the real pill, change the type size or answer the first-launch question on the user's behalf. The cost is that fast mode starts from factory settings — which is the right default behaviour anyway when the goal is to reproduce a bug.

**The branch is an explicit argument, not only a read of the environment.** The test bundle inherits `ELAPSE_FAST` from the `run` scheme, so a test that sees only the mode it happens to run in would say nothing about the one that ships. `supportDirectory(accelerated:)` and `defaults(accelerated:)` are pure and both branches can be checked from a single process; the argument-less variant is a thin layer over `isAccelerated`. The switch must be opt-in — a default of `true` would mean that the shipped app writes to the sandbox and at startup looks as if it had lost everything.

**A run that writes elsewhere says so out loud.** `StorageLocation.announce()` in `main.swift` logs the path and the domain at startup. A process quietly keeping a second set of books is worse than one that keeps none.

## 18. Launch as a question about time (2026-09-19)

**Reopen stops opening Settings.** Elapse has no Dock icon, so a second launch does not create a second instance — Launch Services sends a reopen to the running process. Until now the answer was the Settings window, on the principle "to configure Elapse, open Elapse": an affordance that does not need to be discovered anywhere. A day of use showed that it answers a different question from the one being asked. ⌘Space, four letters and Return is the gesture by which one asks *how long have I been at this*, not the one by which one goes to change a threshold — those are in the bar's menu and under a right click on the pill, that is, where one reaches for them anyway. So reopen raises the pill for four seconds and does nothing else. A cold start does the same, because with no Dock icon the pill is the only sign that anything happened.

**Four seconds, not three.** `peekGrace` is the tail of an event — what remains after closing the window that held the pill. Here the whole event is a glance, and the user only starts looking for the corner of the screen after Return. A separate constant, `flashDuration`, because it is a separate quantity and a coincidence of numbers would be an accident.

**A peek without a handle.** The other surfaces hold the pill for as long as they are open and have somewhere to put a handle. A launch does not: it ends before the pill has had time to appear. Hence `HUDPeek.flash(at:duration:)` — a deadline alone, no handle. The deadline takes the `max` with an existing one, so a second firing in the middle extends the glance instead of cutting the running one short; and under a handle it does nothing, because a deadline hidden under a handle is a deadline that will fire at exactly the moment the handle lets go.

**The pill does not run away from under the cursor — and that was a bug, not a missing feature.** The peek's grace period expired in the middle of a held context menu and took the pill down with it; the same happened under a motionless cursor. `HUDPeek` knew two external surfaces (`.settings`, `.menu`) and not a single thing happening on the pill itself. Two handles were added: `.hover` and `.contextMenu`. The menu handle is taken **before** `popUp`, not in `menuWillOpen` — between the two there is tracking, which the timer can enter. It is released by `menuDidClose`, not by a line after `popUp`, because an item's action need not run before tracking returns; "hide until next session" does `releaseAll()` in that action, and a late release of the handle is then a no-op — `release` does not start a grace period for something nobody held.

**Hover hangs on the dwell, not on the cursor position.** `isInteractive`, not `pointerIsInside()`: a pill that appeared under a cursor that happened to be left there has `dwellSuppressed` and does not catch a handle — otherwise a mouse put down would pin it for the rest of the day. The cursor on the pill thus means the same as it always did: that someone *hovered over* it.

**`setPeek` splits in two.** The hover handle is taken in `setInteractive`, and that is called from `hide()`, which `refresh()` leads to — that is, recursion. `holdPeek` touches only the peek state and its timer; `setPeek` is `holdPeek` plus `refresh()`. Hover does not need a refresh, because one can only hover over a pill that is on screen anyway. In addition `hide()` releases the hover handle with zero grace before it starts animating anything: a three-second grace begun in the middle of disappearing is, for the nearest tick, a command to "show", and the pill comes back the moment it finished leaving.

## 19. Nineteen languages from one catalogue (2026-09-21)

All strings had gone through `String(localized:defaultValue:comment:)` from day one — `HUDStrings`, `MenuBarStrings`, `SettingsStrings`, one message in `LoginItem`. Exactly one thing was missing: the catalogue. `Resources/Localizable.xcstrings` adds 48 keys in eighteen languages next to Polish: English, German, French, Spanish, Italian, Portuguese (Brazil), Dutch, Swedish, Czech, Ukrainian, Russian, Turkish, Arabic, Hindi, Japanese, Korean and Chinese in both scripts.

**The source language is Polish, not English.** `developmentLanguage` and `CFBundleDevelopmentRegion` said "en", while `defaultValue` held Polish sentences — that is, the bundle declared English and shipped Polish. This is not cosmetic: the development language is the one the system falls back to when the user speaks none from the list. Declared falsely, it did not change the result (Polish went out either way), but it changed it from intended to accidental. Now both say `pl`, and `pl.lproj` in the bundle carries the same words as `defaultValue`. (Reversed in §25: the source language is now English.)

**`knownRegions` in `project.yml`, because the catalogue alone is not enough.** Xcode compiles from `.xcstrings` only those localisations whose region the project knows — a language added to the catalogue and not added there vanishes silently at build time and leaves no trace, neither in errors nor in the bundle. After `make build`, nineteen `.lproj` directories lie in `Elapse.app/Contents/Resources`; that is the only proof that anything actually arrived.

**The four pill labels are column identities, not just words.** `HUDContentView.Column.label` is what `HUDRenderState.interpolated` uses to recognise that a column is "the same" on both sides of a transition. Two labels with the same text are two columns indistinguishable in the animation — and German, Italian or French want one word for both `BREAK` and `PAUSED`. Hence `PAUSE` next to `STOPP`, `PAUSA` next to `SOSPESO`, `PAUSE` next to `ARRÊT`. This is not a matter of the translator's taste and must not be left to his discretion, so a test guards it.

**What we do not translate.** The name "Elapse" — it is the same everywhere. The `h` and `m` suffixes in `TimeFormatter`: they enter `widthTemplate`, that is, the width on which the counter's anchoring rests, and a wider unit would move the one number that is meant to stand still. The `/Applications` path and the `make install` command — those are not sentences, but things to type.

**`LocalizationCatalogueTests` reads the bundle, not the source.** The compiled `Localizable.strings` taken from the `.lproj`, not the `.xcstrings` from the repository: a catalogue that parses but does not reach the bundle is to fail here. Four invariants — every language has exactly the same key set as the source, none carries an empty string, every `%@` survives translation, the four HUD labels differ in every language. None of them checks the *content* of a translation; whether `ARBEIT` or some other word is the better German for `WORK`, a test will not decide, and pinning one sentence per language would turn every word correction into a test correction.

**Arabic works, but does not mirror.** The text shapes correctly — CoreText does that — but the pill's columns are laid out by hand from left to right and do not change order in RTL. The Settings window, being SwiftUI, mirrors itself. A mirror for the pill is separate work in `HUDContentView`.

---

## 20. A break nobody unplugged (2026-09-21)

**Symptom.** A session below the threshold, walking away from the computer — and the pill shows neither a pause nor a break. It looks like the rule "a break requires a previously visible work pill". There is no such rule and there never was: §11 says plainly that the break shows **always**, `publish()` checks `breakSince` before the threshold, and the test `aBreakAppearsWhenTheCounterFreezes` guards it. The correlation with the threshold was true, but the cause was the reverse — it is not a guard, it is a **missing fallback**. When `breakSince` was lost, `publish()` fell through to `earnedPill`: with a session ≥ 45 min to `.session`, so something was on screen and the defect could not be seen; with a shorter one — to `.hidden`.

**Silence between two ticks vanished entirely.** Only silence ≥ `realBreak` was handled, through `endSessionIfAny`. Silence in the range `[pause, realBreak)` that began and ended between two ticks went nowhere: `advance` did not call `endSessionIfAny` (gap too short), and `setLastInput` had already moved `lPrev` to the closing input, so `publish` saw only the fresh input. It disappeared without a pill **and without a `breakStarted`/`breakEnded` pair in the journal** — that is, the journal recorded different things depending on where the ticks happened to fall. A second route into the same hole was `resolveAbsenceIfPossible`, which measures `away` from `absentSince`, not from `lPrev`: a screen going dark after a minute of inactivity gave away the first seconds of silence, and `suggestedInterval` then asked for a single wake-up in five minutes.

**The fix sits in `setLastInput`, not in `advance`.** It is the only place both routes pass through, and the last moment at which both ends of the silence are still in hand — before `lPrev` and `lastInputWall`, which `beginBreakDisplay` anchors to, are moved. The new `credited` parameter carries the credit that this tick had already added to the counter: without it, an "interrupted session" absorbs work done *after* the silence. `advance` passes it, `resolveAbsenceIfPossible` has nothing to pass — and that is precisely why its frozen counter is already an honest answer.

**The linger counts from the first frame, not from the return.** `breakEndedAt` is anchored at the instant of the real input, that is, always in the past, and the linger ran from it — so the expiry condition boiled down to "idle ≥ 8 s in the tick that notices the return ⇒ delete". Eight seconds is less than the tick cadence with the screen off (sixty), so the design deleted breaks it had not had time to show — and in the soft version gave them a fraction of eight seconds, under a fade that takes a fifth of it. A third anchor, `breakShownAt`, measures **screen** time; the deadline is `max(return, first frame) + linger`. In the ordinary run the return is later, so nothing changes.

**`breakSeenLive` is a separate field, not a question about `breakShownAt`.** This is not decoration. `.session` in answer to a return from a pause makes sense only as the *tail of an appearance* — the pill had just said PAUSED. A predicate reading the marker directly would trip over itself: a pause discovered after the fact would show PAUSED for one frame, acquire the marker and in the next frame decide it had been on screen all along — jumping to WORK before the user's eyes. The answer is fixed once, at the moment of return, when it is still true. For the same reason a pause discovered after the fact keeps its own word (`.paused`) instead of borrowing the break's: a pill answering BREAK to four minutes of silence that killed nothing is exactly the error §13 was written against.

**`breakRecall` = 120 s is the limit of the guarantee, not an exception to it.** The guarantee reads "every break gets its seconds", not "gets them whenever we notice it": a summary makes sense as long as the return it describes is the last thing that happened. This decision had been made by `endBreakDisplay` until now, except that the limit there was the linger itself. Two minutes, not one, because the worst *normal* tick delay is sixty seconds plus fifteen of leeway — a tighter limit would eat exactly the cases it exists for. Exempt from `accelerated(by:)`, like both lingers and for the same reason.

**The pause threshold stays at two minutes.** The cost described in §11 — the pill appears also after silence spent reading — is accepted knowingly, because "always" means always.

## 21. One window: History and Settings (2026-09-24)

**The Settings window became the app window.** A sidebar with two places, as in System Settings, no subsections — at this width all the settings cards are visible at once. A custom layout, not `NavigationSplitView`: the system sidebar brings its own material, selection colour and collapse button, and this window is the pill's surface at a larger size. The sidebar is a step darker than the window (`#161618`), and at its bottom stand the same two numbers as in the pill.

**Size changes the layout, not the scale.** Default 1120 × 804, minimum 820 × 640, the frame remembered through `setFrameAutosaveName`. From 860 pt of content (counted without the sidebar) the cards go in two columns, below that in one. A narrow History hides AVERAGE, FROM – TO and the week card — what stays is what answers "how did the day go". The day axis always takes the full width: a wider window gives more legible hours, not bigger numbers.

**The pill peeks only on the Settings tab.** The reason from §15 concerns settings — half of them describe the pill — not the window. History configures nothing in the pill, so it does not touch it. On the other hand the window itself, as long as it is visible, clamps the tick cadence to a second, as a visible pill does: a counter in the sidebar standing still for fifteen seconds would look frozen.

**History reads the journal, not a new store.** `SessionHistory` reconstructs sessions from the event journal tolerantly, because the journal was written for surviving a restart, not as a diary:

- events are sorted by `at`, preserving file order on ties (recovery appends the end of a session before the `appStarted` of the run that writes it);
- a `sessionStarted` without a close (a crash, a reboot across the day boundary — `StateRecovery` does not then write `closedSession`) ends at the last event the journal heard about it; `appStarted` is not such evidence, because a clean restart sustains the session;
- a session's length is `seconds` from `sessionEnded` — work, not clock; a pause lengthens the span on the axis, not the numbers. Work longer than its own span (it happens in the earliest logs) is clipped to the span;
- sessions shorter than a minute are noise and do not make it into History;
- the current session comes from the engine (`sessionStartedWall` + the counter) and replaces the one left open in the log;
- a session belongs to the logical day in which it began — a list that cuts a session at the day boundary would show two sessions that nobody had.

The journal is read once on opening the window; after that the model receives every new event directly from `engine.onEvent`, and the current session from every snapshot.

**The journal: a file per day, no retention.** Fourteen days sufficed for surviving a restart, but not for History — a month calendar with two weeks of data would be half empty, and every limit is only a deferral of the same problem. Instead of `events.jsonl` with rotation there is an `events/` directory with files `YYYY-MM-DD.jsonl`, named by ISO date, so they sort as strings:

- an event goes to the file of **the date of its `at`** in the local time zone, not the date of writing — the end of a session appended by recovery in the morning belongs to yesterday. Not to the logical day: its start hour is a setting and could shift under already named files;
- `last` (the stop marker at start) reads from the newest file backwards and ends at the first hit; an old marker vouches for nothing anyway, because `StateRecovery` trusts only the one that matches the snapshot;
- the old `events.jsonl` is split once at startup (`migrateLegacyLog`), lines copied byte for byte, and the file removed only when all days are on disk. A migration interrupted halfway finishes at the next start: a line already present in a day's file is not written a second time.

**The day axis counts hours from the clock face**, not from midnight: on the day of a time change, ten o'clock is nine hours after midnight, and it is meant to stand under the label `10`. The 9–23 range stretches when a day went outside it, never shrinks — two days side by side have the same hour in the same place.

**The "long" session threshold is the pill threshold.** Full amber on the axis and in the list means "the pill showed up"; the list draws bars on a two-threshold scale, so the threshold is a line through the middle. The calendar is shaded in four steps (`DayIntensity`: up to 2 h, 2–4 h, 4–6 h, 6 h+), because a continuous ramp would make two different days out of five and five and a half hours.

**`make history-preview`** renders the real window on an invented September (including day 21 IX from `design.pen`, session by session), passed through the same `SessionHistory`. `make settings-preview` now renders the whole window, not just the column. Both at the default and the minimum size.

**Note (2026-12-15):** since the UPDATES card (§26), Settings scrolls at the default size.

## 22. One "open", from everywhere (2026-09-24)

**The window got doors proportionate to what it has become.** The routes to it remained from the time when they led to rarely visited settings: two clicks in the menu bar, Spotlight only flashed the pill (§18), and a click on the pill deliberately did nothing. Since §21 the window is the app's main surface — History, and in the sidebar the same two numbers as in the pill — so the three gestures by which one reaches for Elapse now do the same thing: they open it in one move, on the tab shown last.

**Bar icon: left click is the window, right click is the menu.** The convention of menu bar tools. A left click with the window in front and active closes it — a toggle; with the window hidden behind someone else's it pulls it to the front, because that click asks for the window, not for its closing. Right click and ⌃click show the same menu as before. The menu is lent to the button only for the duration of the click (`item.menu = menu; performClick; item.menu = nil`) instead of `popUp`, because that is the path AppKit takes for an item with its own menu: the same highlight, the same position and the same `menuWillOpen`/`menuDidClose` pair that holds the pill (§15).

**Reopen opens the window — a reversal of §18.** That argument was good: ⌘Space, four letters and Return is the question *how long have I been at this*, not a wish to change a threshold. Except that today the window's sidebar answers that question just as the pill does, and next to it stands the whole day and the history. A cold start does not change: it still only raises the pill, because a window at every login would be intrusive, and `make install` would open it at every rebuild.

**A click on the pill opens the window — a reversal of the rule "a click does nothing".** The argument was the mental model the user would have to learn. "Click a thing to open its app" is a model everyone already has — that is how a notification banner and Live Activity work. A single click, not a double: the 180 ms dwell (§10) already filters out clicks "on the way", and the 3 pt threshold tells a click from a drag.

**Along the way: a click left a drag behind.** `mouseDown` reports the start of a drag before it is known whether the mouse will move, and a `mouseUp` without movement reported nothing. The controller was left with `dragMouseStart` and `frameOwner == .drag`: `pollHover` never disarmed the pill ("never disarm mid-drag"), so the `.hover` handle kept it on screen, and transitions stood blocked until the next drag. Now both endings of the gesture go through `endGesture()`.

**Quit in the window.** Since a left click in the bar no longer shows the menu, "Quit" is there a right click, and not everyone will think of a right click. So at the bottom of the sidebar stands a quiet row, "Quit Elapse" (the Lucide `power` icon), styled like an unselected navigation item. It goes the ⌘Q route: `terminate` → `applicationWillTerminate` → `appStopped` → state write.

**The pill's menu speaks the app's language.** It was in English in a Polish app; now it takes its words from `MenuBarStrings` (two new keys: `menu.hideUntilNextSession`, `menu.resetPosition`) and starts with "History…" and "Settings…", like the bar's menu.

## 23. Excluded apps (2026-10-05)

Michał wanted to be able to name apps in which time is not work: as long as one of them is in the foreground, its inputs are not to extend the session, and Elapse is to decide that a break is in progress.

**A hard reason for absence, not a filter on idle.** The first thought — to pretend that inputs in the excluded app did not happen — would give it two minutes of grace counted as work, and only then the pause. Yet switching to a player *proves* that work has ended, exactly like a closed lid. Hence `AbsenceReason.excludedApp`: the counter stops at the moment of switching (`graceAtFreeze` is practically zero, because the switch itself is an input), a stay shorter than `realBreak` is a pause and the session continues, a longer one ends it like any break. Hard, not soft, for two reasons: it is polled at every tick like the lock screen, so it cannot go stale, and an input during it is exactly the input that is not to count — `unbroken` in `tick()` must not take it as evidence of return. Persistence and `StateRecovery` needed no changes: it is simply an absence with `awaySinceWall`.

**The screen is not off.** `screenIsOff` skips this reason. The user is looking at the screen, so the pill says what it says for ordinary silence — PAUSED, then BREAK with a counter — instead of switching to the mode of a screen that nobody sees.

**Read at the tick, the notification only hurries it.** `FrontmostAppSource` is the fifth seam; the engine itself decides whether the bundle ID is on the list (`excludedBundleIDs`), so the rule is testable without AppKit. `NSWorkspace.didActivateApplicationNotification` only does `kick()`, so that the freeze falls on the moment of switching and not on the nearest tick — with the pill hidden even 15 s later.

**The list in Settings.** The EXCLUSIONS card: a sentence of explanation, a row per app (icon, name, "Remove"), an "Add app" menu with the running apps (only `.regular` — menu bar agents cannot be in front anyway) and "Other…" with an `NSOpenPanel`. The bundle ID and the name are stored, so that the list has something to show after the app is uninstalled.

**Privacy unchanged.** The foreground app is read only to compare with the list; it does not go into the journal or `state.json`.

### Running, not in the foreground (2026-10-07)

The first version did not survive the first TV series. Michał was watching in VLC and got exactly what is described above: a pill over the film, first PAUSED, then BREAK. With a session above the threshold, the session pill hung there from the first second. The second thing came out in conversation: switching for a moment to another app, or opening the next episode, left two-minute "work sessions" between two breaks. The third: from the outside one could not tell whether the exclusion worked at all, because a film watched without touching the keyboard and ordinary silence look the same.

**The trigger is that the app is running.** `FrontmostAppSource` gave way to `RunningAppsSource` (`NSWorkspace.runningApplications`), and the `didLaunchApplication`/`didTerminateApplication` notifications only do `kick()`. Whoever is working does not need a player in the background. The price: VLC does not quit when its window is closed, so until ⌘Q everything is a break. The text on the card says so plainly.

**A pause from the start, a break after `IDLE_PAUSE`.** The counter stops at the moment of launch, as before, but the session ends after the pause threshold (2 min), not the break one. `absenceBreakThreshold` in the engine swaps the threshold in three places: the end of the session in `tick()`, the wake-up in `suggestedInterval`, the state in `publish()`. Two minutes is a sufficient debounce for a look into the player. A break after five would leave session-stubs between episodes. `resolveAbsenceIfPossible` stays at `REAL_BREAK_THRESHOLD`: the reason is already lifted there, and the session was closed by an earlier tick anyway.

**The pill disappears, the menu bar counts.** The paragraph "The screen is not off" above is out of date. `EngineSnapshot.excludedAppRunning` is a separate bit, not `.hidden`. `presentation` stays true, so the menu bar shows the break glyph and its minutes, and the *Hide until next session* latch does not take the film for the end of a session. `HUDPeek` hides the pill as long as the bit stands. A peek, that is an open window or the flash at launch, still wins. The cadence in the meantime is whole minutes, because only the menu bar is looking.

**A summary after the return.** While the app is running, the engine does not set `breakShownAt`, so after ⌘Q the break goes through the existing "discovered after the fact" path and the pill shows for `breakLinger` how long it lasted. An excursion shorter than `IDLE_PAUSE` does not begin displaying a break at all, so it leaves nothing.

**The journal says why.** `breakStarted` gets `reason: "excludedApp"`, without the app's name. It is the only way to check after the fact that the exclusion worked.

## 24. Menu bar without an icon during work (2026-10-09)

**Time alone during work.** The glyph before the counter says *which* counter it is, and all day it is the session counter — so the clock stood there carrying no information. Now during work the bar holds just `12m`. The glyph appears only when the number changes meaning: the pause sign at `.onBreak(.paused)`, the cup at every other break. The split is the same as `HUDModel.symbol(for:)`, and the images are the same Lucide files as in the pill, converted to template images — the earlier `figure.walk` from SF Symbols was a third sign for the same moment.

**The clock returns when time is turned off.** An item with no title and no image has zero width, and it is the only handle to the window when the pill is hidden. So with the counter off, during work the bar keeps a clock with a pendulum; in a pause and a break, their glyph.

## 25. English is the source language (2026-12-15)

**The code and the design speak English; Polish is one of the nineteen localisations.** §19 made Polish the source language so the bundle would stop declaring English while shipping Polish. That fixed the lie, but kept Polish in every `defaultValue`, comment, test fixture and frame of `design.pen`, which made the repo unreadable to anyone but its owner and put the source text in a language only one of the nineteen speaks. Now `developmentLanguage`, `CFBundleDevelopmentRegion` and the catalogue's `sourceLanguage` say `en`, every `defaultValue` is the catalogue's `en` value word for word, and the only Polish left in the repo is the `pl` column of `Localizable.xcstrings`.

**A Polish Mac still sees Polish.** The system picks a localisation from the user's language list among the ones the bundle ships, and `pl.lproj` is still there with the same words. The development language only decides what a user gets when none of their languages is in the bundle — that fallback moves from Polish to English, which is what a Finnish user would have wanted from the start. `LocalizationCatalogueTests` holds both: Polish preferences resolve to `pl`, an unsupported language resolves to `en`.

**The previews now show English.** `make hud-preview` and the window previews compile the sources without the bundle, so they draw `defaultValue` — the source text, which is now English. The `Makefile` runs the window previews under `-AppleLocale en_GB`, so their dates speak the same language as their words instead of the machine's.

## 26. Updates (2026-12-15)

**An update installs only on a break.** Elapse is never quit during the day, so installing at quit would wait days; a prompt would nag a passive monitor. On a break the session is already closed, so the restart costs nothing: the day's total and the longest session survive, and nobody is watching the pill. If a break is under way when the download finishes, it installs at once. Otherwise Sparkle installs at quit.

**No windows except one the user asked for.** Nothing appears on its own: no prompt, no release notes, no progress. Check for Updates in the menu and in Settings is the only thing that shows UI, because the user asked.

**The state is visible where the user looks for it.** Settings has an UPDATES card with the version and what the updater is doing, and the menu offers Check for Updates… and, once something is downloaded, Restart to Update to X.

**Not under development.** The updater never starts under tests, in Debug or with `ELAPSE_FAST=1`, so a development build cannot replace itself or touch the live app. Why Sparkle, and what it costs: `decisions/sparkle-updates-installed-on-a-break.md`.
