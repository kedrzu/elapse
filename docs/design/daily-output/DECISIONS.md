# Decisions — daily output

## D1

The purpose is motivation: a glance-sized answer to "was today's screen time productive", shown
against the user's own norm. Not measurement, not a report. Source: user, 2026-10-06 ("vanity
metrics, but … the feeling that this time … is productive").

## D2

Metrics in scope: PRs opened today, PRs merged today, API-equivalent USD cost of Claude Code and
Codex today. Source: user, 2026-10-06.

Rejected 2026-10-06, **reopened 2026-10-12 by [D18](#d18)**: lines of code — user judged it a
poor indicator. The `design.pen` mockups (frame
`c79xO`, all directions A–E) still show `+1 284 / −312`; they predate this decision.
Deferred: Linear tasks opened/closed — named by the user as a future direction, out of this design.

Open: "PRs merged" — my PRs merged by anyone, or PRs I merged? Not yet asked.

## D3

**Under question since 2026-10-12 — see [D19](#d19)**: commits can't be counted from GitHub.

GitHub is the only source for anything git-related. Source: user, 2026-10-06.

Rejected: counting commits in local repositories. Raised by me, 2026-10-06: agents work in Paseo
worktrees (`~/.paseo/worktrees`), commits are authored under the user's identity, and a squash
merge on GitHub produces a second commit with a different SHA for the same work — deduplication
by SHA cannot catch it. Also requires discovering which repos count.

## D4

Agent cost is shown in dollars at API prices, regardless of the user being on a subscription — a
conversion of tokens to dollars, not money actually paid. Source: user, 2026-10-06.

Rejected: raw token counts — "too abstract" (user). Also, observed in this session's transcript,
2026-10-06: one assistant turn was 383 output tokens against ~37k input/cache tokens, so a token
total is dominated by cache reads and means little.

## D5

Each metric is shown as a percentage of the user's 14-day norm (median of the last 14 days), as in
`design.pen` directions D and E. Source: mockups + user ("100% mojej 14-dniowej normy").

The 14 days are the last 14 days *on which the user worked*, per Elapse's own event log, excluding
today. **Amended 2026-10-12 by [D27](#d27) b:** a day counts as worked when its total work reached
the HUD threshold (45 min default) — not History's ≥ 60 s rule, which let 2-minute weekend checks
drag the median to 0. Source: user, 2026-10-06, accepting my
proposal ("norma - 14 dni" in answer to that question).

Rejected: 14 calendar days — after a week off, 9 zero days make the median 0 and any PR "∞%";
weekends drag it down. No history at all is not a real case: enabling a source backfills 14 days
([D10](#d10)). Still open: what is shown if the median is 0 anyway (e.g. a user who rarely opens PRs).

> **Checked 2026-10-06, codebase:** History's month summary already averages only over days with
> ≥ 60 s of work (`Sources/Elapse/UI/History/HistoryModel.swift:120-124`); no medians exist yet.
> Days are keyed by `DayBoundary.dayKey()` with the 4:00 start (`Core/DayBoundary.swift:39-44`).

## D6

Renaming the app is out of scope. Source: user, 2026-10-06.

## D7

Elapse's privacy/locality principles (README "Data and privacy": zero network code, nothing read
outside its own state) are deliberately broken by this feature: network access to GitHub and
reading agent usage from outside the app. Accepted implicitly by the user choosing GitHub as the
source (D3) and asking how agent counters read local files or APIs. The README of the app will
have to be rewritten when this ships.

Resolved by [D14](#d14): every integration is opt-in.

> **Checked 2026-10-06, codebase:** no `URLSession`, `URLRequest` or `Process` anywhere in
> `Sources/`. App is not sandboxed and has no hardened runtime (`project.yml:42-43`,
> `ENABLE_APP_SANDBOX: NO`), so reading `~/.claude`/`~/.codex` and spawning `gh` need no entitlements.
>
> **Checked 2026-10-06, codebase:** `README.md` "Data and privacy" — "No cloud, no backend,
> no accounts, no networking code in the binary"; `docs/spec.md` §5 — "No account, cloud or backend."

## D8

Elapse reads Claude Code transcripts and Codex rollouts itself, in Swift, with its own dedup
rules and its own price table. Source: user, 2026-10-06 (chose this when offered the two options,
no reason given).

Rejected: running `ccusage` as a subprocess and reading its JSON — would hand format changes and
pricing to a maintained project with many users, at the cost of an external install and an
unmeasured full-scan time over 1.5 GB of transcripts. Not measured before the decision.

Rejected for any source: Claude statusline JSON (per session only), OTel (needs env var in every
session, forward-only), Admin API (not for individual accounts), OAuth usage endpoint (quota %,
not dollars), Codex SQLite (no per-model split). Evidence under "Claude Code cost" and "Codex
cost" below.

Consequence: the main failure mode — a format change producing a silent undercount — is now
Elapse's own to detect.

## D9

GitHub counts come from one GraphQL request with aliased `search … { issueCount }` queries,
authenticated with the token of the already-logged-in `gh` CLI. Proposed by me 2026-10-06 after
research; user has not objected, not explicitly confirmed. Evidence under "GitHub" below.

Proposed, not confirmed: "merged" means *my PRs merged by anyone* — GitHub search has no
`merged-by` qualifier, so "PRs I merged" is not a search query.

## D10

**Superseded 2026-10-12 by [D26](#d26)**: the user wants raw observations logged,
from which totals are derived.

Proposed, not confirmed (2026-10-06): Elapse stores its own per-day totals for every metric and
computes the norm from them, rather than rescanning sources. Reasons: Claude Code deletes
transcripts after 30 days by default; GitHub search silently drops what a token can't see, so a
re-query could rewrite history. On first run, the last 14 days are backfilled from the sources
(GitHub search and transcripts both reach that far), so percentages exist from day one.

## D11

Prices are fetched at runtime from LiteLLM's `model_prices_and_context_window.json`, with a price
table bundled in the app as the fallback when the fetch fails. An entry whose model is in neither
is *unpriced*, never $0. Source: user, 2026-10-06 — the app will not be rebuilt daily, and may be
published, so it must update prices on its own.

Supersedes my 2026-10-06 recommendation of a bundled table only, whose premise ("rebuilt nearly
daily") the user rejected. Consequence: Elapse itself now contains network code (see [D7](#d7)).

> **Checked 2026-10-06:** `https://raw.githubusercontent.com/BerriAI/litellm/main/model_prices_and_context_window.json`
> returns 200, ~3 MB. It has bare keys for every model found in this machine's transcripts since
> 2026-09-22: `claude-opus-5-5`, `claude-opus-5`, `claude-sonnet-5`, `claude-sonnet-5-5`,
> `claude-fable-5-1`, `claude-haiku-4-5-20251001`, `gpt-5.1-codex-mini`, `gpt-5.3-codex`,
> `gpt-5.6-sol`, `gpt-5.6-terra`. Fields: `input_cost_per_token`, `output_cost_per_token`,
> `cache_read_input_token_cost`, `cache_creation_input_token_cost` and `…_above_1hr`; OpenAI
> entries add `…_above_272k_tokens` and `…_priority` variants. models.dev
> (`https://models.dev/api.json`) also lists `gpt-5.6-sol`/`-terra`/`-luna` — a possible second
> source, not evaluated. Transcripts also contain `"model":"<synthetic>"` (7 hits) — must be ignored,
> not reported as unpriced.

## D12

Elapse may be published, outside the Mac App Store (direct distribution). Source: user,
2026-10-06. No sandbox constraint follows. Superseded framing: this was raised as an open
question the same day (text kept below for the reasoning).

Raised 2026-10-06: the user may publish Elapse. Until now the design (and Elapse itself)
assumed a single user who builds from source. Publishing would put in question: borrowing `gh`'s
token ([D9](#d9)) — other users may not have `gh`; and, if the channel is the Mac App Store,
everything that reads `~/.claude`/`~/.codex` or spawns a process, because the App Store requires
the app sandbox. Not yet asked: which channel, and whether publishing is in scope of this design.

> **Checked 2026-10-06:** [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/)
> 2.4.5(i): Mac App Store apps "must be appropriately sandboxed". A sandboxed app cannot read
> `~/.claude`/`~/.codex` without the user granting the folder (my understanding, not checked), and
> borrowing `gh`'s token by running `gh` is doubtful under sandbox (not checked). Direct
> distribution (Developer ID + notarization) has no sandbox requirement — not checked either.

## D13

The GitHub integration requires the `gh` CLI, installed and logged in. Enabling it walks the user
through a check: is `gh` installed (if not, link to its install page), is it logged in. Source:
user, 2026-10-06. Settles the auth half of [D9](#d9).

Rejected: own OAuth App with device flow, pasted PAT — each org would have to approve the app /
fine-grained tokens expire in 30 days and cover one owner (evidence under "GitHub" below).

Not yet designed: how Elapse finds `gh` when launched from Finder or as a login item (GUI apps
don't inherit the shell's `PATH`; Homebrew puts it in `/opt/homebrew/bin` on this machine), and
what is shown when `gh` later logs out.

## D14

Each integration — GitHub, Claude Code, Codex — is opt-in and enabled separately; all are off by
default. With all off, Elapse is exactly what it is today. Source: user, 2026-10-06.

## D15

The day's output is visible whenever the pill shows the work state (WORK) — from the moment it
appears, alongside session and today's time, not only at a break. Source: user, 2026-10-06
("right away, when the WORK patch shows").

Rejected: output only in the break state (my recommendation) — would keep the working pill as it
is today and avoid a number changing mid-work.

Output follows the pill: no visibility rule of its own. Short sessions that never cross the HUD
threshold (45 min default) don't show it; the existing peek (menu bar click) does. Output stays
visible in the break state too, so the pill doesn't narrow as the user steps away. Source: user,
2026-10-06, both as I proposed.

Rejected: a separate visibility threshold for output — a second rule to learn.

## D16

When any of the day's agent usage could not be priced (model in neither the fetched nor the
bundled price list) or could not be read (an assistant entry with no usage Elapse understands),
the dollar figure is shown as incomplete — e.g. `$38+` — never as if complete. Source: user,
2026-10-06, accepting my proposal. Mirrors ccusage's `unpricedModels`.

## D17

Scope narrowed (2026-10-12, user): build only the git/GitHub output for now. Agent cost
(Claude Code, Codex) is deferred, not rejected — [D4](#d4), [D8](#d8), [D11](#d11), [D16](#d16)
stay as the design for it when it returns.

## D18

Metrics in the git output, per the user's chosen direction (`design.pen` frames `sR8CV` "Wariant
G6" and `k1ZCd` "Wariant G7", 2026-10-12): **commits today**, **PRs opened today**, **PRs merged
today**, each with % of norm; plus **lines of code** (`+added / −deleted`, with its own %) as a
user-selectable option — G6 is without lines, G7 with. Source: user, 2026-10-12. Commits are new
to this design; lines reopen their rejection in [D2](#d2).

The mockups: a separate glass capsule next to the unchanged time pill; inside, a grid of squares
(one per event, coloured by kind: commit / PR opened / merge; outlined empty squares for what is
still missing to the norm; a highlighted square per event above the norm), a legend with count and
%, and in G7 a `CODE` column with lines. Caption counts "19 events, 1 above the norm".

## D19

**Resolved 2026-10-12: commits are dropped as a metric** (user: agents produce many commits, the
count is "straszny szum", disproportionate to what actually happens, a technical parameter rather
than progress). The source question below is therefore moot; [D3](#d3) (GitHub only) stands.
Supersedes the commits part of [D18](#d18).

Raised 2026-10-12: where commits (and commit-based lines) come from. GitHub cannot count
them usefully — evidence below. Options put to the user: commits and lines from local git, PRs
from GitHub (my recommendation); or drop commits and take lines from the PRs on GitHub.

> **Checked 2026-10-12, live on the user's account, at ~midday:** local git across `~/Dev/*`
> (`git log --all --since=04:00 --author=…`) — **105** commits today, of which 103 already pushed,
> on feature branches; 0 on `origin/main` in `sigma`/`nzyme`. GitHub: commit search
> (`search/commits?q=author:kedrzu committer-date:>=…`) — **4**; `contributionsCollection
> .totalCommitContributions` — **2** (plus `restrictedContributionsCount` 19). Both only see the
> default branch. Same moment: 18 PRs opened, 4 merged (search).

> **Checked 2026-10-12:** Events API is unusable as a fallback. `PushEvent` payload now lists only
> `repository_id`, `push_id`, `ref`, `head`, `before` — no commit list or count
> ([event types](https://docs.github.com/en/rest/using-the-rest-api/github-event-types)); confirmed
> live (keys `before, head, push_id, ref, repository_id`). "The timeline will include up to 300
> events", "Only events created within the past 30 days", "event latency can be anywhere from 30s
> to 6h" ([events](https://docs.github.com/en/rest/activity/events)). The user had 86 events by
> midday (46 of them review comments), so 300 is ~3 days.

> **Checked 2026-10-12, local repos:** GitHub's squash merges are recognisable — committer
> `GitHub <noreply@github.com>`, one parent — on every recent `origin/main` commit in `sigma`,
> `nzyme`, `skills`. Skipping commits with that committer removes the squash duplicate that made me
> reject local git in [D3](#d3). The user commits under two emails (`kedrzu@healed.care`,
> `kedrzu@gmail.com`); `github-actions[bot]` also authors commits on main.

## D20

**Rejected 2026-10-12 by the user** — superseded by [D22](#d22). User: parsing branch names by a
convention that happens to hold in one repository is not acceptable.

Proposed 2026-10-12: the counted thing is not a PR but a **work item** — PRs
grouped by the issue key in their branch name or title (`[A-Z]+-\d+`, e.g. `HLD-605`); a PR with no
key is a work item on its own. Reason: PRs show the same inflation as commits one level up,
because the user's tooling opens stacked PRs.

> **Checked 2026-10-12, live:** 18 PRs opened today by midday = 9 work items by the key rule:
> `HLD-606` is 5 PRs (`healed#472` on `main` + `#480`, `#482`, `#483`, `#484` stacked on its
> `--s2…--s4` branches), `HLD-605` is 6 PRs (`#471` + `#474`, `#476`–`#479`), plus `skills#19`–`#22`,
> `nzyme#214`, `#215`, `neolithic#3` with no key. GraphQL search nodes carry `baseRefName`,
> `headRefName`, `title`, `additions`, `deletions`, `changedFiles`.

Rejected: grouping by stack — a PR whose base branch is another PR's head belongs to it. Breaks
on the first merge: "GitHub automatically updates any such pull requests, changing their base
branch to the merged pull request's base branch"
([merging a PR](https://docs.github.com/en/pull-requests/collaborating-with-pull-requests/incorporating-changes-from-a-pull-request/merging-a-pull-request),
checked 2026-10-12) — once `#472` merges and its branch is deleted, `#480` sits on `main` and
would look like a separate item.

Note: an issue key is what a future Linear integration would count as a task, so the unit
survives that extension.

## D21

Accuracy principle: the output is a best-effort picture of today's progress, for motivation — not
an exact record for accounting. Numbers may be approximate and need not stay consistent over time
(a past day may read slightly differently later). Source: user, 2026-10-12. Use this to settle
edge cases: prefer the simpler rule that is usually right over a precise rule that needs special
cases.

## D22

PRs are shown twice: as the **total number of PRs** and as the **number of stacks** (distinct
pieces of work). Source: user, 2026-10-12 ("both … how many pull requests there were in total, and
… how many stacks there were … best effort").

Stack rule, proposed by me 2026-10-12 — no branch-name parsing: a PR whose base is the repo's
default branch starts its own stack; a PR whose base is any other branch belongs to the stack of
whatever sits on that branch (followed through the PRs fetched; if the branch has no known PR, the
branch itself identifies the stack). Where GitHub has retargeted a PR's base after a merge, its
previous base is recovered from the PR's `BaseRefChangedEvent`. Resolved by [D24](#d24): the % sits on
stacks; merged PRs/stacks are no longer shown.

> **Checked 2026-10-12, live:** today's 18 opened PRs → 9 stacks by this rule (same grouping as
> listed under [D20](#d20)). In `healedcare/healed`, of 56 PRs merged 2026-09-28..10-11, stacks
> were mostly merged in one go with upper PRs merged into their parent branch, so the base chain
> survives the merge (e.g. `#380` → `main` with `#394`, `#396`, `#397`, `#398` into the stack's
> branches, all at 10-05 17:12). One retargeted case found (`#417`, now on `main`, head `…--s3`);
> `timelineItems(itemTypes: [BASE_REF_CHANGED_EVENT]) { previousRefName currentRefName }` returned
> its earlier base. Query cost 1 point.

## D23

Raised by the user 2026-10-12: count commits on the default branches of the user's repositories.
Feasible from GitHub (commit search covers exactly the default branch), so it does not reopen
[D3](#d3) or [D19](#d19). Resolved by [D24](#d24).

> **Checked 2026-10-12, live:** REST `search/commits?q=author:kedrzu committer-date:2026-09-28..2026-10-11`
> → `total_count` 146 across healedcare/healed (private org repo included), nzyme, skills,
> obisidian, elapse, umbra, cook-app, githq, 12-krokow, neolithic. GraphQL `search` has no commit
> type, so this is one REST call per count (search limit: 30 requests/min).

> **Checked 2026-10-12, live + local:** in a squash-merge workflow, commits on `main` ≈ work that
> landed. `healedcare/healed`: 47 commits by the user on `origin/main` (local git) vs 45 PRs merged
> into `main` (search), same two weeks. Stacked PRs merge into their parent branch and only the
> root lands on `main`, so a stack becomes one commit there.

> **Checked 2026-10-12:** two kinds of repo behave differently. `kedrzu/elapse` is committed
> straight to `main` (7 commits, 0 PRs in the period) — PR metrics miss it entirely, commit
> counts see it. `kedrzu/obisidian` has 26 commits in the period, all "vault backup: <timestamp>"
> (an Obsidian auto-backup authored as the user) — pure noise.

## D24

The GitHub output shows, accepted by the user 2026-10-12 ("Ok" to my proposed layout):

- **Opened today** — PRs and stacks ([D22](#d22)), e.g. "18 PR · 9 stacks"; % of norm on
  stacks only (PR count rises with how finely an agent slices the work — the commit noise again).
- **Landed today** — the user's commits on the default branches of their repositories
  ([D23](#d23)), with % of norm. Replaces "merged PRs/stacks": in squash-merge repos it is the
  same fact seen from the branch, and it also sees repos committed straight to `main`.
- **Lines of code** (user option, off/on — G6 vs G7) — `+added / −deleted` of those landed commits.
- **Excluded repositories** — a list in Settings; their commits and PRs don't count (case:
  `kedrzu/obisidian` auto-backups). Filtering by commit message rejected — same convention-guessing
  the user rejected in [D20](#d20).

> **Checked 2026-10-12, live, the user's last 10 weekdays (4:00–4:00 local, obisidian excluded;
> stacks approximated as PRs based on `main`/`master`):**
> landed 13, 3, 0, 2, 4, 35, 22, 8, 6, 25 → median 7; PRs opened 13, 2, 0, 2, 8, 29, 23, 4, 8, 17;
> stacks 13, 1, 0, 2, 7, 27, 15, 4, 7, 13 → median 7. Range is wide (0–35), so % of norm will
> routinely read from 0% to 500%.

Rejected: showing merged PRs and merged stacks as their own numbers — duplicates "landed".
Accepted limitation (per [D21](#d21)): a repo merged with plain merge commits brings every agent
commit onto `main` and inflates "landed"; remedy is excluding it.

## D25

Visual direction for the GitHub capsule: `design.pen` frame `jfdpL` ("Round 7 · the day's output ·
squares first"), accepted by the user 2026-10-12 as the way to go. One square per thing from
today, two kinds: purple = landed on main ("done"), green = stack opened today ("started");
outlined squares in the kind's colour = the way to the norm; squares above the norm in a lighter
shade; legend = number, icon, % of norm, no words; PRs as a grey scale next to stacks
("9 stacks in 18 PRs"); lines of code optional as two numbers on the right; data age shown as
"3 h" when GitHub is unreachable. Two grid variants were drawn (A: a band per kind; B: one 4 × n
grid). **Variant A chosen by the user, 2026-10-13**: each kind has its own band of two rows, level
with its number in the legend; squares fill column by column (top, bottom, next column), filled
first, then outlined up to the norm; the capsule grows to the right as columns are added (35 landed
= 18 columns). At zero the legend shows the number without a %. When data is stale the squares and
numbers go grey and a crossed-out cloud with the age ("3 h") closes the capsule.

Review 2026-10-12: I raised that the capsule grows wider as squares are added, as a clash with the
HUD's fixed-width rule. **Withdrawn** — user: the pill already changes width (minutes → `1:04:37`
after an hour), and its placement already re-anchors to the screen edge; the fixed-slot rule only
stops jitter while digits roll within one shape. Growing by squares is the same case. Not shown in the mockup: break state, peek, no-norm, just
switched on, new day at 4:00.

## D26

Proposed 2026-10-12 after the user's request ("record … all the information possible …
so that … it can be reconstructed from history"): Elapse keeps a **log of what it observes on GitHub**,
from which every displayed number is derived — not the numbers themselves. Requested so that a
later change of what is shown (e.g. "how many things did I push forward today", which the user
may never display) can be recomputed from history.

Shape (proposed): a separate per-day JSONL next to the session log, written only when something
changed since the last poll —
- *PR observed*: repo, number, state, base and head branch, head SHA, commit count, additions,
  deletions, created/merged/closed time;
- *commit landed*: repo, SHA, time on the default branch, additions, deletions.
A change of a PR's head SHA between two polls is what "this PR moved today" means — not GitHub's
commit dates, which a rebase rewrites.

Why log rather than re-ask GitHub later: GitHub keeps PRs and main-branch history, but overwrites
how they got there — a force-push drops earlier commits from a PR's commit list, a rebase gives
commits new dates, a merge retargets bases. "Which PRs were pushed to on 12 October" cannot be
reliably rebuilt afterwards; observed on the day, it can.

Settled 2026-10-12 (user): **identifiers only** — no titles. Not for privacy (keeping one's own
data locally is fine, plain text is fine) but because a title can change and nothing derived
from it is needed. Kept: repository, PR number, commit SHAs, and branch names only because the stack
rule needs them ([D22](#d22)); identifiers are also what deduplicates repeated fetches of the same
PR. Proposed by me, same day, following that reasoning: identify repositories by GitHub's numeric
id alongside the name, because repositories get renamed and transferred.

## D27

Failure sweep, 2026-10-12 — blind subagent given the model without rationale, 15 cases.

Resolved by three rules, made explicit here as part of [D26](#d26) (proposed by me, follow from
"numbers are derived from the log"):
1. Every logged fact is attributed to the day of **GitHub's timestamp** (created / merged /
   committed on the default branch), via the existing `DayBoundary.dayKey` (4:00, DST-aware) — not
   to when Elapse saw it. Covers: index lag, overnight work seen in the morning, a poll straddling
   04:00, DST.
2. Log entries are **idempotent by identifier** — a PR by repo id + number, a landed commit by SHA
   (SHA alone, so a fork carrying the same commit counts once). Covers: restart mid-poll, backfill
   racing the live poll, the same commit found by two routes.
3. Numbers are derived **at display time with the current settings** (exclusions included), over
   today and all 14 norm days alike. Covers: excluding a repo mid-day leaves today and the norm
   consistent.

Holds or accepted under [D21](#d21) (best effort): stack reshaping during a merge; "moved forward"
collapsing several overnight pushes into one; partial results from an org without SSO
authorisation; the 2-minute-old "just switched on" state.

Credible failures — dispositions decided by the user 2026-10-12, all as proposed:
- **a. Off for a week, then on** — FIX NOW. — worked days with no observations would enter the norm as zero.
  Proposed fix: the backfill run at switch-on fills *every* worked day in the 14-day window that
  has no observations, not only the first time.
- **b. Short days drag the norm** — FIX NOW (amends [D5](#d5)). — a 2-minute weekend check passes the ≥ 60 s "worked day" bar;
  enough of them push the median to 0. Proposed: a day counts for the norm only if its work
  reached the HUD threshold (45 min default) — a day long enough that Elapse would have shown itself.
- **c. Excluded repo renamed or transferred** — FIX NOW. — exclusion by name stops matching. Fix: exclusions
  store the repo's numeric id (consistent with [D26](#d26)). Proposed: fix now.
- **d. `gh` switched to another account** — DEFERRED. — polls keep succeeding with another identity's work.
  Single-account user; cheap later fix is to log the GitHub user id.
- **e. Amend + force-push on a directly-committed `main`** — ACCEPTED. — the first SHA stays counted as landed.
  Proposed: accept.
- **f. Agent closes a PR and reopens the same branch as a new PR** — ACCEPTED. — counts as two. Proposed: accept.

## D28

After a day of use (2026-10-13) the user read "landed" as merged PRs and found the norm
implausible: 3 landed = 21% of a 14.5 median. The derivation was correct; the metric counted
what [D24](#d24) says — commits on default branches — and those include work pushed straight to
`main`, where every agent commit counts once. Decision (user): keep commits on default branches,
with the auto-backup repo excluded; that brought the number to a level they accepted.

Offered and not taken: counting PRs merged into the default branch instead (a merged stack once,
since upper PRs merge into their parent branch) — median 5.5, today 55%. Would have dropped repos
committed to directly. Revisit if direct-to-main commits keep inflating the norm.

> **Checked 2026-10-13, the user's log, 14 worked days 2026-09-22..10-12:** landed per day
> 28, 11, 23, 17, 7, 4, 5, 39, 23, 12, 7, 28, 2, 24 (median 14.5); without `kedrzu/obisidian`
> median 10.5; PRs merged into the default branch 5, 2, 6, 10, 1, 1, 3, 23, 13, 5, 6, 13, 1, 13
> (median 5.5). Direct-to-main sources: `obisidian` 1–13/day (backups), `skills` 4–6/day,
> also `elapse`, `umbra`, `cook-app`.

---

# Findings

Research results. "Claude Code cost", "Codex cost" and "Prices" support [D8](#d8); "GitHub"
supports [D9](#d9).

## Codex cost

> **Checked 2026-10-06:** ccusage moved to `github.com/ccusage/ccusage`; the separate
> `@ccusage/codex` package no longer exists — Codex is a Rust adapter in the main tool.
> All of ccusage, CodexBar and tokscale read only JSONL rollouts in `~/.codex/sessions/**` and
> `~/.codex/archived_sessions/` (honouring `CODEX_HOME`); none reads Codex's SQLite.
> [ccusage codex adapter](https://github.com/ccusage/ccusage/blob/main/rust/adapters/codex/src/README.md):
> "`payload.info.total_token_usage` is cumulative. `payload.info.last_token_usage` is the current turn delta."

> **Checked 2026-10-06:** counting rules used by ccusage
> ([parser.rs](https://github.com/ccusage/ccusage/blob/main/rust/adapters/codex/src/parser.rs)):
> skip a `token_count` whose cumulative total did not change; otherwise take `last_token_usage`
> (or the difference of consecutive totals). Subagent/fork rollouts replay the parent's history —
> only usage after the child's `task_started` counts. Model comes from the latest `turn_context`.
> Non-cached input = `input − cached − cache_write`. `reasoning_output_tokens` is a subset of
> `output_tokens`, not billed again. Priority ("Fast") tier is 2× — read from
> `thread_settings_applied` events ([docs](https://github.com/ccusage/ccusage/blob/main/docs/guide/codex/index.md)).

> **Checked 2026-10-06:** the rollout format is defined only in code — `TokenUsage`,
> `TokenUsageInfo`, `TokenCountEvent`, `TurnContextItem.model` in
> [codex-rs/protocol/src/protocol.rs](https://github.com/openai/codex/blob/main/codex-rs/protocol/src/protocol.rs).
> No stability promise; ccusage calls Codex support "experimental while the Codex CLI log format
> continues to evolve". It has already changed (`cache_write_input_tokens` added, subagent replay,
> `thread_settings_applied`).

> **Checked 2026-10-06:** no official dollar export from Codex. OTel (`[otel]`, opt-in) exports
> tokens by type, not dollars ([config-advanced](https://learn.chatgpt.com/docs/config-file/config-advanced)).
> `/status` and `/usage` are interactive slash commands only. `state_*.sqlite` `threads.tokens_used`
> is one integer per thread with no model or input/output split — unusable for dollars
> ([0001_threads.sql](https://github.com/openai/codex/blob/main/codex-rs/state/migrations/0001_threads.sql);
> later migrations not read).

## Prices

> **Checked 2026-10-06:** every tool treats an unknown model as *unpriced*, never guessed.
> ccusage embeds LiteLLM + models.dev snapshots (refreshed hourly in its CI), fetches LiteLLM's
> `model_prices_and_context_window.json` at runtime and falls back to the embedded copy
> ([pricing.rs](https://github.com/ccusage/ccusage/blob/main/rust/crates/ccusage-core/src/pricing.rs)).
> tokscale: LiteLLM with 1 h disk cache → OpenRouter → models.dev → hardcoded
> ([README](https://github.com/junhoyeo/tokscale/blob/main/README.md)). CodexBar: models.dev with 24 h
> cache + bundled rates, no LiteLLM ([model-pricing.md](https://github.com/steipete/CodexBar/blob/main/docs/model-pricing.md)).

## Claude Code cost

> **Checked 2026-10-06:** ccusage, CodexBar (cost part) and tddworks/ClaudeBar all scan
> `~/.claude/projects/**/*.jsonl` (ccusage also `~/.config/claude/projects/`, `CLAUDE_CONFIG_DIR`
> comma-separated, nested `subagents/`) and price locally
> ([ccusage claude adapter](https://github.com/ccusage/ccusage/blob/main/rust/adapters/claude/src/README.md),
> [CodexBar claude.md](https://github.com/steipete/CodexBar/blob/main/docs/claude.md),
> [ClaudeBar](https://github.com/tddworks/ClaudeBar)). `costUSD` is no longer written (removed in
> Claude Code 1.0.9, [ccusage#4](https://github.com/ccusage/ccusage/issues/4)) — cost must be computed.

> **Checked 2026-10-06:** dedup rules in ccusage
> ([lib.rs](https://github.com/ccusage/ccusage/blob/main/rust/adapters/claude/src/lib.rs)):
> key `message.id` + `requestId` across all sessions ("Claude Code can copy one response into
> multiple session transcripts"); without `requestId`, message id + session + timestamp; streaming
> repeats of one message id keep the larger total; sidechain replay copies (`/btw`) dropped when a
> parent copy exists. 5-minute and 1-hour cache writes priced separately.

> **Checked 2026-10-06:** format breakages on record, all *silent undercounts*:
> `iterations[].model: null` for Fable 5.1 since 2026-09-12 dropped those entries
> ([ccusage#1710](https://github.com/ccusage/ccusage/issues/1710)); `fallback_message` iterations
> uncounted ([#1552](https://github.com/ccusage/ccusage/issues/1552)); same message id on several
> lines double-counted ([#389](https://github.com/ccusage/ccusage/issues/389)). No published schema;
> hooks docs call the transcript "written asynchronously and may lag".

> **Checked 2026-10-06:** official alternatives and why they don't fit —
> statusline JSON has `cost.total_cost_usd` per *session*, resets on `/clear`, only while a session
> runs ([statusline](https://code.claude.com/docs/en/statusline));
> OTel `claude_code.cost.usage` (USD) needs `CLAUDE_CODE_ENABLE_TELEMETRY=1` in every session's
> environment plus a running listener (OTLP / Prometheus `localhost:9464`), forward-only, no file
> exporter ([monitoring-usage](https://code.claude.com/docs/en/monitoring-usage));
> Admin Usage & Cost API: "The Admin API is unavailable for individual accounts"
> ([usage-cost-api](https://platform.claude.com/docs/en/manage-claude/usage-cost-api));
> OAuth usage endpoint used by CodexBar gives quota percentages, not dollars.

> **Checked 2026-10-06:** transcripts are deleted after `cleanupPeriodDays`, "The default is 30
> days and the minimum is 1" ([claude-directory](https://code.claude.com/docs/en/claude-directory)).

> **Checked 2026-10-06, this machine:** `~/.claude/projects` is 1.5 GB; 96 transcript files
> (64 MB) were written since 04:00 today. `ccusage` is not installed; `bunx` and `npx` are.

## GitHub

> **Checked 2026-10-06, live on the user's account** via `gh api graphql`: one request with three
> aliased `search(type: ISSUE, first: 0) { issueCount }` returned today-opened = 11,
> today-merged (`author:@me is:merged merged:>=2026-10-06T04:00:00+02:00`) = 11, opened in the
> 14 days before today = 81; `rateLimit.cost` = 1 of 5,000/h. Time-of-day with `+02:00` offset is
> accepted (sent in a JSON body, so no URL-encoding issue). `gh` token scopes: `repo`, `read:org`,
> `gist`, `workflow`. User belongs to 9 orgs.

> **Checked 2026-10-06:** there is no `merged-by` search qualifier; `author:` and `reviewed-by:`
> exist ([searching issues and PRs](https://docs.github.com/en/search-github/searching-on-github/searching-issues-and-pull-requests)).
> So "PRs I merged" is not a search query; "my PRs merged by anyone" is.

> **Checked 2026-10-06:** search hides what the token can't see *without an error* — "will **not**
> provide an error message listing the resources that were not returned"; orgs with SAML SSO or
> OAuth-app restrictions therefore appear as a lower count
> ([SAML](https://docs.github.com/en/authentication/authenticating-with-saml-single-sign-on/about-authentication-with-saml-single-sign-on),
> [OAuth restrictions](https://docs.github.com/en/organizations/managing-oauth-access-to-your-organizations-data/about-oauth-app-access-restrictions)).
> Index lag is undocumented; a GitHub staff reply says out-of-sync "will often resolve itself
> within 24 hours" ([community#23418](https://github.com/orgs/community/discussions/23418)).

> **Checked 2026-10-06:** auth options — `gh auth token` is documented
> ([manual](https://cli.github.com/manual/gh_auth_token)) and is what PR Menu Bar falls back to
> ([prbar](https://github.com/mean-weasel/prbar)); fine-grained PATs default to 30-day expiry and
> are scoped to one resource owner (one token can't cover 9 orgs); own OAuth App via device flow
> needs no client secret but each org must approve it
> ([authorizing OAuth apps](https://docs.github.com/en/apps/oauth-apps/building-oauth-apps/authorizing-oauth-apps)).
