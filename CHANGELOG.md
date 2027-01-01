# Changelog

All notable changes. Each version's section becomes its GitHub release notes
(see [RELEASING.md](RELEASING.md)). Versions follow [semver](https://semver.org).

## [Unreleased]
### Added
- **Settings backup** in About & Help: save all your switches, looks and the right-click menu in one file, and restore it on another Mac.
- About & Help has buttons for the website and for what is new in each version.
- [CONTRIBUTING.md](CONTRIBUTING.md): how to report a bug or send a change.

### Changed
- Website: new pages compare TouchSnap with BetterTouchTool, explain drag lock on a Mac, show how to remove TouchSnap completely, and hold texts and pictures for articles. The links at the end of the front page are sorted in five columns.
- Website and README: the official badges of MacBase, MacPip, SourceForge, Awesome and OpenSSF Baseline, as our own copies, so these sites don't see who visits. The website also has the one of Mac App Index. There they are stickers on a trackpad that you can drag around. A tap-drag on one only moves it; a click opens its page. On phones "Back to top" is no longer cut off.
- The website's share picture and the README banner show the Finder window in its real dark grey.

## [2.24.2] - 2027-01-01
### Changed
- Copy Diagnostics also says which Mac you have and how big its trackpad is, so a bug report tells us more.
- Every change is now tested on macOS 15 with an Intel chip and on macOS 27 too, not only on macOS 26. The open and save windows are opened there for real, and the settings window on the Macs with an Apple chip.
- A new version is only published when the tests pass on all of these Macs.
- Website: says honestly that nobody has told us yet how a Magic Trackpad works.

### Fixed
- Return and Delete in Finder could stop working for up to 5 seconds when Finder was busy, mostly on slower Macs. TouchSnap asks Finder again right away now.
- Intel MacBook Pros with two graphics chips: the tap ripple uses the one that needs less power.
- Cut and Paste Here on a whole drive, like a USB stick, moved everything off it. TouchSnap leaves drives alone now and says so.
- An update that needs a newer macOS than yours is no longer installed.
- macOS 13: the two-finger tap tile and the Prism ripple have an icon.
- TouchSnap said another copy was running when it only couldn't make a file in the Caches folder.

## [2.24.1] - 2026-12-31
### Changed
- Website: the menu opens when you point at it, and shows what TouchSnap does for the trackpad, Finder and the shelf, one after the other. Phones have a menu now too.
- Website: the size on disk is up to date, 17 MB.

### Fixed
- After Show or Hide Hidden Files, or after opening a new Finder tab with Go to Path, the next tap could act as if ⌘ was held.
- Website: with a file on the shelf, a link in the menu stopped halfway down the page.

## [2.24.0] - 2026-12-29
### Added
- Six ready looks for the window, the shelf and the Go to Path box: Clear Glass, Frosted Glass, Midnight, Aurora, Sunset and Deep Sea. **Use Everywhere** gives all three the same look, and Undo takes it back.
- In a gradient, each color has its own opacity.

### Changed
- The Go to Path box grows out of its button and goes back into it when it closes. Going into a folder and out of it turns the list like a page, the mark glides from row to row, and a wrong path shakes. You can type at once, as before.
- The settings window moves too: pages, colors, tiles and looks change smoothly. With Reduce Motion on in macOS, things only fade.
- The Appearance, Shelf and Go to Path pages now have the same look settings in the same order, with a live picture on top.
- Liquid Glass is Apple's own glass now, Clear or Frosted, without a gray shade under it. This replaces **Center**. Opacity shows only when there is a color to make thinner. The colors you picked stay.
- Go to Path says what is wrong with a path that leads nowhere, for example: There is no “Photso” in “Documents”. It also lists what is in the last folder that is there. Return opens nothing by itself then, so a wrong path no longer leads somewhere else.
- The Go to Path box follows your Mac's light and dark mode when it has no color, and the page behind it no longer shines through at its edge. A color you picked stays as it is.

### Fixed
- The Right-Click Menu page opens without a short wait.
- After you pick another color, the ring no longer stays around a ready look that isn't yours any more.

## [2.23.1] - 2026-12-28
### Fixed
- ⌘G (Go to Path) in other apps' open and save windows also works while you are typing in the name or search field. A save window starts in its name field, so there it did nothing.
- Settings window: only the name of the open page is bold in the list. The name of the page you left could stay bold too.
- Website: while the 3D Mac was still loading, the headline of the front page and the first step stood side by side. Now everything is in its place from the start.
- Website: in a small window, or on a tablet held sideways, the words on the front page no longer run over the 3D MacBook.

### Changed
- The source of the website's front page is no longer in this repository. The finished pages are still in `docs/`, and the app stays open source.
- README: a new picture at the top, in the same calm look as the website.
- Website: search engines now get the same questions and answers as the front page shows.
- Website and README: the film of the Try It page shows today's settings.
- README and website: the films of cut and paste, the right-click menu and Go to Path have the blue desktop and the neutral gray of today's app.

## [2.23.0] - 2026-12-28
### Added
- Opacity: a slider for how see-through a color is, from nearly clear to solid, for the TouchSnap window, the shelf and the Go to Path box. Without a color it goes down to 0% for the window and the Go to Path box, so nothing dark is left behind the words. It takes the place of Darkness, also works for a gradient, and the colors you picked before look the same.

### Changed
- A calmer settings window and menu, like the website: neutral gray instead of green, bigger titles, and new drawings on a blue desktop with a silver trackpad. The menu reads better over a bright window. Green now only shows what is on or done, and the moment a tap works. Every style, color and other choice stays as you set it.
- Website: a new front page. A MacBook in 3D plays recordings of TouchSnap and turns to each part as you scroll, you can feel the half-second drag delay next to a drag without it, and the shelf works in the page. Small films show how to install it. New parts show what the delay adds up to in a year, all six gestures, five Finder jobs with and without TouchSnap, what leaves your Mac, and how small the app is. The bottom shows where TouchSnap is listed.
- Website: the help pages show the short answer as a picture, list what is on the page, play films of the app, and link to the other guides.
- Website: calm, neutral colors, on the help pages and in the picture shown when you share a link. Green is for the logo, Download and the moment a tap or a drop works.
- Website: no page loads fonts from Google anymore, and the front page no longer asks GitHub for the newest version.

## [2.22.2] - 2026-12-27
### Fixed
- Tap-tap-drag selects text in Safari properly. The selection could stop after a letter or two, because Safari was also told that no button was down.
- Tap-tap-drag in Mission Control no longer fails now and then. TouchSnap sometimes didn’t notice that Mission Control was open, so the first tap closed it.
- It should now work in Mission Control and App Exposé before macOS 27 too. TouchSnap only knew how they look on macOS 27.
- On the Desktop, you can tap a file and then tap-tap-drag it right away. Before, Finder let go of it, or the file opened. A double-tap there now opens a moment later, because TouchSnap first waits to see if you drag.
- The shelf opens only while files are really being dragged.

## [2.22.1] - 2026-12-27
### Fixed
- The right-click menu uses much less memory. It sent Finder every app’s icon in 32 sizes, up to 1024 pixels; it now sends only the two small ones it shows, and the menu is ready faster.
- TouchSnap no longer keeps the memory of its settings, menu and boxes for the rest of the day. It starts again in the background, which takes about two seconds: ten seconds after you leave the Mac alone if the settings were open, five minutes after the menu, Go to Path, a cut or the shelf. It waits while something is cut, on the shelf or being moved.
- The right-click menu’s hidden files item is now called “Show or Hide Hidden Files”. It could say “Show” while they were already showing, for example after you pressed ⌘⇧. yourself.
- Resetting the ripple, all settings or the right-click menu also forgets the color you made yourself there.

### Added
- Website: a [privacy and terms page](https://usmannoor90.github.io/touchsnap/privacy/) says what the app and the website send, and what stays on your Mac.
- A [security page](https://github.com/usmannoor90/touchsnap/blob/main/SECURITY.md) says how to report a security problem privately.

## [2.22.0] - 2026-12-26
### Added
- **Go to Path, a button in Finder’s toolbar.** Click it, or press ⌘G in Finder, and a small glass box opens with the path of the folder you are in, already selected. Click the button or press ⌘G again to close it. Type or paste another path and press Return: a folder opens in the same window, a file opens in its app. Matching folders and files show as you type, in a list you can scroll: ↑ and ↓ choose one, → or the arrow beside a folder shows what is in it, ← or the round arrow goes back out, Tab fills it in. Right-click one (or press ⌃Return) for your own right-click menu: Copy Path, Cut, New File, your apps. The buttons open a folder in a new tab (⌘Return) or a new window (⇧Return), show a file in Finder (⌘Return), or open either in another app. Quotes, `~`, `file://` and Terminal’s `My\ Folder` all work. If nothing is there, the box stays open and says so. It comes with the Right-Click Menu; if you don’t see the button, drag **Go to Path** in from Finder’s **View → Customize Toolbar…**. The first time, macOS asks whether TouchSnap may control Finder: that is what opens the folder in the same window. If you say no, it opens in a new one.
- **Go to Path in upload and save windows too.** In any app’s open or save window, press ⌘G, or right-click and choose **Go to Path…**. Pick or paste a path and press Return: the window goes to that folder, or selects that file, and you click Open yourself.
- **A Go to Path page in the settings.** Try the box there, switch ⌘G off, choose where Return opens a folder (this window, a new tab or a new window), whether the list shows files too, and how big it is. The box has its own look with a live picture: Liquid Glass, blur, a gradient or solid, in any color.

## [2.21.1] - 2026-12-25
### Fixed
- Shelf: when a new screenshot you drop on it can’t be copied to your Desktop (the disk is full, or macOS doesn’t let TouchSnap use the Desktop), it now says so and asks you to drag it out. Before, it said “Kept”, and macOS later deleted the picture.
- TouchSnap could, very rarely, crash while quitting or pausing.

## [2.21.0] - 2026-12-25
### Added
- **The TouchSnap window is Liquid Glass too:** clear glass from edge to edge that bends what is behind it, with the list and the page on two panels of their own so every word reads. Its look is yours (TouchSnap window → Appearance): Liquid Glass, Blur, Gradient or Solid, without a color, in black, eight other colors or your own, with the same Darkness, Direction and **Center** settings as the shelf. The window changes at once as you pick. For a plain page, choose Solid without a color. Without a color it follows your Mac’s light or dark mode; the colors are dark, so the text turns light on them.

### Changed
- Website: the glass is clear in the middle now, without the tint. Only the bar at the top stays soft, so its words read over the page.
- On macOS before 26 the shelf’s Center setting is gone: it did nothing there. With Increase Contrast on, the look settings say why the shelf stays black.

### Fixed
- The shelf and the ⌘X pill go back to their place at once when you plug in a screen, change the resolution or move the Dock. Before, they waited for the next app switch.
- If the shelf changes while you are dragging it, it no longer stays in the wrong spot until the next drag.
- Website: it no longer keeps the glass it made for old window sizes, and the settings pictures, taken again with the new window, are 3 to 8 times smaller.

## [2.20.0] - 2026-12-25
### Added
- **Choose where the shelf opens** (TouchSnap window → Shelf → Where it opens), for when another app uses the notch or you want it closer. **Top of the screen** is as before. **Side bar** sits at the edge of the screen; drag it up, down or to the other side. **Floating pill** goes wherever you drag it and remembers the spot. All three work the same, and the ⌘X pill opens in the same place.
- **Choose how the shelf looks** (Shelf → How it looks): Liquid Glass, Blur, Gradient or Solid, in black, eight other colors, your own, or no color at all for clear glass. A gradient has two colors and a direction; glass and blur can be darker, and glass without a color has a **Center** setting, from fully clear to frosted. A live shelf on the page shows each change at once. The ⌘X pill looks the same.

### Changed
- The pill and the shelf are real Liquid Glass now, Apple’s see-through material on macOS 26 and later. What is behind them bends at the edges like in a lens, and is soft and darker behind the words, so they read over a white page too. The notch melts into the glass. On older macOS it is frosted.
- Website: the bar, buttons and small panels are Liquid Glass too. Their edges bend what is behind them in Chrome and Edge; other browsers show clear glass with the same bright edges.
- The website has a help page on selecting files from different folders, with ways that need no app.

## [2.19.0] - 2026-12-25
### Added
- **Shelf**, a place to collect files from different folders and drag them into any folder or app, like Mail or a website. Start dragging files and a place to drop them opens at the top of the screen. Let go there, open another folder or app, and drag out one file or all of them. The files stay in their folder until then. In Finder they move, as with any drag; hold ⌥ to copy. The shelf says which one it was. A file Finder doesn’t move stays on the shelf. A new screenshot dragged from its small preview is first saved on your Desktop, because macOS would soon delete it. The shelf stays open with your files until you take them out or make it small. It is off at first: switch it on in the TouchSnap window → Shelf.

### Changed
- Website and README: the share pictures and banner show the water ripple from 2.18, and the pictures of the settings window are new.
- The website has a help page on adding New File to Finder’s right-click menu, with ways that need no app.
- The pill under the notch is made of glass now: black at the notch, clear further down. With Reduce Transparency or Increase Contrast it stays black. On macOS 13 to 15 it is frosted.
- Taps work while your thumb or palm rests on the trackpad. They were ignored before.

### Fixed
- Dragging after a double-tap: the pointer no longer jumps back and forth, and a file no longer trails behind it once it leaves Finder.
- A one-finger tap no longer opens the right-click menu while your palm rests on the trackpad, or another finger hovers just above it.
- A touch no longer clicks if you press a key during it.
- The pill grows out of the notch without a small jump.
- The clear edge around the pill no longer catches clicks meant for the window under it.
- ⌘X and ⌘V in Finder do the right thing while a TouchSnap message is open. ⌘X only copied then, and ⌘V could move a file you had just copied.
- On a Mac without a trackpad, the Finder keys work right after TouchSnap starts. They came half a minute late.
- Right-Click Menu: a second choice made while TouchSnap is still starting no longer loses both.
- Turning “Show what’s cut at the top of the screen” off or on works at once, also while something is cut.
- Return and Delete in upload and save windows could, very rarely, crash TouchSnap.
- Return and Delete no longer stay off in an upload or save window that was slow to open.
- After using a mouse for long, taps could stay dead for up to 10 minutes. It is 1 minute at most now.
- Paste Here from a locked file or a drive that can’t be changed says that the copy worked and the original is still there. It said the move failed.
- New File and New Folder no longer wait for a long Paste Here to finish.
- When a long Paste Here ends, Finder no longer comes to the front while you work in another app.
- The scissors on cut files come back after Finder restarts.
- Right-Click Menu: an app you add shows its options at once, with Remove, also when it can’t open the sample folder or notes.txt. Apps like Preview seemed not to be added, and couldn’t be removed.
- Right-Click Menu: “Add an app…” lists each app once. Microsoft Edge could show three times, and two of them stopped working after its next update.
- Paste Here no longer says a file was copied when another file took its name at the last moment.
- The website’s drag demo rests while it is off screen.

## [2.18.3] - 2026-12-24
### Fixed
- General and About & Help open from the sidebar again while they show a badge.
- Right-Click Menu: Show Hidden Files works on French, Belgian and other keyboards where “.” needs Shift.
- Lifting a resting finger no longer clicks when the trackpad had gone quiet under it.
- With an external mouse, TouchSnap no longer reconnects to the trackpad every half minute.
- The Finder menu no longer goes missing for a while after the Mac’s clock is set back.

## [2.18.2] - 2026-12-24
### Fixed
- If macOS paused the Finder keys, turning one of their two switches off and on brings both back. The other one stayed off while its switch said On.

### Changed
- Website and README: the Try It clip and animation show the new ripples from 2.18.
- Right-Click Menu: the Reset to Defaults question says your whole icon look goes back, not only its colors.

## [2.18.1] - 2026-12-23
### Changed
- Right-Click Menu: Reset to Defaults asks first, because it also deletes your own New File types and icon colors.

### Fixed
- After its menu was opened once, TouchSnap kept refreshing it while it was closed, which used battery all day.
- Opening the TouchSnap window again while it was open made it small again. It keeps your size now.
- Adding an app to "Open in" that is already there no longer adds it twice.
- Website: on a phone, a swipe that starts on the icon, a demo or the practice trackpad scrolls the page.

## [2.18.0] - 2026-12-23
### Changed
- Tap Ripple: all eight animations are redrawn to move like real things. Water has weight and light on its waves, the glass drop jiggles as it lands, sparks fly and fall, bubbles rise and pop, and no two taps look the same.
- A ripple finishes on its own when you tap somewhere else, instead of vanishing.
- The ripples on the status card, in the menu and on the website slow down and settle the same way.

### Fixed
- Tapping quickly in different places could flash the last ripple where the new one starts.

## [2.17.1] - 2026-12-23
### Fixed
- After a password box took over the keyboard, the next Return, Delete or letter typed in another app could act as a Finder shortcut.
- Holding ⌘X a little too long could cancel the cut, so ⌘V copied the files instead of moving them.
- When Paste Here can't move a file (the drive is full, or the folder is locked), the file stays cut, so you can paste it somewhere else.
- New File, New Folder and Paste Here pick a free name when a broken link already has the name. A broken link can be cut and moved too.

## [2.17.0] - 2026-12-23
### Added
- Right-Click Menu: choose how TouchSnap's icons look in Finder's menu. Plain lines without a background (thin, regular or bold), a tile, a circle or no icons; white, black, eight colors, a different color for each item, or any color of your own, also for a single item.

### Changed
- The icons in Finder's menu are no longer green tiles: they match the menu's own text, light or dark, until you choose otherwise.
- The website and README show the new look: a new Try It clip with ripples, and new share pictures.

## [2.16.0] - 2026-12-23
### Changed
- A new look in the icon's green and cream, for light and dark mode, with Liquid Glass on macOS 26 and later. The app no longer follows the Mac's accent color.
- Each settings page starts with its controls. The how-to steps moved behind the ? by the title, and finished setup takes one line on General.
- The menu bar menu shows the status on a green card with a Pause button, and the quick switches as tiles. With Full Keyboard Access or VoiceOver on, they stay plain menu items.
- Try It shows what TouchSnap saw next to the board.
- In Right-Click Menu, an item's arrows and × show when you point at it or select it.
- The pill opens and closes without the bounce.
- Demos show the gesture and what the Mac does with it, side by side. They play twice, then rest; point at one to play it again. Keys and Cut & Paste have demos too.
- Shorter explanations, and "Raise double-click speed" is now "More time for double-clicks".
- A fresher green: livelier in light and dark, on mint-white pages, with cream kept for the trackpad. The app icon matches.
- The status card is green glass that ripples when you tap.
- The menu explains the switch you point at, and says what changed when you click one. Start at login no longer closes the menu.
- The website has the same green glass, and ripples wherever you click or tap.
- A ring spreads on the Try It board where you tapped.
- Each gesture has its own ripple in the green glass: a tap spreads out, a double-tap sends two, a two-finger tap makes two that cross, and a drop closes in.
- The light in the glass follows your day: warm in the morning, bright at noon, amber in the evening, moonlit at night. The website does the same.
- New Tap Ripple page: show a ripple wherever you tap on the Mac, your way. Pick from eight colors, a new color with every tap or any color of your own; eight animations, from water, prism and aurora, drawn by the graphics chip at your screen's full refresh rate, to rings, glass drop, spark, bubbles and glow; and its size, speed, thickness and strength. It is off at first, with a pad to try it.

### Fixed
- A tap on some parts of TouchSnap's own window could crash it.
- TouchSnap's icons in Finder's right-click menu were black and hard to see in dark mode. They are now green tiles that match the app.
- Help text has more contrast, and follows Increase Contrast.
- Switches in the menu say On or Off, and the status has its own symbol, so nothing depends on color alone.
- The pill's small buttons are easier to hit.
- The Right-Click Menu page's sample window and menu items work from the keyboard and VoiceOver.
- VoiceOver says what TouchSnap saw on the Try It board.

## [2.15.0] - 2026-12-23
### Added
- The website has a help page on opening files with Return and going back with Delete in Finder.
- TouchSnap looks for a new version once a day and shows it in its menu and in the window's sidebar. Nothing installs by itself, and you can switch this off in About & Help.
- The pill says "Moving…" while right-click Paste Here moves files, so a big move to another drive no longer looks like nothing is happening.
- Try It says why taps are off (paused, or a missing permission) and has a button to fix it.
- If a macOS update breaks trackpad access, TouchSnap says that macOS isn't supported yet and offers to check for an update, instead of "No trackpad found".

### Fixed
- Tap-tap-drag moves windows in Mission Control and App Exposé. The first tap used to pick the window and close the view.
- Check for Updates no longer says "up to date" when it couldn't read GitHub's answer or the new version's download isn't ready.
- The Finder right-click menu switch no longer shows on when macOS left it off; it says so and opens System Settings.
- General says "You're all set" only while taps really work, not while paused, with no trackpad or with Tap to click switched off.
- Quitting during a big Paste Here move waits for it without freezing.
- Taking away TouchSnap's permission while it runs should no longer be able to block clicks and typing: it stops listening to them at once.
- Delete and Return work normally in Spotlight, Raycast and Alfred when they open over an upload or save window.
- Every right-click item says so when TouchSnap can't use it in a system folder. Cut, Open in and Show Hidden Files did nothing there.
- Quitting TouchSnap ends a cut, so Finder no longer keeps the scissors badges and a Paste Here that does nothing.
- If the right-click menu's settings can't be saved, TouchSnap says so, and a damaged settings file is kept instead of overwritten.
- Right-click Cut and Open in are left out with more than 1,000 items selected, instead of only beeping. ⌘X still works.

## [2.14.0] - 2026-12-21
### Added
- In other apps’ upload and save windows, Delete goes back, and in upload windows Return opens the selected folder, like in Finder.
- The website has a help page on cutting and pasting files in Finder.

### Changed
- The website tells search engines its name, a shorter title and which picture to show, so results read "TouchSnap".

## [2.13.1] - 2026-12-21
### Fixed
- A hidden menu bar icon comes back while a setup step is undone, such as a missing permission, so its warning shows.
- If a macOS update changes the trackpad functions TouchSnap uses, it now says so in Diagnostics instead of crashing at every launch.

### Added
- The website has a help page on why a Mac keeps dragging after you lift your finger, and every way to fix it.

## [2.13.0] - 2026-12-20
### Added
- "Show TouchSnap in the menu bar" on the General page: turn it off to hide the hand icon. TouchSnap keeps working; open it again from Applications to get its window back.
- The README explains the blue icon macOS 27.3 adds to the menu bar.

## [2.12.1] - 2026-12-19
### Fixed
- In iCloud Drive, the file or folder you right-click is now highlighted, so you can see what TouchSnap's menu will act on.
- An app's own iCloud Drive folder (like TextEdit) cut with ⌘X is no longer moved by Paste Here, so the app keeps its files.
- Quitting or updating TouchSnap now waits for a Paste Here move to finish, so it can't leave half a file on another drive.
- Delete (go back) and Show Hidden Files press the right keys on Dvorak and other layouts. On keyboards where [ needs Option, such as German, Delete in Finder is left alone.
- ⌘X cuts files again on the "Dvorak – QWERTY ⌘" keyboard, where it opened Get Info instead.
- The pill says that ⌘V only copies when ⌘X and ⌘V are off or TouchSnap is paused, stays up for a new cut when an earlier Paste Here finishes, and stays hidden when you turned it off.
- With TouchSnap's right-click menu off, it no longer touches right-clicks in iCloud Drive.

## [2.12.0] - 2026-12-19
### Added
- The right-click menu now works in iCloud Drive. macOS leaves TouchSnap's items out there, so TouchSnap shows its own menu with the same items, and "Finder Menu…" at the end opens Finder's. Hold ⌥ to go straight to Finder's menu.

### Fixed
- The right-click menu no longer disappears from Finder after an update. TouchSnap stopped its own new Finder extension, and Finder didn't start it again.
- A long drag no longer drops early if you scroll or move the cursor with a mouse while no finger is on the trackpad.
- The choices under Customize are never greyed out. "Ignore taps while typing" also affects two-finger right-clicks, but couldn't be changed with Tap to click off.
- After right-click Paste Here, the pill no longer says ⌘Z undoes the move. Finder can only undo a move made with ⌘V.
- Right-click Paste Here keeps an app's or package's extension when the name is taken: "Notes 2.app", not "Notes.app 2".
- The double-click speed switch now says that turning it off keeps the 0.5 s, and the README says where the right-click menu may not show (Dropbox and other synced folders).

## [2.11.0] - 2026-12-19
### Added
- Long drags: hold fn while you tap-tap-drag and lifting your finger no longer drops the item. Put your finger back down to carry on, and let go of fn to drop. Pick another key or turn it off on the Dragging page.
- Choices on the Tapping and Dragging pages: double-tap speed, how long taps are ignored after typing, and how quickly a drag must follow the tap.
- Reset to Defaults on the General page puts every switch and choice back. Start at Login and your right-click menu stay as they are.

## [2.10.0] - 2026-12-18
### Changed
- New app icon: a hand tapping a trackpad, in TouchSnap green.
- The website shows the icon in 3D beside the headline: drag to turn it, click to tap. When left alone it shows a tap, a double tap and a tap-tap-drag.

### Fixed
- Right-click New File, New Folder and Paste Here in a system folder (such as /tmp) now say why nothing happened, instead of doing nothing.
- The Homebrew command on the website works again: it now trusts the tap before installing, as newer Homebrew requires.
- Links to the website now show a large preview picture when shared.
- The website's drag demo starts playing again by itself 3 seconds after you stop using it.
- The website and README say exactly when TouchSnap goes online (only when you check for updates), which macOS setting delays taps, and why macOS warns you on first open.

## [2.9.2] - 2026-12-18
### Fixed
- The small cut pill no longer shows over full-screen apps, such as a video.
- A frozen app under the cursor no longer stops a tap on a selection from holding it, for up to 6 seconds.

## [2.9.1] - 2026-12-18

### Changed
- While files are cut, the pill stays on screen in every app, small, as a reminder; in Finder it opens full size.
- Website and README: new full-resolution recordings cropped to the action, fresh Retina screenshots of every settings page (Try It added), and new README GIFs.

### Fixed
- The cut pill shows on the desktop you're on. Before, it could stay on the desktop where you cut the files.

## [2.9.0] - 2026-12-18

### Added
- The cut pill grows out of the notch and shrinks back into it on a spring, like the Dynamic Island, and can be made small, showing just how many items are cut, so it hides less of the window below. Click it to open it again. A new setting, **Open the pill full size**, picks how it starts (full size by default).

## [2.8.8] - 2026-12-18

### Changed
- The website shows each feature as a live demo, with new Retina recordings of taps, Cut & Paste and the right-click menu.

### Fixed
- New File, New Folder and Paste on the Desktop no longer open a Finder window of the Desktop folder.
- ⌘X, ⌘V and Esc work on the Desktop too: the pill drops from the notch and files move like in Finder windows.
- Tap-tap-drag on a selection moves all of it: several files on the Desktop, rows in lists like Mail and Notes, and selected text. Before, the first tap kept only the item under your finger.

## [2.8.7] - 2026-12-18

### Changed
- TouchSnap uses about half as much CPU when idle: the menu-bar icon is redrawn only when it changes, not every 2 seconds.

## [2.8.6] - 2026-12-18

### Changed
- Get Started and General are now one page, **General**, at the top of the sidebar: the setup steps, whether TouchSnap is working, Pause and Start at Login. While setup isn't finished its steps come first.

### Fixed
- Cut a file with ⌘X, then copy another with ⌘C and paste it right away: ⌘V now copies, as it should. Before, a quick ⌘V could still move instead, so no copy was made.

## [2.8.5] - 2026-12-18

### Fixed
- Tap-tap-drag now draws in screen-selection tools, like the macOS screenshot tool (⌘⇧5), screen recorders and Claude's area selection. Before, they only saw the first tap. Taps everywhere else stay instant.

## [2.8.4] - 2026-12-17

### Changed
- Right-Click Menu page: the button that opens System Settings is now called “Turn On in System Settings…”, and the page says the menu also works in upload and save windows. The README and website are updated to match.

## [2.8.3] - 2026-12-17

### Added
- The right-click menu now works in other apps’ upload and save windows, such as a browser’s “Choose file” window: New File, New Folder, Show Hidden Files, Open in, Copy Path and Cut and Paste. New items appear right in that window, without opening Finder.

## [2.8.2] - 2026-12-17

### Added
- A **Support TouchSnap ☕** button on About & Help, and links on the README, website and GitHub page, to [Patreon](https://www.patreon.com/TouchSnap). TouchSnap stays free; nothing is locked.

### Fixed
- Finder no longer shows TouchSnap’s right-click items twice. And after you used a browser’s upload window, Finder could show none of them; it now always does.
- TouchSnap’s items no longer appear in other apps’ upload and save windows, where they did nothing. Press ⌘⇧. there to show hidden files.

## [2.8.1] - 2026-12-17

### Changed
- Check for Updates moved from the General page to About & Help, next to the version number.

### Fixed
- A palm resting on or brushing the trackpad no longer clicks, right-clicks or starts a drag. TouchSnap now ignores touches as large as a palm, and the faint edge of one, using sizes measured on a MacBook trackpad. Fingertip taps, light or firm, click as before.
- If TouchSnap is force-quit (for example with `killall`) in the middle of a tap-drag, it lets go of the mouse button first, so the button never stays held down.

## [2.8.0] - 2026-12-17

### Changed
- LiftDrop is now **TouchSnap**. Another Mac trackpad project already used the LiftDrop name. Check for Updates moves you over by itself: the app renames itself to TouchSnap.app and keeps your settings, permission and Start at Login. The GitHub repo, website and Homebrew cask are now `touchsnap`. GitHub links redirect; the website moved to usmannoor90.github.io/touchsnap.
- The window has one job per page, under three headings: Trackpad (Tapping, Dragging, Right-Click, Try It), Finder (Keys, Cut & Paste, Right-Click Menu) and TouchSnap (General, About & Help). Every page starts with what it's for and a short "How to use it".
- New **Get Started** page: the setup steps as a checklist, each with a button that opens the right place in System Settings. The sidebar counts the steps left, so a missing permission shows from every page; the orange banner is gone.
- The website and README follow the same groups, with how-to steps for each feature and new screenshots.

## [2.7.0] - 2026-12-17

### Changed
- On macOS 27.3 and later, the setup step, menu and README call the permission by its new name, System & App Protection Override. That release renamed it, and the list now called Accessibility only takes screen readers and similar tools, where LiftDrop can't be added. The Open Settings button already went to the right place.
- The LiftDrop window has three pages instead of six: Trackpad (gestures, double-click speed and the Try It board), Finder (Return and Delete, cut and paste, the right-click menu) and LiftDrop (status, Start at Login, updates, Diagnostics). It reopens on the page you used last.
- Anything macOS needs from you shows at the top of every page, with a button that fixes it.
- The window works with VoiceOver and the keyboard, and the gesture demos hold still when Reduce Motion is on.

### Docs
- README troubleshooting: to fix Start at Login after the Tapwise rename, switch it off and on first; the Tapwise.app shortcut is only the fallback.

## [2.6.2] - 2026-12-17

### Fixed
- LiftDrop no longer treats the /Applications/Tapwise.app shortcut (the README's fix for Start at Login after the rename from Tapwise) as an old copy. Before, starting LiftDrop moved the shortcut to the Trash and switched off the Finder right-click menu. If that happened to you, update, open LiftDrop, then make the shortcut again.

### Tests
- The Finder-keys speed test allows 50 ms instead of 5, so a busy GitHub runner no longer fails it.

### Docs
- README troubleshooting: Start at Login doesn't work if you turned it on before the rename from Tapwise, and the one-line fix.
- RELEASING.md no longer says releases are ad-hoc signed and need Accessibility re-allowed: every release uses the same certificate, so the permission stays.

## [2.6.1] - 2026-12-17

### Security
- The Finder menu's requests no longer carry the secret itself, which any app could listen for and copy. Each request is now signed with it and works once, within 10 seconds, so a copied request is useless.
- When you cut files, other apps no longer hear their names: the broadcast says only how many, and the Finder extension reads which ones from a file only it can open.

### Fixed
- After an update, the old Finder extension is restarted, so the right-click menu keeps working without restarting Finder.

## [2.6.0] - 2026-12-17

### Fixed
- ⌘X in Finder with nothing selected no longer marks files you copied earlier as cut, so ⌘V can't move them by surprise. LiftDrop now waits for Finder's own copy, up to a second.
- Quitting LiftDrop while it was reconnecting to the trackpad could crash it.
- When Finder keys turn themselves off because macOS found them slowing typing, the menu now says so, and Diagnostics too.
- Updates no longer leave their download behind in the temporary folder.
- On a Mac with only a Magic Mouse, LiftDrop looks for a trackpad every 5 seconds instead of every second.

### Security
- The Finder menu's requests now carry a secret only the Finder extension can read, so other apps (sandboxed App Store apps included) can no longer ask LiftDrop to move, create or open files. The first start of this version restarts the Finder extension once to pick it up.

### Docs
- Website: a trackpad playground (every gesture, felt as LiftDrop or as macOS, with a log and a waiting-time meter), a menu builder for the Finder demo, ⌘-click to cut several files, a What's new strip read from the latest release, clips that load only when on screen, and full keyboard use of every demo.
- Website colors: dark emerald, olive green and cream beige, in light and dark mode.
- README rewritten to be quick to read: short sections, each feature with its clip, install in three steps, and help, troubleshooting and FAQ in click-to-open sections. The full gesture table and the safeguards moved to DEVELOPERS.md.
- Website redesign: a big headline, the drag demo on a trackpad-like stage, Bricolage Grotesque and Instrument Sans type, Mac aluminium and graphite colors in light and dark.
- README and website: screen recordings of cut and paste and of the right-click menu, and screenshots of every page of the LiftDrop window.
- README: quick links, a Cut and paste section with pictures of the pill, and a Feedback link. Developer material moved to the new DEVELOPERS.md (layout, how the pieces talk, build, tuning, debugging, releasing).
- Website: the Finder demo now does ⌘X / ⌘V / Esc with the cut pill, and links to DEVELOPERS.md.

## [2.5.2] - 2026-12-16

### Fixed
- The right-click menu could show every item twice after an update, when macOS ran two copies of the Finder extension. Now only one copy answers.

## [2.5.1] - 2026-12-16

### Changed
- Cut a lot of files? Click "+N" in the cut pill to see every cut file in a scrolling list, each with an × to leave it where it is.

## [2.5.0] - 2026-12-16

### Changed
- The cut pill lists each cut file as its own card with a preview and an ×, so you can take one file out of the cut. More than four show as "+N".
- **Esc cancels the cut** while you're in a Finder window (it still ends a rename as usual).

## [2.4.1] - 2026-12-16

### Changed
- The cut pill shows previews of the cut files, appears only while Finder is in front, slides out of the notch, and turns into a green "Moved" check after you paste.

## [2.4.0] - 2026-12-16

### Added
- **⌘X and ⌘V move files in Finder.** ⌘X cuts the selection, ⌘V moves it into the folder you're in; Finder does the move, so ⌘Z undoes it. Renaming and searching keep normal text cut and paste. Works with any keyboard layout.
- Cut files show a **scissors badge** in Finder, and a **pill at the top of the screen** (under the notch) names what's waiting, with × to cancel.
- **Cut and Paste** section on the Right-Click page: switch the keys and the pill on or off, and see or cancel what's cut.

## [2.3.0] - 2026-12-16

### Added
- **Show Hidden Files** in the Finder right-click menu (on empty space by default): shows or hides hidden files instantly, like ⌘⇧. , and reads "Hide Hidden Files" while they're showing.
- Updates inside the app: About → Check for Updates shows what's new, then **Update and Restart** downloads the new version, installs it only if it is signed by LiftDrop, and relaunches. Settings and the Accessibility permission stay.

## [2.2.0] - 2026-12-16

### Changed
- Tapwise is now called **LiftDrop**. Your settings and the Accessibility permission carry over. The first time LiftDrop opens it quits the old Tapwise and moves Tapwise.app to the Trash. Homebrew: `brew uninstall --cask tapwise && brew install --cask usmannoor90/tap/liftdrop`.
- New website at https://usmannoor90.github.io/liftdrop/: try the drag delay, tap to click and the Finder right-click menu live on the page.

## [2.1.0] - 2026-12-16

### Added
- Right-click menu in Finder (Right-Click page): New File, New Folder, Cut and Paste Here, Copy Path, Copy Name and Open in any app, on every drive. Edit the menu in a sample Finder window. Off until you turn it on.
- Demo of real taps in the README and on the website.
- Install with Homebrew: `brew install --cask usmannoor90/tap/tapwise`.

## [2.0.2] - 2026-12-13

### Fixed
- macOS no longer asks you to allow Tapwise in Accessibility again after every
  update: releases are now signed with the same certificate each time. (One
  last time after installing this version: remove Tapwise with "-" and add it
  again.)
- The setup checklist explains what to do when Tapwise looks switched on in
  Accessibility but still doesn't work.

## [2.0.1] - 2026-12-13

### Changed
- The Tapwise window uses the native macOS grouped settings layout, so it
  takes on the system look, including Liquid Glass on macOS 26 and later, and
  follows light/dark mode and your accent color.
- Release builds are made with the macOS 26 SDK.

### Note
- macOS asks you to allow Tapwise in Accessibility again after updating:
  System Settings > Privacy & Security > Accessibility, remove Tapwise with
  "-", open Tapwise and allow it.

## [2.0.0] - 2026-12-13

First release of **Tapwise**, a native macOS menu-bar app.

### Added
- Instant tap to click, double/triple tap, tap-tap-drag that releases the
  moment you lift, two-finger tap to right-click, Windows-style Finder keys
  (Return opens, Delete goes back), and a raised double-click speed so
  double-taps open folders.
- Tapwise window: setup checklist that updates live, animated demo of each
  gesture next to its switch, a "Try It" chess board that shows what Tapwise
  understood, and diagnostics with a Copy button.
- Menu-bar menu with status and last gesture, one-click fixes for missing
  permission or conflicting macOS settings, quick switches, Pause, Start at
  Login.
- Safety: physical clicks never doubled, palm and scroll guards, phantom
  contacts ignored, Magic Mouse skipped, no stuck button, reconnects after
  wake, relaunches itself if macOS stops accepting its clicks.
- Universal (Apple silicon + Intel), about 13 MB of memory in the menu bar,
  macOS 13 or later. App icon, project website and FAQ.
