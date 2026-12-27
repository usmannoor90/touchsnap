# TouchSnap for developers

How TouchSnap is put together, how to build and test it, and how releases ship. For using the app, see the [README](README.md).

TouchSnap was called LiftDrop from 2.2.0 to 2.7.0, and Tapwise before that. The code folders and targets (`Tapwise`, `TapwiseCore`, `TapwiseFinder`), the app id `io.github.usmannoor90.Tapwise`, the settings folder and the signing certificate keep that name on purpose: macOS ties the Accessibility permission and the Finder extension to them.

## Layout

| Path | What it is |
|---|---|
| `Sources/TapwiseCore/` | Everything that can be tested without a Mac UI. `Gestures.swift`: the touch state machine and its timing constants. `Engine.swift`: wires touches to clicks. `PressGuard.swift`: the event tap (press guard, Finder keys, also in open and save windows, ⌘X/⌘V and Esc rules). `RightClick.swift`: right-click menu settings, file actions, safety checks and messages to the extension. `RightClickMenu.swift`: builds the menu, for the extension and the app. `FinderSpot.swift`: what was right-clicked in an iCloud Drive window. `Choice.swift`: settings with named values, like speeds, colors and the shelf's look. `Shelf.swift`: where the pill sits (`ShelfPlace`, `pillRect`) and its colors (`ShelfLook`). `Update.swift`: picks a newer release |
| `Sources/Tapwise/` | The menu-bar app. `main.swift`: app start, menu, moving an old Tapwise.app aside. `MainWindow.swift`: the settings window. `RightClickPage.swift`: the right-click editor and Cut and Paste section. `RightClickActions.swift`: runs what the Finder extension asks for. `CloudMenu.swift`: the app's own right-click menu, in iCloud Drive and in the Go to Path box. `PathBar.swift`: the Go to Path box and its page. `CutBoard.swift`: what's cut, the clipboard, and the pill: its panel (`GlassPanel`), and moving it. `Look.swift`: what the pill, the path box and the settings window are made of (`LookGlass`), the user's choices for it (`LookStyle`) and the Appearance page. `Shelf.swift`: files parked in that pill, dragging in and out, and the Shelf page. `RipplePage.swift`, `TapRipple.swift`, `RippleGPU.swift`: the tap ripple. `Theme.swift`: colors and shared parts (see [DESIGN.md](DESIGN.md)). `Updater.swift`: in-app updates. `Prefs.swift`: switches |
| `Sources/TapwiseFinder/` | The sandboxed Finder Sync extension (`TapwiseFinder.appex`): builds the right-click menu, draws the scissors badges and has the Go to Path button in Finder's toolbar. It asks the app to do the work |
| `Tests/TapwiseCoreTests/` | Swift Testing suites for gestures, the event tap, right-click rules, cut keys and updates |
| `App/` | `Info.plist` files for the app and the extension |
| `scripts/` | `build-app.sh` builds and signs `dist/TouchSnap.app` and `TouchSnap.zip`; `make-icon.swift` / `make-icns.sh` draw the logo |
| `docs/` | The website (GitHub Pages from `main:/docs`): the built front page (`index.html` and `app/`, never edit these), the help pages with `guide.css` and `guide.js` (plain HTML, edit them directly), the font, the logo and demo media; `brand/` holds the icon, banners and store images |
| `site/` | The front page's source, in React. Look at it while you work: `cd site && npm install && npm run dev`. Build it into `docs/`: `npm run build`, and commit both |

## How the pieces talk

```
trackpad frames ──▶ MultitouchSupport ──▶ TapwiseCore gesture machine ──▶ CGEventPost (clicks, drags)
keyboard / clicks ─▶ event tap (PressGuard) ─▶ press guard, Return/Delete in Finder, ⌘X→⌘C, ⌘V→⌥⌘V, Esc
Finder right-click ─▶ TapwiseFinder.appex ──(distributed notification, JSON)──▶ TouchSnap app ──▶ file actions
TouchSnap app ──(cutChanged: count; the paths in a private file)──▶ extension: scissors badges, "Paste N Items"
```

