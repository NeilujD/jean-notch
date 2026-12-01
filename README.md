<p align="center"><img src="assets/logo.png" width="160" alt="JeanNotch logo: a thin pixel J hanging from a notch"></p>

# JeanNotch

[![CI](https://github.com/NeilujD/jean-notch/actions/workflows/ci.yml/badge.svg)](https://github.com/NeilujD/jean-notch/actions/workflows/ci.yml)
[![License: Apache-2.0](https://img.shields.io/badge/license-Apache--2.0-blue.svg)](LICENSE)

> **Unofficial.** JeanNotch is a community companion app. It is not affiliated with or endorsed
> by coollabsio or the Jean project.

A small macOS app that sits around the MacBook notch and shows the status of every
running [Jean](https://github.com/coollabsio/jean) session. It is separate from Jean: it only reads
Jean's built-in WebSocket server, unless you turn on an [experimental feature](#experimental-features).

<p align="center">
  <img src="assets/notch-collapsed.png" width="380" alt="Collapsed notch: the thin J, one running session, and an orange dot for a session waiting for you"><br>
  <img src="assets/notch-expanded.png" width="400" alt="Expanded notch: sessions grouped by project and worktree with their token counts, one over the warning limit in orange, and the Claude plan usage at the bottom (one project blurred)">
</p>

- **Collapsed:** a black shape that blends with the notch. Left: the J and the number of
  running sessions. Right: a dot for the most urgent state (orange = waiting for you,
  red = failed, green = done and unread). A gray bolt means Jean is offline.
- **Expanded** (on hover, and for ~4 s after an alert): sessions grouped by
  project › worktree, sorted waiting → failed → running → done. The notch shows the same
  unread sessions as Jean: a waiting, failed, or done session stays until you open it in Jean
  or click its row. Running sessions always show; idle and read sessions are hidden.
- **Sub-sessions:** a session that another session started through Jean MCP shows indented
  under that lead session's row, in the lead's worktree group. The sort order applies to the
  lead rows; sub-sessions keep the same order under their lead. When the lead is hidden (idle
  and read), a small "↳ lead name" line stays above its visible sub-sessions. A session
  started from another worktree stays in its own worktree group, with "↳ lead name" under its
  row. A sub-session of a sub-session shows under the top lead (one indent level only). Alerts,
  sounds and the collapsed dot do not change.
- **PR badge:** a worktree with a pull request shows one badge after its name:
  ✕ CI failing (red), ● Changes requested (orange), ◌ CI running (gray), ✓ Ready (green),
  or ⇡ Merged (purple), with the PR number. A closed PR or no PR shows no badge. The badge
  shows the last PR state Jean knows. Jean checks PRs only while its window is in front:
  every 5 minutes, and faster for the open worktree. "Changes requested" shows only after
  such a check while JeanNotch runs (Jean does not save the review state). A badge change
  plays no sound and does not expand the notch.
- **Tokens:** each row shows the session's total tokens, for example "3.2M"
  (k = thousand, M = million). The total counts input, output, and cache reads and
  writes, summed over all runs. Jean saves a run's usage when the run ends, so the count
  moves when a run finishes. Over the limit, the count turns orange with a ⚠ icon. The
  default limit is 10 million. Change it in the menu (**Token Warning**), or set any value with
  `defaults write build.jean.notch tokenWarning -int 3000000` (0 turns it off).
- **Context size:** before the total, each row shows the context size of the session's last
  run, for example "ctx 142k · 3.2M". It is that run's input plus cache reads and writes (what
  filled the model's context window), as in Jean's Details menu. It moves when a run ends,
  and does not show until a run reports usage. The Token Warning applies only to the total.
- **Secret:** when a session asks for a secret with Jean MCP's `request_secret` tool, its row
  shows an orange "Secret" with what it asks for, for example "Secret  my-session  OpenAI API key",
  and the alert plays the waiting sound. The notch has no form for it: click the row and type
  the secret in Jean. The row stays until you open the session or its next run starts.
  JeanNotch never reads or shows a secret value.
- **Alert:** when a session starts waiting, finishes, or fails, the notch expands and plays a
  soft system sound (mute it in the menu). Bringing Jean to the front does not mark sessions read.
- **Click a row:** brings Jean to the front and asks it to select that session. This marks the
  session read, in Jean and in the notch.
- **Mark All Read** (menu, with the unread count): marks every unread session read, in the
  notch and in Jean. Jean's unread count goes to 0.
- **Plan usage:** the bottom of the expanded panel shows how much of each plan limit you
  used, for Claude, Codex and Grok, and the time until it resets
  (for example "Claude  5h 1% · 4h55  week 29% · 5d"). A provider you are not logged in to
  is not shown. Jean caches these values for 5 minutes, so they can lag a little. When any
  limit is over 80%, the collapsed notch shows an orange ⚠. Change the limit in the menu
  (**Usage Warning**) or with `defaults write build.jean.notch usageWarning -int 90`
  (0 turns it off). Jean's other agents (OpenCode, Cursor, Pi, and so on) give no usage data.
- **Burn pace:** when a limit will reach 100% before its reset at the average rate since its
  window started, its usage shows the time in orange, for example
  "Claude  5h 62% · 4h55 → 100% at 16:20" (a weekday is added when it is not today). Like Jean,
  the notch does not project in the first 5% of a window. The Claude session window is 5 hours
  and weekly windows are 1 week; Codex and Grok send their window length. The collapsed ⚠
  still follows only the Usage Warning limit.
- **Dev servers:** when Jean runs dev servers (Run environments), a "▶ Dev" line above the
  plan usage lists them, for example "web :5173 · api-gateway :8000". Each name is the
  worktree (or the project, for a base session) and the port. Click one to open its URL in
  your browser. The line lists the servers of all worktrees, also of worktrees whose sessions
  are hidden. No line when no server runs.
- **Gear or right-click:** Mute Sounds, Launch at Login, Mark All Read, Token Warning,
  Usage Warning, Experimental, Quit.

### Experimental features

> **Experimental.** These features are off by default. They can change, break, or go away in
> any release. Turn one on in the menu (**Experimental**).

<p align="center">
  <img src="assets/experimental-menu.png" width="420" alt="Gear menu with the Experimental submenu open: the notice 'Experimental: can change or break' and the checked items 'Answer Questions in the Notch' and 'Answer Permissions in the Notch'">
</p>

- **Answer Questions in the Notch.** When a session ends its turn with a question, the
  expanded notch shows a card below the session row: the recap that the assistant wrote, the
  question, and its options. Pick an option, then click **Send**. The session continues with
  your answer.

  <p align="center">
    <img src="assets/question-text.png" width="400" alt="Card for a question asked as text: the recap 'The login redirect is fixed on fix/login-redirect. 42/42 tests pass.', the question 'How do you want to ship the fix?' and three options"><br>
    <em>A question asked as text ("Reply with a number:"), with the recap above it.</em>
  </p>
  <p align="center">
    <img src="assets/question-tool.png" width="400" alt="Card for a Claude AskUserQuestion call: a single-select question about the test framework with radio buttons, and a multi-select question about CI checks with check boxes, each option with a description"><br>
    <em>A Claude <code>AskUserQuestion</code> call: radio buttons for one answer, check boxes for several.</em>
  </p>
  <p align="center">
    <img src="assets/question-picked.png" width="400" alt="The same card with Vitest, Lint, Type check and Unit tests picked, and the orange Send button enabled"><br>
    <em>Options picked: <strong>Send</strong> turns orange when every question has an answer.</em>
  </p>

  - JeanNotch finds the same questions that Jean shows as buttons: a reply cue ("Reply with a
    number:", "Reply with one option.", "Reply with one or more numbers:", "Reply with any
    options.") next to a numbered list of 2 to 8 options, in the last message of the session.
    Jean's prompt asks every agent for this form. One message can ask several questions: the
    card shows them all. A cue with "one or more", "any", "numbers" or "options" gets check
    boxes; the others get radio buttons. A Claude `AskUserQuestion` tool call also gets a
    card, with check boxes for a question that takes several answers. Claude has that tool
    only in Supervised mode, or in Full access mode with Chrome on (Jean then gives Claude a
    permission tool, and the Claude CLI shows the question tool only with one).
  - The session row changes from "Done" to "Question". It stays in the list until the next run
    of the session starts, or until you turn the feature off.
  - The card needs two clicks (pick, then send), because the notch can open under your pointer.
    For an `AskUserQuestion` call, **Send** needs an answer to every question. For questions
    asked as text, one answer is enough, as in Jean: the others are sent as "No answer".
  - JeanNotch sends your answer as a chat message. For a question asked as text, the message is
    the same as the one that Jean's buttons send (for example "2. Blue", or each question
    followed by its picks when the message asks several). Jean starts the next
    run with the model and mode that the session has.
  - JeanNotch sends the same MCP servers as Jean's window: the session's list, else the
    project's, else your default list, plus servers that Jean has not seen before. It also
    sends Jean's Chrome switch. It reads these settings when you click **Send**, so a change
    in Jean applies at once.
  - For an `AskUserQuestion` card, JeanNotch also saves your answer in the session, as Jean's
    own card does, so Jean shows which options you picked. On the first message of a session,
    Jean's automatic naming can probably overwrite that saved answer. The answer is still sent.
  - The notch cannot take keyboard input. To type a different answer, click the session row
    and answer in Jean.
  - JeanNotch finds a question asked as text when a run ends. It does not find one that was
    asked before JeanNotch started. The alert for such a run is still the "done" sound and
    confetti.
  - An OpenCode 2.x `question` tool call gets the same card as an `AskUserQuestion` call,
    while the run waits for it. **Send** needs an answer to every question. JeanNotch sends
    the picked options to the open run (`answer_opencode_question`), as Jean's own card does,
    and the same run goes on: no new message. It then saves your answer in the session, so
    Jean shows which options you picked. The card goes away when the run goes on or ends,
    also when you answer in Jean. If Jean refuses the answer, the card stays with the error.
    An OpenCode question asked before JeanNotch started has no card. When the run ends, Jean
    saves the session as waiting on a question (it does so for every run with an OpenCode
    question, also an answered one), so the row shows "Question" again, without a card, until
    you open the session in Jean or mark it read.
  - Codex question tools have no card yet.
  - While this is on, JeanNotch reads the last run of each session that ends a run
    (`get_session`). When you click **Send**, it also reads the project and preference
    lists and the MCP servers (`list_projects`, `load_preferences`, `get_mcp_servers`), and
    for an `AskUserQuestion` card it saves the answer (`update_session_state`). For an
    OpenCode card it calls `answer_opencode_question`, then `get_session` and
    `update_session_state`.
    While it is off, JeanNotch sends no message or answer to a session.
  - `defaults write build.jean.notch experimental.answerQuestions -bool true` also turns it on
    (restart JeanNotch after).

- **Stop Sessions from the Notch.** Put the pointer on a running session row: a ■ button
  shows in place of the token count and time. Click it once: it changes to a red **Stop?**.
  Click **Stop?** to stop the run.
  - One click never stops a run, because the notch can open under your pointer. Move the
    pointer off the row and **Stop?** changes back to ■.
  - JeanNotch asks Jean to cancel the run (`cancel_chat_message`). The row then shows the
    state that Jean sends: a stopped run is idle, so the row leaves the list.
  - If Jean cannot stop the run, a short red error shows below the row, and the row stays.
  - While this is off, JeanNotch shows no stop button and stops nothing.
  - `defaults write build.jean.notch experimental.stopSessions -bool true` also turns it on.

- **Answer Permissions in the Notch.** When a Claude session in Supervised mode asks to use a
  tool, the session row shows "Approval" and a card shows below it: the tool name and its input
  (the command for `Bash`; 3 lines, then it scrolls). Click **Deny** to deny at once. Click
  **Allow**, then **Allow?**, to allow. The session then continues.

  - Only Claude in Supervised mode asks during a run. A tool that Claude denies by itself
    shows in Jean at the end of the run: that gets no card. Codex and OpenCode permission
    requests have no card yet.
  - There is no "always allow". To allow a tool for the next runs, open Jean.
  - The card goes away when you answer, when the run continues or ends, or when you answer
    in Jean's window. Jean sends no event for an answer in its window, so the card can stay
    until the run's next tool or the end of the run. If you then click, Jean refuses the
    answer: the card shows the error for a few seconds and goes away.
  - JeanNotch sees only the requests that come while it runs. After a restart of JeanNotch,
    answer an open request in Jean.
  - While this is on, JeanNotch answers with `respond_claude_permission`. While it is off,
    JeanNotch sends no answer.
  - `defaults write build.jean.notch experimental.answerPermissions -bool true` also turns it on
    (restart JeanNotch after).

- **Approve Plans in the Notch.** When a session waits for you to approve its plan, the row
  says "Plan" and the expanded notch shows the plan in a card below it. Scroll the plan, then
  click **Approve**. The session starts to implement the plan in build mode (auto-accept
  edits), as when you click **Approve** in Jean.

  - JeanNotch does what Jean's own **Approve** button does: Jean marks the plan approved, sets
    the session to build mode, and sends the same message ("Plan approved. Begin implementing
    the changes now…", or Jean's Codex message). Jean's build model, thinking and effort
    settings apply as in Jean. MCP servers and the Chrome switch are sent as for a question.
  - **Approve (Full access)** and plan edits stay in Jean: click the session row to open it.
  - The card shows the plan file (`~/.claude/plans/…`) when the session has one, else the plan
    in the last message. It goes away when the plan is approved, in the notch or in Jean, or
    when a new run starts.
  - One click approves. The card is below the session row, out of the way of the pointer when
    the notch opens.
  - While this is on, JeanNotch reads the last run of each session that waits on a plan
    (`get_session`, `read_plan_file`). When you click **Approve**, it calls
    `mark_plan_approved`, `update_session_state`, `broadcast_session_setting` and
    `send_chat_message`, after it reads the same settings as for a question.
  - `defaults write build.jean.notch experimental.approvePlans -bool true` also turns it on
    (restart JeanNotch after).

### The mascot

A flat pixel "J" sits next to the notch. It does not act out urgency (the dot does that):

| State | What it does |
|---|---|
| Sessions running | Pulses softly |
| Nothing running | Stays still |
| Jean offline | Dims |

While the notch is collapsed, the J pulses once every 15 s. It pulses all the time while the
notch is open. This keeps JeanNotch under 1% CPU. A finished session still gets a confetti burst.

The notch opens and closes with a spring. With **Reduce Motion** on (System Settings ›
Accessibility › Display), the J stays still, confetti is off, and the notch only fades.

## Requirements

- macOS 14 or later. A notched MacBook screen is best; other screens get a small pill at the
  top center.
- Swift 6 toolchain (Command Line Tools are enough; Xcode is not needed).
- Jean with its HTTP server enabled.

## Install

The app is ad-hoc signed, not notarized. Each install option below handles Gatekeeper in its own way.

**Homebrew** (recommended; `brew upgrade` gets new versions):

```sh
brew trust --cask neilujd/tap/jean-notch   # Homebrew loads casks from other taps only once trusted
brew install --cask neilujd/tap/jean-notch
```

The cask is in [NeilujD/homebrew-tap](https://github.com/NeilujD/homebrew-tap). It removes the
quarantine flag after install, so macOS opens the app without a Gatekeeper prompt.

**Installer package:** download `JeanNotch-vX.Y.Z.pkg` from the
[latest release](https://github.com/NeilujD/jean-notch/releases/latest) and open it. macOS blocks
the unsigned package the first time: open System Settings → Privacy & Security, click
**Open Anyway**, then follow the installer. It installs `JeanNotch.app` in Applications.

**Zip:** download `JeanNotch-vX.Y.Z.zip` from the same release, unzip it, move `JeanNotch.app` to
Applications and remove the quarantine flag once:

```sh
xattr -dr com.apple.quarantine /Applications/JeanNotch.app
```

## Build and run

```sh
swift build            # debug build
swift test             # reducer and protocol tests
scripts/bundle.sh      # release build → build/JeanNotch.app (ad-hoc signed)
open build/JeanNotch.app
```

In Jean, the **Run** button uses `jean.json`: `scripts/dev.sh` runs the tests, builds the app
and runs it in the foreground (**Stop** quits it). It first quits every other JeanNotch, because
only one can hold the notch, and opens `/Applications/JeanNotch.app` again when it ends.
`scripts/dev.sh test` runs only the tests; `scripts/dev.sh run` skips them. New worktrees
run `swift build` as their setup script.

If `swift test` fails with `plugin for module 'TestingMacros' not found` or
`no such module 'Testing'`, your Command Line Tools do not give Swift Testing to SwiftPM
(seen with Swift 6.4.2). Then run:

```sh
CLT=/Library/Developer/CommandLineTools
swift test --build-system native \
  -Xswiftc -F$CLT/Library/Developer/Frameworks \
  -Xswiftc -plugin-path -Xswiftc $CLT/usr/lib/swift/host/plugins/testing \
  -Xlinker -rpath -Xlinker $CLT/Library/Developer/Frameworks
```

"Launch at Login" works only from the bundled app. Logs:

```sh
log stream --level debug --predicate 'subsystem == "build.jean.notch"'
```

## Logo

`assets/logo.svg`, `assets/logo.png` and `assets/AppIcon.icns` come from one pixel grid in
`scripts/make-logo.swift`. Edit the grid, then run `swift scripts/make-logo.swift`.
The pixel "J" and its palette are a nod to Jean's logo.

## How it connects

1. At each connection attempt it reads `~/Library/Application Support/com.jean.desktop/preferences.json`
   (`http_server_port`, `http_server_token`, `http_server_bind_host`). A changed port or a
   regenerated token is picked up on the next retry.
2. It connects only to localhost (`ws://127.0.0.1:<port>/ws`) and sends the token in an
   `Authorization: Bearer` header. If Jean binds to another host, JeanNotch refuses to connect.
   The token is never logged.
3. On connect and on `ws:resync`, it loads a snapshot with `list_all_sessions` (each
   session's `delegated_by` gives its lead session). After that it
   follows live `chat:*` events. Structure events (`session-renamed`, `worktree:*`,
   `cache:invalidate`) trigger a debounced snapshot reload.
   The dev servers come from `get_run_environments`, on connect and after each
   `terminal:started` / `terminal:stopped` event, plus a second read 5 s after a start
   (a server can open its port later).
4. It reconnects with exponential backoff (1 s → 30 s) and drops a socket that is silent for 20 s.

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

## Releasing

Releases are automated (`.github/workflows/release.yml`, `scripts/release.py`):

1. **PR title** is a Conventional Commit and sets the version bump: `feat:` → New (minor),
   `fix:` → Fix (patch), `perf:` / `refactor:` → Improvement (patch), `!` after the type or a
   `BREAKING CHANGE:` line → Breaking change (major). `docs:`, `ci:`, `chore:`, `test:`,
   `build:`, `style:`, `revert:` stay out of the notes. The `pr-title` check enforces it.
2. **`## Release notes`** in the PR body is the user-facing text (from the PR template). Write
   `none` to leave the PR out; leave it empty to use only the title. A breaking change needs a
   `### Migration` part.
3. PRs are **squash merged**. After each merge to `main`, a bot updates the release PR
   `chore(release): vX.Y.Z` (branch `release/next`): next version, build number in
   `scripts/bundle.sh`, and the full notes. Write an optional intro between its highlights markers.
4. **Merging the release PR** builds `JeanNotch-vX.Y.Z.zip` and `.pkg` (`scripts/package.sh`), tags the commit and publishes the
   GitHub Release. The notes copy this README's **Known limits** section. Then it fills
   `packaging/jean-notch.rb` with the version and zip SHA-256 and pushes it to
   [NeilujD/homebrew-tap](https://github.com/NeilujD/homebrew-tap). Edit the cask here, not in the tap.

Setup: a fine-grained token (this repo and `homebrew-tap` only; Contents and Pull requests: read and write) in the
`RELEASE_TOKEN` secret, so CI runs on the release PR. Run `scripts/setup-release-token.sh`: it
walks you through creating the token, checks it and saves the secret. Run it again to renew the
token before it expires.

## License

[Apache License 2.0](LICENSE). Copyright 2026 Julien Collard. See [NOTICE](NOTICE).
