# Architecture

Elapse is a passive monitor of continuous work at a Mac: Swift 6 (`SWIFT_STRICT_CONCURRENCY: complete`), AppKit and
SwiftUI, XcodeGen, one external dependency (Sparkle, for updates). What the product is: `README.md`; how it works:
`docs/how-it-works.md`; why each design decision was made: `docs/spec.md`; how the repo is built and its tooling:
`ARCHITECTURE.md`. This file holds only what the code does not show.

- **Bun is tooling only:** the `nzyme/` git submodule and `packages/cli` give the `bun pen` commands for
  `design.pen` and `bun nzyme quiet-run`. The app never depends on them.
- **`packages/site`** is the landing page (Nuxt, GitHub Pages), published on merge. Which PR title a change to it
  takes: `docs/releasing.md`.
- **Work inside `nzyme/`** follows `nzyme/CLAUDE.md`. A change there is a pull request to `kedrzu/nzyme`; this repo
  then pins the merged commit.
- **Releases happen on merge:** a PR with a releasable Conventional Commit title becomes a release, which Elapse
  installs on its own during a break. How, and what to do when it fails: `docs/releasing.md`.
- **`bun secrets`** manages the release secrets in Bitwarden: `docs/secrets.md`.
- **Generated, never edit:** `Elapse.xcodeproj` (gitignored, from `project.yml` by `make gen`).

## Elapse runs live here

Michał uses Elapse for real, all day, from `/Applications/Elapse.app`. The app you are editing is counting his real
day right now, and `~/Library/Application Support/Elapse/` is his data. There is no undo — surviving a restart is
exactly what this section is about.

## After a code change, reload the app yourself

After a change in `Sources/` that changes behaviour or looks, don't ask for permission — run:

```bash
make test && make install
```

Never install a build whose tests fail: it is the only copy of Elapse Michał has.

`make install` is safe for the running session by design, not by luck:

- `pkill -x Elapse` sends SIGTERM, and `TerminationSignals` routes it through a normal shutdown:
  `applicationWillTerminate` → `appStopped` in the event log → a synchronous state write.
- That clean marker buys `cleanRestartWindow` (10 min) to restore the session in flight, instead of the
  `recoveryBreak` (5 min) a killed or crashed process gets.
- The Release build is a prerequisite of the target, so it runs **before** `pkill`. Between the kill and `open` only
  `rm -rf` + `cp -R` remain, a few seconds — not the compile time.

The current session's counter, the day's total and the day's longest session survive the restart. The restart itself
is unavoidable — it is a native app, there is no hot reload.

`StateRecovery.restore` keeps the session only with the same boot, a gap under 10 min and idle under 5 min at
launch. So reload while Michał is at the machine — after his own request for a change he usually is.

## When not to restart

Changes to `docs/`, `README.md`, tests, comments and `design.pen` don't touch the running app — leave it alone.

Judge looks with the previews, which render the real views and the real model to PNG and write no state:

```bash
make hud-preview       # the pill in every state   → Tools/out/hud.png
make settings-preview  # the window on Settings    → Tools/out/settings{,-narrow}.png
make history-preview   # the window on History (a made-up September) → Tools/out/history{,-narrow}.png
make menubar-preview   # the menu bar glyph        → Tools/out/menubar.png
```

# Essential commands

Run from the repo root:

- `zsh setup.sh` — full setup: registers the Pen merge driver, in a worktree catches up with `origin/main` and copies
  the local files, checks out the pinned submodule, `bun install`, the Claude Code plugins.
- `make test` — the unit tests (the XCTest host is the app itself — see the pitfalls).
- `make install` — Release → `/Applications/Elapse.app` + restart. **This is how Michał sees changes.** The build
  gets the last tag's version and is replaced by the next release.
- `make run` — Debug + `ELAPSE_FAST=1`. Separate data, factory settings — it will *not* show his session.
- `make gen` — regenerates `Elapse.xcodeproj` from `project.yml`.
- `make uninstall` — removes the app; the login item has to be removed by hand in System Settings.
- `bun run lint:check` — `bun pen check` on `design.pen`. `bun pen diff`, `bun pen render`: the `ui-design` skill.
- `bun run site check` — builds and tests the landing page; `bun run site dev` serves it while you work.
- Design rounds run pen.dev's own CLI (`bunx pen`), which needs `bunx pen login` once per machine.

## Keep command output out of context

Verbose output (build, test, lint logs) is the biggest token cost; a long log gets re-read on every
later turn. Wrap noisy commands in `bun nzyme quiet-run <command>`. It writes the full log to
`.context/cmd-logs/` and prints one line on success, or the error lines plus a tail on failure, with
the exit code passed through. Read a full log selectively (grep, a line range), never whole. Filter
one-off dumps at the source too (`git show --stat`, `--jq`, a path).

## Pitfalls

- **`ELAPSE_FAST=1` is a different app.** It divides the thresholds by 60. `StorageLocation` keeps it in
  `Elapse (fast)` and in a separate preferences domain, so it never touches the real data — but for the same reason it
  starts from zero and never shows the current day. Xcode's "Run" scheme sets `ELAPSE_FAST=1` too: running from
  Xcode is always fast mode.
