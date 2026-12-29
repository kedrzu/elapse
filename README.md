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
  <a href="https://kedrzu.github.io/elapse/">kedrzu.github.io/elapse</a>
</p>

<p align="center">
  <img src="docs/images/hero.png" width="800" alt="A Mac desktop with a code editor open and a small dark pill in the top-right corner under the menu bar: WORK 52:13, TODAY 1h 40m">
</p>

## Why not a Pomodoro timer?

Elapse grew out of Pomodoro. The technique works, but the timer kept getting in the way: you have to remember to
start it, and the break comes when the clock says so, not when you reach a stopping point. You finish that one last
thing, the break slips by, and half an hour later you're still sitting there.

Elapse turns it around. It always counts on its own, asks nothing of you and never tells you when to stop. It only
keeps you aware of how long it's been; when to take a break stays your call.

## It shows up only when you've been sitting too long

Elapse counts on its own while you work and stays out of sight. Once you've worked without a real break for
45 minutes by default, or as long as you choose, a small pill shows the time in the corner of your screen.

## It tells a pause from a break

Stop to read or think, and the counter pauses while your session carries on. Step away for longer, five minutes by
default, and it's a real break: the next session starts from zero.

<p align="center">
  <img src="docs/images/pill-states.png" width="800" alt="Three pills: working at 52:13, paused for 2:30, and on a break for 12:34">
</p>

## Nothing to start, stop or confirm

No timers, no projects, no "skip break" button, no Dock icon. You can go a whole day without touching it.

## Your day at a glance

History shows every session and break of the day, and how your week and month added up.

<p align="center">
  <img src="docs/images/history-window.png" width="800" alt="The History window: a day's sessions on a timeline, a month calendar, the week's bars and the list of sessions with breaks between them">
</p>

## Tuned to how you work

Choose when the pill appears, when a break starts, how big the pill is, and which apps, like a video player, don't
count as work.

<p align="center">
  <img src="docs/images/settings-window.png" width="800" alt="The Settings window: the time thresholds, a preview of the pill, appearance, general options and the apps that don't count as work">
</p>

## Private

No permissions to grant and no account. Everything stays on your Mac; the only network traffic is checking for and
downloading updates from GitHub.

## Install

Elapse needs macOS 26 (Tahoe) or later.

**Download:** get the latest `Elapse-<version>.zip` from
[GitHub Releases](https://github.com/kedrzu/elapse/releases/latest), unzip it, and move `Elapse.app` to
Applications before you open it.

**Homebrew** (the second command is there because Homebrew 7 loads casks from other taps only once you trust them):

```sh
brew tap kedrzu/tap
brew trust --cask kedrzu/tap/elapse
brew install --cask kedrzu/tap/elapse
```

## First launch

Elapse opens Settings. Turn on **Launch at login** there and it counts every day from then on; the other
defaults can stay as they are.

To open it later, click its time in the menu bar.
Updates install themselves during a break, never in the middle of your work.

## More

- [How Elapse works](docs/how-it-works.md): the activity model, the pill, settings, data and known limitations.
- [Architecture](ARCHITECTURE.md): building from source and how the repository is organised.

Elapse is released under the [MIT License](LICENSE).
