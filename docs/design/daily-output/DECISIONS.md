# Decisions — daily output

## D1

The purpose is motivation: a glance-sized answer to "was today's screen time productive", shown
against the user's own norm. Not measurement, not a report. Source: user, 2026-10-06 ("vanity
metrics, ale … poczucie, że ten czas … jest produktywny").

## D2

Metrics in scope: PRs opened today, PRs merged today, API-equivalent USD cost of Claude Code and
Codex today. Source: user, 2026-10-06.

Rejected: lines of code — user judged it a poor indicator. The `design.pen` mockups (frame
`c79xO`, all directions A–E) still show `+1 284 / −312`; they predate this decision.
Deferred: Linear tasks opened/closed — named by the user as a future direction, out of this design.

Open: "PRs merged" — my PRs merged by anyone, or PRs I merged? Not yet asked.

## D3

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

The 14 days are the last 14 days *on which the user worked*, per Elapse's own event log (same
≥ 60 s rule as History's month summary), excluding today. Source: user, 2026-10-06, accepting my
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

Elapse's privacy/locality principles (README "Dane i prywatność": zero network code, nothing read
outside its own state) are deliberately broken by this feature: network access to GitHub and
reading agent usage from outside the app. Accepted implicitly by the user choosing GitHub as the
source (D3) and asking how agent counters read local files or APIs. The README of the app will
have to be rewritten when this ships.

Resolved by [D14](#d14): every integration is opt-in.

> **Checked 2026-10-06, codebase:** no `URLSession`, `URLRequest` or `Process` anywhere in
> `Sources/`. App is not sandboxed and has no hardened runtime (`project.yml:42-43`,
> `ENABLE_APP_SANDBOX: NO`), so reading `~/.claude`/`~/.codex` and spawning `gh` need no entitlements.
>
> **Checked 2026-10-06, codebase:** `README.md` "Dane i prywatność" — "Zero chmury, zero backendu,
> zero kont, zero kodu sieciowego w binarce"; `docs/spec.md:91-92` — "Bez konta, chmury i backendu."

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

The day's output is visible whenever the pill shows the work state (PRACA) — from the moment it
appears, alongside session and today's time, not only at a break. Source: user, 2026-10-06
("od razu kiedy pokazuje się apla PRACA").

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