- The extension is sandboxed, so it never touches files itself. It sends a request; the app checks it (signed with a secret only the app and the extension can read, no system or `~/Library` paths except iCloud Drive and `CloudStorage`, terminals get folders only, never write inside packages) before acting. The same extension also runs inside other apps’ upload and save windows, so requests are accepted whichever app is in front.
- macOS shows no Finder Sync items on empty space in iCloud Drive or on files inside its folders. `CloudMenu` has its own event tap for right-clicks: when Finder is in front it asks Accessibility what is under the pointer, and only for an iCloud Drive item or folder does it drop the click and show the same menu. Any doubt leaves the click to Finder. It never blocks the keyboard tap.
- Cut and paste lets Finder do the move. ⌘X becomes ⌘C (the C key of the current keyboard layout) and TouchSnap reads the files from the clipboard. ⌘V becomes ⌥⌘V, Finder's own **Move Item Here**, so progress, name clashes and Undo are Finder's.
- A toolbar button can only show a menu, and a menu can't hold a text field. So Go to Path returns no menu and asks the app, which opens `PathBar`: a panel that takes the keyboard while Finder stays in front (`pathBarOpen` keeps the Finder keys off meanwhile). Finder adds the button the first time it sees the extension with one, and never again: switching the extension off removes it for good (`FXSyncExtensionToolbarItemsAutomaticallyAdded` in Finder's settings). ⌘G opens the box too: the key tap drops the key (`FinderKeys.opensPathBox`) and `showByKey` asks Finder for its folder. Not ⌘L, which is Finder's Rotate Left. With tabs, AppleScript's `front Finder window` is the first tab, not the one showing, so every script names its window by id: the window server's number for it (`frontWindow(of:)`). The extension gets no folder in iCloud Drive; then Finder is asked too. In other apps' open and save windows ⌘G (or Go to Path… in the right-click menu) opens the same box (`filePicker(of:)`, through Accessibility). Only macOS's own Go to Folder box can move such a window, so `PathOpener.inPicker` presses ⇧⌘G, waits for its text field, types the path and presses Return. `rcPathMatches` finds what a half-typed path may mean. `osascript` sets the front window's folder, so macOS asks for Automation once; a new tab is Finder's own ⌘T, because it can't be scripted.
- Only one copy of the extension answers Finder (a `flock` in its container), because macOS sometimes runs two after an update.
- In-app updates fetch `releases/latest` from GitHub. The download must be an HTTPS zip from github.com and carry TouchSnap's bundle id, a newer version, and a signature matching the running app's own designated requirement. Only then does it replace the app.

## Build and test

Needs the Xcode Command Line Tools (`xcode-select --install`).

```sh
git clone https://github.com/usmannoor90/touchsnap.git
cd touchsnap
swift test                 # gesture and event-tap tests; nothing is posted to the system
scripts/build-app.sh       # -> dist/TouchSnap.app and dist/TouchSnap.zip (ad-hoc signed)
```

Releases are built by GitHub Actions when a `v*` tag is pushed; see [RELEASING.md](RELEASING.md) and [CHANGELOG.md](CHANGELOG.md).

## Tuning

The timing and distance values are constants at the top of [Sources/TapwiseCore/Gestures.swift](Sources/TapwiseCore/Gestures.swift), each measured on real touches:

