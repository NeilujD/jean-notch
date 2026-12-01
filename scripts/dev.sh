#!/usr/bin/env bash
# Dev loop for Jean's Run button (jean.json): test, build the app, run it in the foreground.
#   scripts/dev.sh        tests, then build and run
#   scripts/dev.sh test   tests only
#   scripts/dev.sh run    build and run, no tests
# Only one JeanNotch can hold the notch, so "run" quits every other JeanNotch first
# (installed app or another worktree's build) and reopens the installed app on exit.
set -euo pipefail
cd "$(dirname "$0")/.."

run_tests() {
  # Command Line Tools do not give Swift Testing to SwiftPM: see docs/development.md "Build and run".
  if [[ "$(xcode-select -p)" == */CommandLineTools ]]; then
    local clt=/Library/Developer/CommandLineTools
    swift test --build-system native \
      -Xswiftc "-F$clt/Library/Developer/Frameworks" \
      -Xswiftc -plugin-path -Xswiftc "$clt/usr/lib/swift/host/plugins/testing" \
      -Xlinker -rpath -Xlinker "$clt/Library/Developer/Frameworks"
  else
    swift test
  fi
}

run_app() {
  scripts/bundle.sh
  pkill -x JeanNotch && sleep 1 || true
  if [[ -d /Applications/JeanNotch.app ]]; then
    trap 'open -a /Applications/JeanNotch.app' EXIT
    trap 'exit 143' TERM INT HUP
  fi
  # Foreground, so Jean's Stop ends the app and its logs show in Jean's run panel.
  build/JeanNotch.app/Contents/MacOS/JeanNotch
}

case "${1:-all}" in
  test) run_tests ;;
  run) run_app ;;
  all) run_tests && run_app ;;
  *) echo "usage: scripts/dev.sh [test|run]" >&2; exit 2 ;;
esac
