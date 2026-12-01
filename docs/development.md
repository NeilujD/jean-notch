# Development

## Requirements

- macOS 14 or later. A notched MacBook screen is best; other screens get a small pill at the
  top center.
- Swift 6 toolchain (Command Line Tools are enough; Xcode is not needed).
- Jean with its HTTP server enabled.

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
   GitHub Release. The notes copy the README's **Known limits** section. Then it fills
   `packaging/jean-notch.rb` with the version and zip SHA-256 and pushes it to
   [NeilujD/homebrew-tap](https://github.com/NeilujD/homebrew-tap). Edit the cask here, not in the tap.

Setup: a fine-grained token (this repo and `homebrew-tap` only; Contents and Pull requests: read and write) in the
`RELEASE_TOKEN` secret, so CI runs on the release PR. Run `scripts/setup-release-token.sh`: it
walks you through creating the token, checks it and saves the secret. Run it again to renew the
token before it expires.
