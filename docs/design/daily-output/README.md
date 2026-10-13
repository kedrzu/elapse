# What I got done today

Elapse today answers one question: how long have I been sitting here without a real break. This
design adds a second one, right next to it: **what did that time produce?** Counted from GitHub,
not judged — how many pieces of work were started today, and how many landed — each shown against
the user's own typical day, so "9 landed" also reads as "130% of my norm".

## Why

Elapse makes time visible. Michał works most of the day through coding agents, and on a long day
the pill says "4h 07m" and nothing else — which answers "how long" but leaves the more nagging
question open: was that time productive, or did it just pass? Today there is no glance-sized
answer to that; the evidence is scattered across GitHub, and nobody goes and adds it up mid-day.

The goal is motivation, not measurement. The user's own words: these are partly vanity metrics,
and that is fine — what matters is the feeling that the hours in front of the screen turned into
something. That also sets how exact the numbers have to be: a best-effort picture that is usually
right, not a record anyone settles accounts with. A number may be slightly off, and yesterday may
read a little differently tomorrow ([why that is acceptable](DECISIONS.md#d21)).

## What changes once it exists

Forty-five minutes into a session the pill appears, as it does today, with the session and the
day's total. Next to it, a second piece of glass says that today nine pieces of work were opened —
eighteen PRs, because agents cut work into stacks — and that seven things have landed on main,
which is the usual day already. At ten in the morning the same place says one started, nothing
landed yet; by evening it has filled past the norm. Nothing has to be opened or clicked.

## How far this design goes

In: work opened and work landed today, from GitHub, against a 14-day norm; optionally lines of
code. Deferred: what the AI agents cost in API dollars — designed far enough to pick up later
([where that stopped](DECISIONS.md#d17)). Later still: tasks closed in Linear. Out: renaming the
app — Elapse no longer only tracks time, and the name may have to follow, but that is a separate
question.

## What counts, and why not the obvious things

The obvious measure is commits, and it is useless here. On one ordinary day the user's local
repositories had 105 new commits — agents commit constantly, so the number tracks how chatty an
agent is, not how much got done ([commits dropped](DECISIONS.md#d19)). GitHub's own commit counts
show 2–4 for the same day, because they only look at the main branch.

Pull requests have the same problem one level up. The user's tooling cuts one piece of work into a
stack of PRs, each built on the previous one's branch: eighteen PRs opened that day were nine
things. So opened work is shown both ways — PRs, for scale, and stacks, which carry the percentage.
A stack is found from the PRs alone: a PR aimed at the repository's main branch starts one, a PR
aimed at any other branch joins whatever sits on that branch. No branch naming convention is
assumed ([the rule and the one it replaced](DECISIONS.md#d22)).

What landed is counted on the other side of the merge: the user's commits on the main branches of
their repositories. In a squash-merge workflow a whole stack arrives there as one commit, so this
counts finished pieces of work without any grouping at all — and it also sees repositories that
are committed to directly, with no PRs, which a PR count would miss entirely
([how this was checked](DECISIONS.md#d23)). Automation that commits under the user's name — a notes
vault backing itself up every half hour — would swamp it, so Settings has a list of repositories
that don't count. Lines of code, if switched on, are the lines of those landed commits.

## Off until asked for

The GitHub output is switched on in Settings and is off by default; someone who never does that
gets the Elapse that exists today, unchanged. Switching it on checks that the `gh` command-line
tool is installed and logged in, and points to where to get it if not; Elapse never asks for a
GitHub password or token of its own. It reuses `gh`'s login rather than its own, because its own
would have to be approved by every organisation the user belongs to, or would expire monthly
([the options weighed](DECISIONS.md#d13)).

## What this does to Elapse's principles

Elapse has promised no network code and no interest in *what* the user works on. Counting work
on GitHub breaks the first on purpose and bends the second: Elapse asks GitHub what happened, and
keeps identifiers and numbers, never titles. This happens only once the user switches it on.

GitHub's search has one quiet failure: an organisation that doesn't let the token in shows up as
fewer PRs, not as an error. Under the best-effort rule that is accepted.

## When the numbers are shown

The output travels with the pill. It appears when the pill appears — after the 45-minute
threshold, or on demand from the menu bar — and stays through a break, so the pill doesn't shrink
the moment the user steps away. There is no separate rule for when output is visible: a day of
short sessions simply doesn't show it unless asked, the same as the timer.

## What "a usual day" means

Each percentage compares today with the median of the last 14 days *on which the user worked* —
days whose work, by Elapse's own log, reached the 45 minutes after which the pill appears.
Fourteen calendar days would fail the obvious case: back from a week off, nine of them are empty,
the median is zero and the first PR reads as infinite percent. A lower bar fails a quieter one:
a two-minute check on a Sunday would count as a working day with nothing done. Switching GitHub on
fills in any of those 14 days Elapse hasn't watched — all of them the first time, the gap after a
week with the integration off — so the percentages are there from the first minute. The user's days vary a lot — between 0 and 35 things landed on recent weekdays,
median 7 — so percentages from 0% to 500% are normal, not an error.

## What Elapse remembers

What the pill shows today may not be what it shows in a month: the user already suspects that
"how many things did I push forward today" might matter one day, even if it is never displayed.
So Elapse does not store the numbers it shows. It keeps a log of what it saw on GitHub — each
time a pull request changed between two looks, and each commit that landed on a main branch — and
computes every number, the norm included, from that log
([what is logged](DECISIONS.md#d26)).

The log exists because GitHub keeps the result but overwrites the way there: a force-push drops
earlier commits from a PR, a rebase gives them new dates, a merge moves a PR onto another branch.
"Which PRs moved on the 12th" can be seen on the 12th, and not reliably afterwards. A PR whose
latest commit changed between two looks has moved; that needs no trust in commit dates.

It holds identifiers and numbers only — repository, PR number, commit hashes, branch names (the
stack rule needs them), sizes and times. No titles: not out of secrecy, since this is the user's
own data on their own machine, but because a title can change and nothing is computed from it.

## How we know it holds

Before building, the model was handed to an agent that could see how it works but not why, with
the task of breaking it ([the cases and what was done with each](DECISIONS.md#d27)). Nearly
everything it found is covered by three rules that follow from computing numbers out of the log:
a fact belongs to the day GitHub dated it, not the day Elapse noticed; the same PR or commit seen
twice is one entry; and every number is recomputed with the current settings, so excluding a
repository applies to today and to the norm alike. Three gaps were fixed — the norm's days, the
backfill after a pause, exclusions that survive a rename — and a few rare miscounts were accepted
as within "best effort".

## What gets built first

The whole current scope in one go: the GitHub switch and `gh` check in Settings, the list of
excluded repositories, the observation log with its backfill, and the capsule from the chosen
visual direction. Agent cost and Linear come after, as separate pieces.

## Open right now

Nothing blocks building. The visual direction is settled down to the layout: each kind of thing
gets its own band of squares, level with its number ([the chosen variant](DECISIONS.md#d25)).
