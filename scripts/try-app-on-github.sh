#!/bin/bash
# Starts the finished app on one of GitHub's Macs and uses it: with TouchSnap, Return opens the selected folder in Finder.
# Only there: it gives the app the Accessibility permission and changes settings. Those Macs have no trackpad, so no taps.
set -euo pipefail
cd "$(dirname "$0")/.."
[ "${GITHUB_ACTIONS:-}" = true ] || { echo "Only for GitHub's Macs."; exit 1; }
id=io.github.usmannoor90.Tapwise

scripts/build-app.sh
cp -R dist/TouchSnap.app /Applications/
sudo sqlite3 "/Library/Application Support/com.apple.TCC/TCC.db" "INSERT OR REPLACE INTO access
  (service, client, client_type, auth_value, auth_reason, auth_version, indirect_object_identifier, flags)
  VALUES ('kTCCServiceAccessibility', '$id', 0, 2, 4, 1, 'UNUSED', 0);"
defaults write $id welcomed -bool true
defaults write $id finderKeys -bool true

select_inside() {
  osascript -e 'on run {p}
    tell application "Finder"
      close every window
      activate
      open (POSIX file p as alias)
      delay 2
      select folder "inside" of (POSIX file p as alias)
      delay 1
    end tell
  end run' "$1"
}
press() { osascript -e "tell application \"System Events\" to key code $1" > /dev/null; }
shown() { osascript -e 'tell application "Finder" to get name of (target of front Finder window as alias)'; }
# Selects a folder, presses Return and prints the folder Finder shows then. Escape ends a rename.
press_return() { select_inside "$1"; press 36; sleep 2; shown; press 53; }

dir="$(mktemp -d "$HOME/try-XXXX")"
mkdir "$dir/inside"

before="$(press_return "$dir")"
open /Applications/TouchSnap.app
sleep 10
after="$(press_return "$dir")"
log show --last 2m --info --predicate "subsystem == \"$id\"" --style compact | tail -20
ps -axo pid,etime,%cpu,rss,comm | grep "[T]ouchSnap.app/Contents/MacOS" || { echo "::error::TouchSnap isn't running any more"; exit 1; }
echo "$(uname -m), macOS $(sw_vers -productVersion): Return showed '$before' without TouchSnap and '$after' with it"
[ "$before" != inside ] && [ "$after" = inside ] && exit
echo "::error::Return in Finder didn't do what it should"
select_inside "$dir"
echo "--- before a second Return"; swift scripts/what-finder-says.swift
press 36; sleep 1
echo "--- after it"; swift scripts/what-finder-says.swift
sleep 5; echo "Finder shows '$(shown)' now"
exit 1
