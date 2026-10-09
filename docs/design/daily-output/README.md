# What I got done today

Elapse today answers one question: how long have I been sitting here without a real break. This
design adds a second one, right next to it: **what did that time produce?** Counted, not judged —
pull requests opened and merged on GitHub, and how many dollars of AI agent usage (Claude Code,
Codex) the day burned, priced at API rates. Each number is shown against the user's own typical
day, so "3 PRs merged" also reads as "150% of my norm".

## Why

Elapse makes time visible. Michał works most of the day through coding agents, and on a long day
the pill says "4h 07m" and nothing else — which answers "how long" but leaves the more nagging
question open: was that time productive, or did it just pass? Today there is no glance-sized
answer to that; the evidence is scattered across GitHub, Linear and agent transcripts, and nobody
goes and adds it up mid-day.

The goal is motivation, not measurement. The user's own words: these are partly vanity metrics,
and that is fine — what matters is the feeling that the hours in front of the screen turned into
something. Lines of code were considered and judged a poor signal; merged PRs are a better one.

## What changes once it exists

Forty-five minutes into a session the pill appears, as it does today, with the session and the
day's total. Next to them it now also says that today two PRs were merged — 100% of the usual
day — and that the agents have burned $38, a bit above normal. Nothing has to be opened or
clicked; the answer to "was this time worth it?" sits beside the question of how much time it was.

Later, tasks closed in Linear could join the same row. That is a stated future direction, not part
of this design.

## How far this design goes

In: PRs opened and merged today (GitHub only), API-equivalent cost of Claude Code and Codex today,
and each against a 14-day norm. Out: lines of code, Linear, renaming the app — Elapse no longer
only tracks time, and the name may have to follow, but that is a separate question.

## Off until asked for

Each source is switched on separately — GitHub, Claude Code, Codex — and all are off by default.
Someone who never opens that part of Settings gets the Elapse that exists today, unchanged. Switching
GitHub on checks that the `gh` command-line tool is installed and logged in, and points to where
to get it if not; Elapse never asks for a GitHub password or token of its own.

## What this does to Elapse's principles

Elapse has promised no network code, no reading of anything beyond its own state, and no interest
in *what* the user works on. This feature breaks the first two on purpose: GitHub is reached over
the network, and agent cost comes from the agents' own local transcript files, which contain
whole conversations. Both happen only for the sources the user switched on. Where the data comes
from and how little of it Elapse keeps is therefore part of the design, not an implementation detail.

## Where the numbers come from

Every serious agent-usage counter — ccusage, CodexBar, ClaudeBar — reads the agents' local
transcripts and prices the tokens itself; the official routes either cover one session at a time,
need setup in every terminal, or don't exist for individual accounts. Elapse does the same, with
its own parser rather than [running ccusage](DECISIONS.md#d8). The price of that choice is that
the typical failure is quiet: when the transcript format shifts, nothing errors — the dollar
figure is simply too low, and only Elapse is in a position to notice.

Prices come from the public LiteLLM price list, fetched by Elapse itself, with a copy built into
the app for when the fetch fails — the app may be published and won't be rebuilt every time a model
ships. Usage of a model found in neither is shown as unpriced, never as free.

That is also how Elapse admits a quiet failure instead of hiding it. Whenever part of the day's
agent usage could not be priced — or could not be read at all, which is what a format change
looks like from the inside — the amount is shown as incomplete, `$38+`, rather than as a
confident `$38` on a day that really cost $50.

PR counts come from GitHub's search, one request for all of them, borrowing the token of the
`gh` command-line tool that is already logged in. The quiet failure exists here too: an
organisation that doesn't let the token in shows up as fewer PRs, not as an error.

## When the numbers are shown

The output travels with the pill. It appears when the pill appears — after the 45-minute
threshold, or on demand from the menu bar — and stays through a break, so the pill doesn't shrink
the moment the user steps away. There is no separate rule for when output is visible: a day of
short sessions simply doesn't show it unless asked, the same as the timer.

## What "a usual day" means

Every number carries a percentage of the median of the last 14 days *on which the user worked* —
the days Elapse's own log has work on. Fourteen calendar days would fail the obvious case: back
from a week off, nine of them are empty, the median is zero and the first PR reads as infinite
percent. Weekends would drag every norm down the same way. Switching a source on fills in those
14 days from GitHub and the transcripts at once, so the percentages are there from the first
minute.

## Open right now

