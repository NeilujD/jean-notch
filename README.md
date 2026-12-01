<p align="center"><img src="assets/logo.png" width="160" alt="JeanNotch logo: a thin pixel J hanging from a notch"></p>

# JeanNotch

[![CI](https://github.com/NeilujD/jean-notch/actions/workflows/ci.yml/badge.svg)](https://github.com/NeilujD/jean-notch/actions/workflows/ci.yml)
[![License: Apache-2.0](https://img.shields.io/badge/license-Apache--2.0-blue.svg)](LICENSE)

> **Unofficial.** JeanNotch is a community companion app. It is not affiliated with or endorsed
> by coollabsio or the Jean project.

A small macOS app around the MacBook notch that shows the status of your
[Jean](https://github.com/coollabsio/jean) sessions. It only reads Jean's local WebSocket
server, unless you turn on an experimental feature.

<p align="center">
  <img src="assets/notch-collapsed.png" width="380" alt="Collapsed notch: the thin J, one running session, and an orange dot for a session waiting for you"><br>
  <img src="assets/notch-expanded.png" width="400" alt="Expanded notch: sessions grouped by project and worktree with their token counts, one over the warning limit in orange, and the Claude plan usage at the bottom (one project blurred)">
</p>

## What it shows

- **Collapsed:** the J, the number of running sessions, and a dot for the most urgent state
  (orange = waiting for you, red = failed, green = done and unread).
- **Expanded** (on hover, and after an alert): active and unread sessions by project ›
  worktree, with sub-sessions under their lead, PR badges, token counts and context size.
- **Alerts:** a soft sound when a session waits, finishes or fails.
- **Click a row** to open the session in Jean.
- **Footer:** plan usage for Claude, Codex and Grok, with burn pace, and your running dev servers.
- **Gear or right-click:** sounds, launch at login, mark all read, warning limits, experimental features.

Details: [docs/features.md](docs/features.md).

**Experimental** (off by default, menu › **Experimental**): answer questions, answer
permissions, approve plans and stop sessions from the notch. See
[docs/experimental.md](docs/experimental.md).

## Install

Needs macOS 14 or later and Jean with its HTTP server on. Homebrew is recommended:

```sh
brew trust --cask neilujd/tap/jean-notch
brew install --cask neilujd/tap/jean-notch
```

The app is ad-hoc signed, not notarized. Without Homebrew, get the `.pkg` or `.zip` from the
[latest release](https://github.com/NeilujD/jean-notch/releases/latest):

- **`.pkg`:** open it. When macOS blocks it, click **Open Anyway** in System Settings → Privacy & Security.
- **`.zip`:** move `JeanNotch.app` to Applications, then run
  `xattr -dr com.apple.quarantine /Applications/JeanNotch.app`.

## Known limits

- **Jumping to a session is best effort.** JeanNotch calls `set_active_session`, but Jean may
  not switch its visible session yet. A `jean://session/<id>` deep link in Jean is a planned
  follow-up.
- A session waiting on a Claude question or plan is detected from the `AskUserQuestion` /
  `ExitPlanMode` tool event or from the snapshot's `waiting_for_input`. A session waiting on
  an OpenCode `question` tool is detected from its tool event only (Jean keeps the run open and
  sets no `waiting_for_input`), so its row shows "Question" also with the experimental item off.
- The status list shows at most 12 sessions ("+N more" for the rest). A "↳ lead name" line
  does not count as a session.

## Contributing

Build, test, release and how JeanNotch connects to Jean: [docs/development.md](docs/development.md).

## License

[Apache License 2.0](LICENSE). Copyright 2026 Julien Collard. See [NOTICE](NOTICE).
