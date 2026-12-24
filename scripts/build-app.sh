#!/bin/bash
# Builds dist/TouchSnap.app (universal; signed with TAPWISE_P12 when set, else ad hoc) and dist/TouchSnap.zip.
# Usage: scripts/build-app.sh            (needs Xcode or the Command Line Tools)
set -euo pipefail
cd "$(dirname "$0")/.."

APP=dist/TouchSnap.app
rm -rf dist
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

# Universal binary: Apple silicon and Intel (own scratch path: a multi-arch build
# in .build breaks `swift test` with the Command Line Tools).
swift build -c release --arch arm64 --arch x86_64 --scratch-path .build-universal
cp "$(swift build -c release --arch arm64 --arch x86_64 --scratch-path .build-universal --show-bin-path)/Tapwise" "$APP/Contents/MacOS/TouchSnap"
cp App/Info.plist "$APP/Contents/"
cp App/AppIcon.icns "$APP/Contents/Resources/"
plutil -lint "$APP/Contents/Info.plist" >/dev/null

# Finder right-click menu: the sandboxed extension, same universal build.
APPEX="$APP/Contents/PlugIns/TapwiseFinder.appex"
mkdir -p "$APPEX/Contents/MacOS"
cp "$(swift build -c release --arch arm64 --arch x86_64 --scratch-path .build-universal --show-bin-path)/TapwiseFinder" "$APPEX/Contents/MacOS/TapwiseFinder"
cp App/FinderExtension-Info.plist "$APPEX/Contents/Info.plist"
version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' App/Info.plist)"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $version" -c "Set :CFBundleVersion $version" "$APPEX/Contents/Info.plist"
plutil -lint "$APPEX/Contents/Info.plist" >/dev/null

# Built with only the Command Line Tools, both programs say macOS 13 SDK, and macOS may then give the app its old look.
for b in "$APP/Contents/MacOS/TouchSnap" "$APPEX/Contents/MacOS/TapwiseFinder"; do
    xcrun vtool -set-build-version macos 13.0 "$(xcrun --show-sdk-version)" -replace -output "$b" "$b" 2>/dev/null
done

# Signing. With TAPWISE_P12 (+ TAPWISE_P12_PASSWORD) every build is signed with
# the same certificate, so macOS keeps the Accessibility permission across
# updates. Without it the build is ad-hoc signed: macOS then ties the permission
# to this exact build and asks again after every update.
if [[ -n "${TAPWISE_P12:-}" ]]; then
    tmp="$(mktemp -d)"
    kc="$tmp/tapwise.keychain-db"
    kcpw="$(uuidgen)"
    old_list="$(security list-keychains -d user | tr -d '"')"
    trap 'security list-keychains -d user -s $old_list; security delete-keychain "$kc" 2>/dev/null; rm -rf "$tmp"' EXIT
    security create-keychain -p "$kcpw" "$kc"
    # codesign only finds identities in keychains on the search list.
    security list-keychains -d user -s "$kc" $old_list
    security unlock-keychain -p "$kcpw" "$kc"
    security import "$TAPWISE_P12" -k "$kc" -P "$TAPWISE_P12_PASSWORD" -T /usr/bin/codesign >/dev/null
    security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$kcpw" "$kc" >/dev/null
    identity="$(security find-identity -p codesigning "$kc" | awk '/Tapwise Code Signing/ {print $2; exit}')"
    sign=(--keychain "$kc" --sign "$identity")
else
    sign=(--sign -)
fi
# Extension first (with its sandbox entitlements), then the app that contains it.
codesign --force "${sign[@]}" --entitlements App/FinderExtension.entitlements --identifier io.github.usmannoor90.Tapwise.FinderExtension "$APPEX"
codesign --force "${sign[@]}" --identifier io.github.usmannoor90.Tapwise "$APP"
codesign --verify --strict "$APPEX"
codesign --verify --strict "$APP"
codesign -d -r- "$APP" 2>&1 | grep designated

ditto -c -k --keepParent "$APP" dist/TouchSnap.zip
# LiftDrop 2.3-2.7 update only from LiftDrop.zip holding LiftDrop.app; the app then renames itself.
# shortcut: a second copy of the zip per release, drop it once LiftDrop copies are rare.
rm -rf dist/bridge dist/LiftDrop.zip && mkdir dist/bridge && ditto "$APP" dist/bridge/LiftDrop.app
ditto -c -k --keepParent dist/bridge/LiftDrop.app dist/LiftDrop.zip && rm -rf dist/bridge
echo "Built $APP ($(du -sh "$APP" | cut -f1)) and dist/TouchSnap.zip ($(du -h dist/TouchSnap.zip | cut -f1))"
