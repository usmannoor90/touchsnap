# Releasing TouchSnap

(Called Tapwise before 2.2.0. Code folders, the app id `io.github.usmannoor90.Tapwise`,
the settings folder and the signing certificate keep the old name on purpose:
macOS ties permissions and settings to them.)

Checklist for every change pushed to GitHub. (Written for humans and for AI
coding assistants working on this repo.)

## Every change

1. Keep the tuning constants in `Sources/TapwiseCore/Gestures.swift` unless a
   new measurement of real touches says otherwise; note the measurement in the
   comment next to the constant.
2. Run the tests: `swift test`. A gesture fix gets a new scenario in
   `Tests/TapwiseCoreTests/GestureTests.swift`.
3. Add a line under `## [Unreleased]` in `CHANGELOG.md` (create the heading if
   it is missing): Added / Changed / Fixed, in plain words a user understands.
4. If the change is visible to users (menu, install steps, permissions),
   update `README.md`.
5. Commit on a branch, open a pull request. CI runs the tests and builds the
   app on every pull request.

## Cutting a release

1. Pick the version (semver): bug fix -> patch, new feature or toggle -> minor,
   breaking install/migration -> major.
2. Rename `## [Unreleased]` in `CHANGELOG.md` to `## [x.y.z] - YYYY-MM-DD`.
3. Set `CFBundleShortVersionString` and `CFBundleVersion` in `App/Info.plist`
   to `x.y.z`.
4. Check locally: `swift test && scripts/build-app.sh`, open
   `dist/TouchSnap.app`, tap, double-tap a folder, tap-tap-drag, two-finger tap.
5. Merge to `main`, then tag and push:
   ```bash
   git tag vX.Y.Z && git push origin vX.Y.Z
   ```
   The Release workflow builds `TouchSnap.zip` (and `LiftDrop.zip`, the same app
   named LiftDrop.app, so LiftDrop 2.3–2.7 can update) and publishes a GitHub release
   whose notes are that CHANGELOG section.
6. Update the README download link if the asset name changed.
7. Nothing to do for Homebrew: a workflow in
   [usmannoor90/homebrew-tap](https://github.com/usmannoor90/homebrew-tap)
   points the cask at the latest release within 6 hours. To update it now,
   run its "Update TouchSnap cask" workflow (Actions tab, Run workflow).

## Signing certificate

Releases are signed with the self-signed "Tapwise Code Signing" certificate
(kept outside the repo in `~/.config/tapwise-signing/`, and in the GitHub
secrets `TAPWISE_P12_BASE64` and `TAPWISE_P12_PASSWORD`). macOS ties the
Accessibility permission to this certificate, so every update keeps it.
Never replace or lose it: a new certificate makes every user re-allow
Accessibility once. Back up that folder. Local signed build:
`TAPWISE_P12=~/.config/tapwise-signing/tapwise-signing.p12 TAPWISE_P12_PASSWORD="$(cat ~/.config/tapwise-signing/p12-password.txt)" scripts/build-app.sh`

## Logo

The icon is drawn by `scripts/make-icon.swift`. After editing it run
`scripts/make-icns.sh`, which rewrites `App/AppIcon.icns`, `docs/logo.png`,
`docs/apple-touch-icon.png` and `docs/brand/icon-1024.png`. The share image
(`docs/og.png`, a picture of the website's 3D Mac) and the README banner in
`docs/brand/` show that icon: redo them when it changes.