| Constant | Default | Meaning |
|---|---|---|
| `TAP_MAX_DURATION` | 0.30 s | Longest touch that still counts as a tap |
| `TAP_MAX_FINGER_TRAVEL` | 0.08 | How far a finger may slide during a tap (fraction of the pad). The cursor must not move either, which is the stricter test |
| `DOUBLE_TAP_MAX_GAP` | 0.38 s | Longest gap between the two taps of a double-click |
| `DRAG_ARM_WINDOW` | 0.14 s | How soon after a tap the finger must come back down to start a drag. Measured: quick tap-tap-drags land within 0.06–0.11 s, cursor moves after a click land after 0.17 s |
| `KEEP_DRAG_MAX_SECONDS` | 30 s | Longest a drag is kept going by its key with no finger on the trackpad |
| `MULTITOUCH_COOLDOWN` | 0.35 s | Taps are ignored this long after a scroll or other two-finger gesture |
| `TYPING_COOLDOWN` | 0.30 s | Taps are ignored this long after a key press (palm guard) |
| `PALM_MIN_SIZE` | 1.5 | A touch whose largest contact is bigger than this is a palm and never clicks. Measured: fingertips 0.5–1.3, palms 1.6–10.5 |
| `PALM_EDGE_MAX_DENSITY` | 0.5 | A touch that never gets denser than this is the faint edge of a palm, or a finger hovering beside a tap: it never clicks and is no second finger. Measured: fingertips 1.15–1.5, the lightest of a two-finger tap 0.79, palm edges 0.05–0.21, hovering fingers up to 0.30 |
| `LAST_FINGER` | 5 | macOS numbers each contact: 1 the thumb to 5 the little finger, higher the parts of a palm. A flat thumb gets a palm's number from its 3rd frame, though it is as small as a fingertip |
| `DOUBLE_TAP_MAX_FINGER_TRAVEL` | 0.10 | How far the finger may slide during the second tap of a double-tap |
| `MULTI_MIN_FRAMES` | 3 | Frames (8 ms each) with two contacts before a touch counts as two-finger |
| `RIGHT_TAP_MAX_DURATION` | 0.25 s | Longest two-finger touch that still right-clicks |
| `CARRIED_MOVE_SECONDS` | 0.25 s | How often a tap-drag sends its own moves once an app has started to drag something out (a file). macOS already sends one per screen refresh, and more than an app can handle pile up: the file trailed up to 1 s behind |
| `POINTER_SETTLE_SECONDS` | 0.003 s | A tap-drag's move waits this long, so it reads the pointer after macOS has moved it. Measured: 0.2–2.7 ms |
| `RIGHT_TAP_MAX_CENTROID_TRAVEL` | 0.03 | How far the midpoint between the two fingers may move during a two-finger tap |

`DOUBLE_TAP_MAX_GAP`, `DRAG_ARM_WINDOW` and `TYPING_COOLDOWN` are the standard values of settings the user can change: see [Sources/TapwiseCore/Choice.swift](Sources/TapwiseCore/Choice.swift). Diagnostics lists the ones that were changed.

## How it works

- **Raw touch data:** `MultitouchSupport.framework` (private) calls back on every trackpad frame with each finger's position on the glass.
- **Gesture state machine:** each touch is tracked from first contact until all fingers lift and classified by finger count, duration and how far the fingers and cursor moved: tap, double-tap, drag, right-click, or "not ours".
- **Synthetic clicks:** `CGEventPost` sends mouse down, up and drag events, with the click count set for double-clicks and held modifier keys copied on.
- **Event tap:** one tap sees real clicks (press guard), Finder keys, and TouchSnap's own clicks (to prove macOS still accepts them).

## Gestures in detail

| You do | You get |
|---|---|
| One-finger quick tap | Left click, instantly |
| Two / three quick taps in the same spot | Double-click (selects a word) / triple-click (selects a line or paragraph) |
| Hold ⌘ / ⇧ / ⌥ / ⌃ while tapping | Same as ⌘-click, ⇧-click, and so on (for example, ⌘-tap opens a link in a new tab) |
| Tap, then put your finger back down **right away** (within 0.14 s, a quick tap-tap rhythm) and slide | Drag. Lifting your finger drops it immediately |
| Tap-tap-drag in a screen-selection tool (screenshots, screen recording, an app’s “select an area”) | Draws the selection. These tools act on a click straight away, so there a tap holds the button for up to 0.25 s in case a drag follows |
| Press the trackpad down and move | Drag, handled by macOS, also released instantly |
| Tap, then touch again a little later (0.17 s or more) and move | Just moves the cursor. Nothing is dragged, so tapping a chess piece or a tab and then moving the cursor is always safe |
| Two-finger quick tap | Right-click |
| Two-finger scroll, pinch, swipes | Unchanged, handled by macOS |
| Pressing the trackpad down (a physical click) | Unchanged, handled by macOS. TouchSnap never adds a second click |
| Pressing the trackpad while a tap-drag is already in progress | Ignored. The drag continues until you lift your finger |

### Safeguards

