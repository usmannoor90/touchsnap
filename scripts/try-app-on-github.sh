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
# Selects a folder, presses a key once and prints how long Finder takes to show that folder: GitHub's Intel Mac is slow.
opens_after() {
  select_inside "$dir"
  press "$1"
  local start=$SECONDS
  while [ $((SECONDS - start)) -lt 10 ]; do
    [ "$(shown)" != inside ] || { echo "$((SECONDS - start)) s"; return; }
    sleep 0.5
  done
  press 53  # ends a rename
  echo never
}

dir="$(mktemp -d "$HOME/try-XXXX")"
mkdir "$dir/inside"

before="$(opens_after 36)"
open /Applications/TouchSnap.app
sleep 10
after=""
for _ in 1 2 3 4 5 6 7 8 9 10; do after="$after$(opens_after 36), "; done
finder="$(opens_after "125 using command down")"  # last, so TouchSnap gets the first and slowest opening
log show --last 2m --info --predicate "subsystem == \"$id\"" --style compact | tail -40
ps -axo pid,etime,%cpu,rss,comm | grep "[T]ouchSnap.app/Contents/MacOS" || { echo "::error::TouchSnap isn't running any more"; exit 1; }
echo "$(uname -m), macOS $(sw_vers -productVersion): the folder opens with Return without TouchSnap: $before, with TouchSnap, ten times: ${after}with Finder's own Command-Down: $finder"
[ "$before" = never ] && [[ "$after" != *never* ]] && exit
echo "::error::Return in Finder didn't do what it should"
select_inside "$dir"
echo "--- before a second Return"; swift scripts/what-finder-says.swift
press 36; sleep 1
echo "--- after it"; swift scripts/what-finder-says.swift
exit 1
