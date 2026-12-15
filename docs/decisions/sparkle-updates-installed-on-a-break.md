# Sparkle updates, installed on a break

## Status

Accepted

## Context

- Releases are frequent (one per user-facing commit on `main`, see `a-release-per-conventional-commit-on-main.md`),
  and the owner uses Elapse all day from `/Applications`. Without an updater every release means a manual `brew
  upgrade`.
- Elapse is never quit during the day. An update that waits for a quit can wait days.
- A restart is cheap only when no session is open: after a break the session is already closed, and
  `StateRecovery` restores everything else (`CLAUDE.md`, "Elapse runs live here").
- Elapse is a passive monitor: it has no windows or prompts during work, by design (`spec.md`).
- Sparkle 2.11.0 quits the app with an ordinary terminate (an Apple Event quit,
  `Sparkle/InstallerProgress/InstallerProgressAppController.m:381` in the 2.11.0 source), so
  `applicationWillTerminate` runs and the shutdown path writes the state.
- Until now the app had no external dependencies.

## Options Considered

**Updater**

- **Sparkle 2.** The standard macOS updater: EdDSA-signed appcast, delta-free zip updates, installs through a
  helper that survives the app's quit. Cost: the first external dependency.
- **A homegrown updater.** Zero dependencies, roughly 300 to 400 lines: GitHub API, download, `SecStaticCode` team
  check, swap, relaunch. Cost: the security-critical part (verifying and swapping a signed bundle) is ours to get
  right and maintain.

**Install timing**

- **Silently on a break.** Chosen.
- **Silently at quit.** Never happens in practice, see above.
- **Prompt.** Frequent releases would nag a passive monitor.

## Decision

Sparkle, installing only on a break. The owner chose both.

`UpdateInstallPolicy` installs and relaunches a downloaded update only on `.realBreak`, at once if the break is
already under way; otherwise Sparkle installs at quit. `UpdaterStartPolicy` never starts the updater under tests,
in Debug or with `ELAPSE_FAST`. `AppUpdater` is the only file that imports Sparkle. The one window is
user-initiated: Check for Updates, with the version and the updater's state in Settings and the menu.

## Consequences

- The first external dependency; `docs/spec.md` and `CLAUDE.md` say "one", not "none".
- Hardened Runtime is on, and every build is signed with a Developer ID and notarized.
- `SUPublicEDKey` is baked into every shipped build. Losing the private key (`SPARKLE_PRIVATE_KEY`, `secrets.md`)
  strands every install: they cannot verify a feed signed with a new key, and must be reinstalled by hand.
- The restart costs nothing visible: the session is closed and the day's total survives.
- A break is needed for an update to land; the first one is verified by hand (`releasing.md`).
