# UI brief — glancing at today's progress in the pill

## Purpose

Elapse is a passive macOS monitor of continuous work. After 45 minutes of work without a real
break it shows a small dark glass pill in a screen corner: the running session (`WORK 1:04:37`)
and today's total (`TODAY 4h 07m`), each with a % of the user's usual day. Nobody clicks it; it
is read in a glance while working.

This brief adds a second capsule, next to the existing time pill, that answers **"what has today
produced?"** — counted from the user's GitHub. The user arrives at it the same way they arrive at
the time pill: they don't — it is just there when the pill is there.

The goal is motivation: the feeling that the hours at the screen turned into something. The
numbers are best-effort, never accounting.

## The user's task

Glance at the corner of the screen mid-work or as they step away, and know in under a second:
*am I moving today — less than usual, about usual, more than usual?*

## What's in the capsule, by importance

The single question: **how much landed today, compared to my usual day?**

1. **Landed today** — number of the user's commits that reached the main branch of their
   repositories today, and its % of the usual day. In this user's squash-merge workflow one
   landed commit ≈ one finished piece of work (a whole stack of PRs arrives on main as one
   commit). This is the headline.
2. **Opened today** — work started today, as two numbers that describe one thing: **stacks**
   (pieces of work) and **PRs** (how many pull requests they were cut into). The % of the usual day
   belongs to **stacks only**; the PR count is there for scale and carries no %. Example: "9 stacks
   · 18 PR, 130%". Agents cut one piece of work into a stack of up to ~6 PRs, so the PR count
   alone is inflated — it must not read as the main number.
3. **Lines of code (optional — a user setting)** — `+added / −deleted` of the
   landed commits. The design must work both with and without it.

Removed relative to the earlier mockups `Variant G6` (`sR8CV`) and `Variant G7` (`k1ZCd`):
**commits on feature branches** (agents commit constantly — 105 on one day; it was noise) and
**merged PRs** (replaced by "landed", which is the same fact seen from the main branch).

## States

- **GitHub off** (the default) — no capsule at all; the time pill is exactly as today.
- **Morning, nothing yet** — 0 landed, 0 opened, 0%. This is the most common first sight of the
  day. It must not read as failure; the user is at the start, not behind.
- **Ordinary day** — numbers and percentages, e.g. 4 landed (57%), 6 stacks · 11 PR (86%).
- **Above the usual day** — ≥ 100%, up to ~500% on a big day (35 landed vs a usual 7 happened on
  a recent weekday). Going past the norm is the moment the feature exists for.
- **No norm** — the usual value is 0 (e.g. someone who rarely opens PRs): the count is shown
  without a %.
- **Just switched on** — counts can arrive a few seconds before the percentages (14 days of
  history are fetched once).
- **Break** — when the user steps away the time pill switches to its break states (`PAUSED`, then
  `BREAK` with the frozen `WORK` beside it, and an 8-second summary on return). The output
  capsule stays through all of them; the user specifically wants to see it as they step away.
- **Peek** — the pill can be pulled up before the 45-minute threshold from the menu bar; the
  capsule comes with it.
- **New day** — at 4:00 (the user's day boundary) everything returns to 0.

## Failures that must be visible

- **Data is old** — GitHub couldn't be reached for a long time (offline, or the `gh` command-line
  tool the app borrows its login from was logged out). The capsule still holds the last numbers.
  The user should be able to tell the numbers are not current; how loudly is a design question.

Not visible, by decision: an organisation that doesn't let the login in simply shows fewer PRs —
GitHub reports no error for it.

## Technical constraints

- **Refresh** — every few minutes, not live. Numbers move in steps, sometimes several at once:
  opening a stack adds e.g. +1 stack and +5 PRs in one refresh.
- **Realistic ranges** (this user, last 10 weekdays): landed 0–35 per day, median 7; stacks
  0–27, median 7; PRs 0–29. Lines: thousands are normal, and deletions can dwarf additions
  (one PR today: +412 / −3445).
- **Counts only** — assume the capsule knows counts and the time of each event, not repository
  names or titles. Showing *what* landed would be a new decision — flag it if the design wants it.
- **The existing pill** (unchanged, the capsule must live beside it): fixed height 65 pt at the
  default text size (20 pt; user range 12–28 scales the whole composition); always dark glass
  regardless of system appearance, because it floats over both white editors and black terminals;
  numbers in JetBrains Mono, icons from Lucide; the state colour (warm amber for work, cool blue
  for break, grey for pause) lives only on the time pill's main number; labels are uppercase
  and localised (`WORK`, `TODAY`, `PAUSED`, `BREAK`). The pill can sit in any corner or centred, and
  grows in width away from the screen edge it's anchored to — the capsule has to work on both
  sides.
- **Width** — the pill and capsule are visible all the time the pill is up, so width is paid for
  continuously.

## Questions this design should settle

1. How "9 stacks · 18 PR" reads as **one** quantity with a scale, with the % clearly belonging to
   stacks.
2. Whether the grid of squares from G6/G7 survives, and if so what one square now is — a landed
   commit? an opened stack? — and how the norm and "above norm" show in it.
3. How a 0-at-10-am capsule looks like a start rather than a deficit.
4. How "these numbers are a few hours old" shows without becoming an alarm.
5. What switching lines of code on costs in width, and whether the capsule stays balanced
   without it.
6. The words for *landed* and *opened* — they replace `MERGE`, `OPENED`, `COMMITS` (Polish in
   the earlier mockups).
