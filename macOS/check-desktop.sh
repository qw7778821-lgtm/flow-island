#!/bin/bash
# Run against a built app, in a logged-in desktop session.
set -eu
cd "$(dirname "$0")"
app="${1:-.build/Flow Island.app}"
exe="$(cd "$app" && pwd)/Contents/MacOS/FlowIsland"
test -x "$exe"
codesign --verify --deep --strict "$app"
mkdir -p .build
proof="$(mktemp -d "$PWD/.build/regression.XXXXXXXX")"
echo "Local test logs and screenshots: $proof"
cd "$proof"
run_case() {
    name="$1"
    shift
    if ! /usr/bin/perl -e 'alarm 90; exec @ARGV or die $!' "$exe" --verify "$@" >"$name.log" 2>&1; then
        tail -30 "$name.log"
        exit 1
    fi
    grep '^PASS' "$name.log"
}
run_case functional
run_case endpoints --motion-check
run_case desktop --desktop-check
grep '^screen-space ticks' desktop.log