- **Physical clicks are left alone.** If the trackpad is pressed during a touch, TouchSnap does nothing, so a click never counts twice (a checkbox won't toggle on and back off).
- **Palm guard:** taps within 0.3 s of a key press, or with a key pressed during the touch, are ignored, so resting your palm while typing doesn't move the text cursor. Touches the size of a palm, as faint as a palm's edge, or numbered as one by macOS never click, right-click or drag (see `PALM_MIN_SIZE`, `LAST_FINGER`). They are left out, not a reason to stop: a finger still taps, right-clicks and drags while a thumb or palm rests on the pad (`Gestures.fingertips`).
- **Scroll guard:** for 0.35 s after a two-finger gesture, one-finger taps are ignored, so lifting your fingers unevenly after a scroll doesn't click.
- **Phantom contacts ignored:** the trackpad sometimes reports a second contact for a frame or two as a finger lands. A touch only counts as two-finger after 3 frames (24 ms), so a tap never turns into a right-click.
- **Magic Mouse is skipped.** Only trackpads are used.
- **No stuck button:** a drag interrupted by sleep, quitting (also a force quit with `killall`) or a second finger always releases the button. If the trackpad stops reporting mid-touch, the touch is ended and the button released after 1 s.
- **Long drags:** if the keep-dragging key is down when the finger lifts, the button stays down (`Gestures.carriedSince`) and the key is checked every 20 ms. Releasing it, a second finger, pausing, sleep or `KEEP_DRAG_MAX_SECONDS` drops the item.
- **Press guard:** a real press during a tap-drag is intercepted, so it can't end or restart the drag.
- **Selection tools:** they cover the whole screen with a window above every app (macOS screenshots: layer 1498; Claude: 1000). A tap there sends the press at once but holds the release until `HELD_ARM_WINDOW` (0.25 s) passes, so a tap-tap-drag reaches the tool as one press and drag (`selectionOverlayCovers`, about 1.6 ms per tap). Our own held press reads as the button being down, so it must not count as a physical click.
- **Load-proof timing:** gestures are timed with the trackpad's own hardware timestamps at user-interactive priority, so a busy Mac can't turn a quick tap into an ignored long press.
- **Never slows your keyboard or clicks:** the event tap does no waiting and takes no locks; Finder checks run on a background thread. If macOS reports the tap as too slow twice within two minutes, TouchSnap turns the Finder keys off, and if it happens again it pauses the press guard for 10 minutes.
- **Self-healing:** after wake, or when the cursor moves but the trackpad sends no data, TouchSnap reconnects to the trackpad. If macOS silently drops the clicks TouchSnap posts, can't recreate its event tap, or keeps a stale "no Accessibility" answer, TouchSnap relaunches itself.
- **Double-click speed:** a tap clicks when your finger lifts, so the two clicks of a double-tap arrive 0.15–0.25 s apart. Finder ignores double-clicks slower than the system **Double-click speed**, so at the fastest setting double-tapping a folder rarely opens it. TouchSnap raises that setting to 0.5 s (the Windows default) if it is faster. Apps that were already open, including Finder, use the new value after they restart (`killall Finder`). Untick the menu item to leave the setting alone; change it back in System Settings → Accessibility → Pointer Control → Double-click speed.

## Limitations

- `MultitouchSupport` is a private Apple framework. A future macOS update could break it.
- TouchSnap handles only taps, drags and right-click. Scrolling, pinch and swipes stay with macOS.
- Tested on a MacBook Pro built-in trackpad with macOS 27.

## Debugging

```sh
/usr/bin/log stream --predicate 'subsystem == "io.github.usmannoor90.Tapwise"' --level debug
pluginkit -mAvvv -i io.github.usmannoor90.Tapwise.FinderExtension   # is the Finder extension registered, and where from?
killall TapwiseFinder                                                # Finder starts a fresh copy on the next right-click
```

Each right-click writes one line with its two contacts (number, place, size, density, when they landed). After a menu nobody asked for:

```sh
/usr/bin/log show --last 10m --predicate 'subsystem == "io.github.usmannoor90.Tapwise" AND eventMessage BEGINSWITH "right click"'
```

About → **Diagnostics** → **Copy** in the app gives the permission, event tap, click path and trackpad state for bug reports.

## Releasing

Follow [RELEASING.md](RELEASING.md): run `swift test`, add a `CHANGELOG.md` line, update the README for anything users see, bump `App/Info.plist`, tag `vX.Y.Z`. The Release workflow builds and signs `TouchSnap.zip`, publishes it with the CHANGELOG section as notes, and the Homebrew tap picks it up.
