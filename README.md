<p align="center">
  <img src="icon.png" width="128" height="128" alt="Elapse icon: a pendulum clock on an amber-to-violet gradient">
</p>

<h1 align="center">Elapse</h1>

<p align="center">
  <strong>Be mindful of your time at the desk.</strong><br>
  Elapse quietly counts how long you've been working without a real break,<br>
  and shows it only once it's been too long.
</p>

<p align="center">
  <img src="docs/images/hero.png" width="600" alt="A small dark pill in the corner of the screen: WORK 52:13, TODAY 4h 07m">
</p>

You sit down to fix one thing, and the next time you look up it's been two hours. Timers don't help: you have to
start them, they ring in the middle of a thought, and a five-minute coffee doesn't fit their cycle. Elapse
notices on its own when you work and when you step away, and after 45 minutes without a break it puts the time
in the corner of your screen.

## Why Elapse

- **Nothing to operate.** No start, no stop, no projects, no "skip break" to press.
- **Out of sight until it matters.** The pill comes up on its own only after 45 minutes of work.
- **Breaks count on their own.** Step away for five minutes and the session ends; a few minutes of reading doesn't.
- **Never in your way.** No Dock icon, no pop-ups, nothing blinks, and a cursor just passing over the pill clicks straight through it.
- **Your day at a glance.** History shows every session and break, and how your month added up.
- **Private by design.** No permissions to grant, no account, and it never records what you type or which apps you use.

<p align="center">
  <img src="docs/images/history.png" width="800" alt="The History window: a day's sessions on a timeline, a month calendar, the week's bars and the list of sessions with breaks between them">
</p>

## Install

Elapse needs macOS 26 (Tahoe) or later.

**Download:** get the latest `Elapse-<version>.zip` from
[GitHub Releases](https://github.com/kedrzu/elapse/releases/latest), unzip it, and move `Elapse.app` to
Applications before you open it.

**Homebrew:**

```sh
brew tap kedrzu/tap
brew trust --cask kedrzu/tap/elapse   # Homebrew 7 loads casks from other taps only once trusted
brew install --cask kedrzu/tap/elapse
```

## First launch

Elapse opens Settings. Turn on **Launch at login** there and it counts every day from then on; the other
defaults can stay as they are.

To open it later, click its time in the menu bar, launch it from Spotlight (⌘Space, "Elapse"), or click the pill.
Updates install themselves during a break, never in the middle of your work.

## Privacy

Everything stays on your Mac: no account, no analytics, no data sent anywhere. The only network traffic is checking for and
downloading updates from GitHub.

## More

- [How Elapse works](docs/how-it-works.md): the activity model, the pill, settings, data and known limitations.
- [Architecture](ARCHITECTURE.md): building from source and how the repository is organised.
