# Elapse

A passive monitor of continuous sitting at the Mac. It counts how long you have worked **without a proper break**
and, once a threshold is crossed, shows a small, translucent pill in the corner of the screen:

```
╭──────────╮
│  47:18   │   ← current session
│   4h12   │   ← today's total
╰──────────╯
```

The counter keeps growing. Nothing blinks, nothing blocks the screen, nothing needs a click.

## Prime directive

**Zero manual operation in normal use.** Success criterion: you can use Elapse all day long
without performing a single conscious action in its interface.

There is no: Start/Stop, projects, tags, timesheets, break confirmation, "Skip break", modal windows,
forced countdown.

## What Elapse is **not**

- not Pomodoro (rigid cycles do not survive an irregular way of working),
- not a time tracker (it does not care **what** you work on),
- not a productivity management app.

The only goal: **restoring awareness of elapsed time** when you start sitting for too long.
On request — and only on request — a second number stands next to the time: what came out of that time
(see [The day's output from GitHub](#the-days-output-from-github)).

## Activity model

The source of truth is the macOS system idle time (`CGEventSourceSecondsSinceLastEventType` with the
`hidSystemState` state) — no event taps, no key logging, **no TCC permissions whatsoever**.

| Idle | State | Effect |
|------|-------|--------|
| `< 2 min` | `ACTIVE` | `continuousWorkTime` grows |
| `2–5 min` | `SHORT_IDLE` | counter stands still, session is **not** reset |
| `>= 5 min` | `REAL_BREAK` | `continuousWorkTime = 0`, HUD disappears, session goes to the stats **cut short at the last input** |
| first input after a break | — | a new session starts on its own, from zero |

The 2/5 min split is deliberate: two minutes of reading a document is not a break, five minutes of
silence is a reasonable approximation of leaving the desk.

The grace period is leniency toward a **running** session, not a bonus to its recorded length. As long as
the session lives, those two minutes count as work — you come back before the fifth minute and lose nothing. The
moment the silence turns out to be a break, they are taken back: `longestSessionToday` and the daily total get the time up to the
**last real input**. Working from 9:00 to 9:20, then leaving, gives a 20-minute session, not 22.

Time is computed from timestamp differences, not by `+1` per tick. The naive rule ("if idle is below the
threshold, add the delta") inflates time on every late tick: a tick after 600 seconds would credit
600 seconds of "work" for 600 seconds of absence. Elapse carries the moment of the last input from both ends of the
window and reconstructs what really happened — the same tick credits exactly 120 seconds of grace,
and when the break is recognised, gives them back.

The clock is monotonic (`CLOCK_MONOTONIC_RAW`, which **counts during system sleep**), so NTP corrections,
time zone changes and DST cannot disturb the counters.

### When Elapse stops counting

Beyond plain inactivity, the counter **freezes immediately** on any event that proves
absence: system sleep, display sleep, a locked screen and a switch to another user.
Immediately, because the two-minute grace period is for someone reading at the desk, not for a closed
lid. Such an absence becomes a **break** only after the same 5 minutes as silence at the
keyboard — closing the laptop for a minute to move to another chair is not a break.

At the level of the **recorded** session length, absence and silence end the same way today: both cut the session
at the last input. The difference remains where it is visible live — with silence the counter keeps growing for
two more minutes of grace, with a closed lid it freezes at once. That is why absence gives back at a
break only as much grace as it managed to count: a lid closed 40 seconds after the last click
gives back 40 seconds, not a flat two minutes.

These are not extras — the idle counter is **system-wide**, so without a console guard a second person's typing
would be added to your time, and typing a password on the lock screen would reset the idleness.

Absence is ended only by the **first input**, not by the wake notification itself. Thanks to that, time
is counted with the same arithmetic as for plain inactivity, a dark wake does not roll back the break countdown,
and a lost `didWake` notification cannot freeze the counter permanently. System sleep and display sleep
have no polled counterpart, so on their own they do not sustain absence — only the lock screen and the console state
do, read from the windowed session on every tick.

A closed lid with an external monitor attached generates none of these events and **rightly
keeps counting** — you are simply working on the second screen.

### Excluded apps

In Settings (the EXCLUSIONS section) you can name apps that are not work — a media player,
a private messenger. As long as one of them is running (it does not need to be in the foreground),
Elapse does not count work: the counter stops the moment it launches, input proves nothing during that time,
the pill disappears, and the menu bar counts the break. A stay shorter than the pause threshold (2 min) is a pause and the session carries
on, a longer one ends it. After the app quits (⌘Q) the pill shows how long the break lasted.

## HUD

A horizontal micro-panel: a square tile with the state, next to it `LABEL / number` columns separated
by vertical hairlines.

```
┌─────────────────────────────────────┐
│  ⧖   WORK      │  TODAY             │
│      45:00     │  4h 07m            │
└─────────────────────────────────────┘
```

- visible only after the threshold (45 min by default) and complete right away — nothing before the threshold,
- **also shows on demand before the threshold**: while the Settings window is open or the
  menu bar icon's menu is expanded, the pill comes to the front and stays for another three seconds after
  they close. The preview overrides both the threshold and "hide until next session" — and afterwards both
  come back untouched,
- **the height is constant in all states** (65 pt at the default size), and the width grows
  in the direction that does not move what you set: to the right at the left edge, to the left at the right edge,
  and in both directions at once in the middle of the screen — a centred pill stays centred. The screen divided
  into three parts decides which applies,
- the layout reads **the same in every corner of the screen** (tile on the left, columns to the right), and the
  main number stands at a constant distance from the leading edge, so it does not twitch when a column is added next to it
  or disappears,
- **break counter**: when the session counter freezes (silence ≥ `IDLE_PAUSE`), the main column switches
  to the break time — different icon, different colour, different label — and the interrupted session stays beside it as a
  `WORK` column. After `REAL_BREAK` is exceeded the colour reaches full strength,
- **return**: after a real break a summary stays up for another eight seconds; after a mere pause
  (the session never died) the pill returns straight to `WORK`, keeps counting and hides after four
  seconds,
- **state colour sits only on the tile, its icon and the main number**; the glass stays neutrally
  dark in every state. A session has one colour for its whole duration — warm amber; a break
  moves away from it into a cool blue, a pause is a fade to grey,
- icons from [Lucide](https://lucide.dev) (one grid, one stroke), numbers in JetBrains Mono,
- always-on-top (status bar level), present on all Spaces, does not take focus,
- **click-through by default**; hold the cursor on it for 180 ms and it can be grabbed
  and dragged or clicked, which opens the app window. A cursor merely passing over the HUD never
  activates it, so a click "on the way" is never lost,
- dragging snaps to screen edges and axes; the position is stored as
  `(monitor UUID, horizontal anchor, vertical anchor, offset)`, so it survives a resolution change,
  hiding the Dock and replugging a cable,
- right click opens a small menu (history, settings, hide until next session, start the session
  over, reset position, quit),
- built on `NSGlassEffectView` (Liquid Glass, macOS 26+); with "Reduce Transparency" on
  or the "Reduce effects" setting it turns into a solid pill.

The pill is pinned to the dark appearance regardless of the system mode. Reason: it floats over arbitrary
content — a white editor at 10:00 and a black terminal at 10:01. Following the system appearance gives
dark text on dark sampled glass in Light mode, i.e. unreadable. White on a dark glass
pill reads over practically any background.

### Time format

Two grammars, and the difference between them is the point of the whole format.

**A counter that is alive is a clock**: `52:13`, after an hour `1:22:05`. Colons all the way,
seconds always tick — hours are one more field, not a change of notation. This applies equally to the session
and to the break: the two numbers stand one above the other, and a second grammar would read as a different kind of
quantity. Colour, icon and label tell them apart, not punctuation.

**A number that stands still carries units**: the daily total is `4h 07m` in the column under the `TODAY` label,
in a quieter typeface and with no background of its own. Nothing in it ticks and the letters say so. It used to be `4h07`,
which reads like a serial number, not a length of time.

Turning off "Show seconds" takes the last field from the clock, not its shape: `52m`, `1:04`. The menu bar
stays at minutes regardless of this setting — it is the one strip of the screen the eye returns to
all day long, and a digit changing there every second is exactly the pull on the gaze this
app is supposed not to exert.

Numbers are in JetBrains Mono, and every field is laid out in a slot as wide as the widest value of the
same shape — the pill must not change width when the digits roll.

## Configuration

| Setting | Default |
|---------|---------|
| Show the reminder after | 45 min |
| Stop the counter after | 2 min |
| Show break counter | on |
| Start a break after | 5 min |
| The day starts at | 4:00 |
| Text size | 20 pt (range 12–28; scales the whole composition) |
| Show seconds | yes |
| Daily total | yes |
| Menu bar icon | yes |
| Time in the menu bar | yes, in minutes |
| Launch at login | to be enabled manually |
| The day's output from GitHub | off |
| Lines of code in the capsule | off |
| Excluded repositories | none |

The day starts at 4:00, not at midnight — otherwise a session running past midnight would have its daily
total zeroed in the middle of work.

### Window: History and Settings

One resizable window (1120 × 804 by default, minimum 820 × 640), with a sidebar
of two items. At the bottom of the sidebar live the current session and the day's total — the window says the same as the pill.
The window remembers its size, position and last tab. A wider window changes the layout, not the scale:
from about 1080 pt the cards stand in two columns, below that in one and the content scrolls.

**History** shows one day: work, the number of sessions, how many crossed the pill threshold,
the longest, the average and the span of the day, and below that the day timeline (9–23, stretched when the day went
beyond those hours). Further down is a month calendar shaded in four levels (up to 2 h, 2–4 h,
4–6 h, 6 h+), week bars and the list of sessions with the breaks between them. Everything is computed from the
event log; the current session comes from the engine, live. A session belongs to the day on which it started.

**Settings** in two columns: TIME and PREVIEW on the left, APPEARANCE, GENERAL, EXCLUSIONS and GITHUB on the right. The preview is
the real pill (the same `HUDModel` and `HUDContentView`) on a placeholder wallpaper — the size slider
finally has what it changes right next to it. The pill on the screen only peeks while the Settings
tab is open; History does not touch it.

### The day's output from GitHub

An optional integration, off by default: until you turn it on in the GITHUB card, Elapse does not
run `gh` even once and does not connect to the network. Once on, a second glass capsule stands next to
the pill — an answer to "was this time productive?", counted, not judged:

- **purple bar** — commits that landed today on the default branches of your repositories.
  With squash merge a whole stack of PRs lands as one commit, so in practice this is the number of
  finished things; repositories committed straight to `main` show up too,
- **green bar** — PR stacks opened today, with the number of PRs alone in grey next to it. A stack is a PR
  into the default branch together with the PRs stacked on its branch; branch names are not parsed,
- **percentage** — today against the median of the last 14 working days (days on which work reached the
  pill threshold). Square outlines are the way to the norm, lighter squares are what is above it,
- optionally **lines of code** `+/−` of what landed.

Commits on working branches deliberately do not count — agents commit all the time, and that number
would say how chatty the agent is, not how much got done. It is a picture of progress for motivation, not
an account: the numbers can be approximate.

Elapse keeps no token of its own — it borrows the login of the installed `gh` program. The card checks
whether `gh` is there and logged in, and says what is missing. GitHub is polled every 5 minutes
(right after enabling, launch and wake); after 30 minutes without a successful fetch the capsule turns grey
and shows the age of the data. Repositories that are not work (e.g. an automatic backup of notes) are
excluded in the same card. Design and rationale: `docs/design/daily-output/`.

### How to get to the window

Every gesture used to reach for Elapse does the same thing — **it opens the window in one move**, on the
tab shown last:

1. **left click on Elapse in the menu bar** — a second click, when the window is in front, closes it. While working,
   the bar holds only the current session time in minutes (`12m`, `1h23`), with no icon; minutes, **never
   seconds** — the menu bar is no place for a blinking digit. In a pause a pause sign appears before the time, in a break
   a cup — the same glyphs as in the pill. The counter can be turned off in settings;
   while working, only the clock remains then, as a handle,
2. **⌘Space → "Elapse" → Return** — the app has no Dock icon, so a second launch does not create
   a second instance, it sends a reopen to the running process,
3. **click on the pill** — after the cursor rests for a moment, the same one that lets you drag it.

Rarer things are under **right click** (or ⌃click): on the bar icon — "History…",
"Settings…", "Start the session over", "Quit Elapse"; on the pill — the same plus "Hide until
next session" and "Reset position". Both menus keep the pill on screen as long as they are expanded.
**⌘,** with the window on top always leads to Settings.

Quit: "Quit Elapse" at the bottom of the window sidebar, in both menus, or ⌘Q with the window on top.

### Cold start

Launching an app that is not running (login item, `make install`) **raises the pill for four
seconds** and nothing else — with no Dock icon it is the only sign that anything happened, and a window
popping up on every login would be the opposite of passivity. Exception: the first launch
opens Settings.

The preview overrides both silences: the forty-five-minute threshold and the "hide until next
session" latch. It clears neither — after four seconds everything returns to where it was.

## Data and privacy

Everything is local: `~/Library/Application Support/Elapse/state.json` (counters),
`~/Library/Application Support/Elapse/events/YYYY-MM-DD.jsonl` (event log, one file per day)
and UserDefaults
(settings, HUD position). Zero cloud, zero backend, zero accounts. The only network traffic is the
GitHub integration — off until you turn it on, and even then through your own `gh` program,
not through network code in Elapse.

The integration keeps a separate observation log, `github/YYYY-MM-DD.jsonl`: what changed in your
PRs between two polls and which commits landed on default branches. Identifiers and numbers only —
repository, PR number, branches, SHA, sizes, times — no titles
and no content. Everything the capsule shows is computed from it, so a different measure in the future can be
reconstructed from history. Excluded repositories are still recorded; the exclusion applies when counting.

No key logging, no content, no screenshots, no per-app activity.
The log contains only timestamps and event kinds — session start and end, break start and end,
day change, app start and quit. No app names, windows or titles.
The list of running apps is read on every tick solely to compare it
with the exclusion list — it reaches neither the log nor the state. The log records only that a break
began because of an exclusion (`"reason": "excludedApp"`), not because of which app.
Nothing is deleted from it — it is the only source of History. Each event goes to the file of the day
it concerns (the local date of its timestamp), so the past does not pile up in one file
that has to be read and rewritten in full.

State is written atomically: every 60 s during work, immediately on state transitions
and synchronously before sleep, shutdown and quit. Events are appended immediately, because
they decide whether a session survives a restart.

After a restart the session is restored **only** if the boot session UUID matches, the current idle
reading confirms the user is at the machine, and the gap fits within the window. The window depends on
how the previous run ended: a killed or crashed process says nothing, so the break
threshold applies; a process asked to quit left a marker and gets 10 minutes — enough to survive a
rebuild or an update. A wider window does not increase the credit: time nobody observed
counts at most as a plain grace period, so the wall clock cannot produce
work that did not happen here either.

## Known limitations

- **Bluetooth jitter.** A BT mouse on a soft surface or a trackpad pressed by the notebook emits
  micro-movements that reset the idle counter. Without an event tap (which would require the Input
  Monitoring permission) they cannot be filtered out. Locking the screen before leaving works around the problem.
- **Captured display.** Apps calling `CGDisplayCapture` (some games and media players), the screen saver,
  the login window and Screen Sharing draw over the HUD. No public API changes that — and rightly so.
- **`caffeinate`** does not touch the idle counter, but it blocks sleep, so under it only
  the plain idle logic operates.

## Building

Requires macOS 26+, Xcode 26+ and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
# once, if xcodebuild refuses because of the license
sudo DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild -license accept

make gen        # generate Elapse.xcodeproj from project.yml (the project is not in git)
make test       # unit tests (they do not touch state in Application Support)
make run        # run the Debug build with ELAPSE_FAST=1
make install    # build Release and install to /Applications
```

The `Makefile` sets `DEVELOPER_DIR` itself, so there is no need to switch `xcode-select` and break the rest of the tooling.

### `ELAPSE_FAST=1`

Divides all thresholds by 60: 45 min → 45 s, 2 min → 2 s, 5 min → 5 s. The full cycle
`ACTIVE → SHORT_IDLE → REAL_BREAK → new session` can be walked through by hand in a minute instead of an hour.

### Icon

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

## Architecture

`Sources/Elapse/Core/` imports **only Foundation** — no AppKit, no CoreGraphics. All access
to the system goes through four injected protocols (`MonotonicClock`, `IdleTimeSource`,
`SessionStateSource`, `WallClock`), which allows testing the engine as pure arithmetic.

```
Sources/Elapse/
  App/          bootstrap, delegate, composition root
  Core/         credit arithmetic, state machine, tick scheduler, day boundary
  Persistence/  on-disk state, restoring after restart, settings
  System/       idle source, session state, system notifications, autostart, `gh` and GitHub polling
  HUD/          panel, drawing, time formatting, position anchoring
  UI/           menu bar, app window (History + Settings)
```