- **`recoveryBreak` and `cleanRestartWindow` are exempt from the acceleration.** Shortening them with the rest made
  the development loop destroy the state it was meant to exercise.
- **`project.yml` is the source of truth.** `Elapse.xcodeproj` is generated and gitignored — don't edit it; change
  `project.yml` and run `make gen`.
- **A new language in `Localizable.xcstrings` needs an entry in `knownRegions`** in `project.yml`, or Xcode won't
  compile the localisation into the bundle. `LocalizationCatalogueTests` guards it.
- **`AppDelegate` builds no environment under tests** (`XCTestConfigurationFilePath`): the real app hosts the test
  bundle, so otherwise `make test` would let a second instance into the live event log.
- **`DEVELOPER_DIR` is pinned in the `Makefile`** — Xcode lives outside the active developer dir on this machine;
  `xcode-select -s` is not needed.

# Verification and the dev pipeline

- The **`verify`** skill (`.claude/skills/verify/SKILL.md`) owns verification: whether a change needs
  it, the scoped checks while iterating, and the full protocol before done.
- The **`git-workflow`** skill (`.claude/skills/git-workflow/SKILL.md`) owns branches, commits, PRs
  and landing.
- Both are the contracts of the `dev` plugin (`/dev:fix`, `/dev:task`, `/dev:feature`, `/dev:build`,
  `/dev:deliver`), installed from the `kedrzu-skills` marketplace in `.claude/settings.json`.
- **ADRs** go to `docs/decisions/<title-slug>.md`, never numbered.

# Git

- **Commit style, branches and PRs** are the `git-workflow` skill's.
- **Land every change you were asked to make:**
  1. Run the scoped checks.
  2. Commit and push through `git-workflow`. Never commit red, and never ask for permission to commit or
     push: authorization to make the change is authorization to land it.
  3. Before reporting done, confirm `git status --porcelain` is empty and `HEAD` equals `@{u}`.
     This governs finishing a change; it never licenses making one.

# Diagnosing failures — check, don't assume

Get direct evidence before naming a cause. A plausible story about why something broke is worse than none:
it sends you fixing the wrong thing, and every wrong fix costs another verify cycle.

- **Read the real error first:** the failing assertion, the browser console, the first error line of the
  log, the resource that is supposedly missing. A timeout or a dot-reporter run describes a symptom; the
  underlying error usually names the problem. Use the tool that shows the actual state instead of
  inferring it.
- **When everything fails, look for one shared cause:** 35 of 35 e2e specs failing is one broken app
  boot, not 35 broken tests. Diagnose it on one fast case, not by re-running the suite.
- **Fix the whole class, not the instance:** once you know the mechanism, grep for every occurrence and
  handle them together. Finding the second one with another full run is the expensive path.
- **An implausibly fast green is not green:** a 0 s run, or a usage banner with exit 0, did not run
  anything. Check the log before believing a pass.
- **Say "I don't know yet".** State hypotheses as hypotheses, and when evidence kills one, say so plainly
  rather than sliding to the next guess.

# Writing style

This applies to everything you write: plans, PR descriptions, issues, reviews, docs, chat replies.
Templates say which sections to include; they never license length. Each rule has a check to run on your
draft.

- **Distill.** Check: every paragraph carries a fact, decision or instruction found nowhere else.
- **No filler** ("It is important to note…", "In conclusion…"). Check: delete the phrase; if the rest
  still reads, it was filler.
- **Don't restate the request.** Check: if the opening can go without losing anything the reader doesn't
  already know, cut it.
- **Omit an inapplicable section rather than writing "N/A".** Check: no "N/A", "None" or "TBD" bodies.
  The exception is a section whose emptiness is the information ("asked and closed"), and only where its
  template says so.
- **A table earns its syntax:** 3+ rows and 2+ varying columns. Check: a 2-row table is two bullets.
- **Name only what the reader has seen.** A label from your own working context (`D41`, "variant B", a
  term you coined) is noise to someone who was not inside it. Check: every ID or term is explained in the
  same sentence, or is something the reader wrote.
- **Match the user's register.** Check: if it reads like a press release and the user writes like an
  engineer, rewrite it.
- **Write in the reader's language.** Anything durable or read by agents (code, comments, docs, ADRs,
  skills, PRs, issues) is English; a reply or plan only the user reads is in their language. Technical
  terms stay English in both. Check: who opens this next?
- **Hub files stay thin.** `CLAUDE.md` and a `SKILL.md` carry routing and rules; detail goes in the
  reference they point at. Check: a paragraph not needed on every invocation belongs one level down.

# Agent tool use

- **Locate, then window:** grep or the index to find the range, then read it with offset/limit.
- **Pick subagent tiers by the work;** the default inherits your model, which is too expensive for
  fan-out:
  - Haiku for mechanical search;
  - Sonnet for multi-hop or semantic exploration;
  - your own model for the reasoning.
    Escalate on a thin result rather than defaulting up.
