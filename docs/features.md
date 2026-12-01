# Features

What JeanNotch shows and does. Optional features are in [experimental.md](experimental.md).

## Notch, rows and menu

- **Collapsed:** a black shape that blends with the notch. Left: the J and the number of
  running sessions. Right: a dot for the most urgent state (orange = waiting for you,
  red = failed, green = done and unread). A gray bolt means Jean is offline.
- **Expanded** (on hover, and for ~4 s after an alert): sessions grouped by
  project › worktree, sorted waiting → failed → running → done. The notch shows the same
  unread sessions as Jean: a waiting, failed, or done session stays until you open it in Jean
  or click its row. Running sessions always show; idle and read sessions are hidden. The header shows the
  installed version after "Jean", for example "v1.5.0".
- **Recent sessions:** click **Recent** under the list to show the 8 idle or read sessions
  that changed last, newest first, dimmed and grouped the same way, with the same tokens and
  context size as the other rows. Click it again to hide
  them; the notch keeps your choice. Click a row to open the session in Jean. The line shows
  only when there is a hidden session.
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

## The mascot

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
