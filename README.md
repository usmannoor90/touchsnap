<p align="center"><img src="docs/brand/readme-banner-1280x400.png" width="840" alt="TouchSnap: Your trackpad, without the wait. Free and open source for Mac. A MacBook shows three photos moved with ⌘V in Finder"></p>

<h1 align="center">TouchSnap</h1>

<p align="center"><b>Your Mac trackpad, without the wait.</b><br>
Taps click the instant you lift. Drags drop the moment you let go.<br>
And Finder gets the tools you miss from Windows.</p>

<p align="center"><a href="https://github.com/usmannoor90/touchsnap/releases/latest/download/TouchSnap.zip"><b>Download for Mac</b></a> · free and open source · macOS 13 or later · <a href="https://usmannoor90.github.io/touchsnap/">Website</a> · <a href="https://www.patreon.com/TouchSnap">☕ Support on Patreon</a></p>

<p align="center"><a href="https://macbase.app/apps/touchsnap?ref=badge"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/media/macbase-badge.svg"><img src="docs/media/macbase-badge-light.svg" height="48" alt="Featured on MacBase"></picture></a>&nbsp;&nbsp;
<a href="https://macpip.com/apps/touchsnap?ref=badge"><img src="docs/media/macpip-badge.svg" height="48" alt="TouchSnap is listed on MacPip"></a>&nbsp;&nbsp;
<a href="https://sourceforge.net/projects/touchsnap/"><picture><source media="(prefers-color-scheme: dark)" srcset="docs/media/sourceforge-badge.svg"><img src="docs/media/sourceforge-badge-light.svg" height="28" alt="TouchSnap on SourceForge"></picture></a>&nbsp;&nbsp;
<a href="https://github.com/jaywcjlove/awesome-swift-macos-apps"><img src="docs/media/awesome-badge.svg" width="154" alt="Mentioned in Awesome Swift macOS Apps"></a>&nbsp;&nbsp;
<a href="https://www.bestpractices.dev/projects/19153/baseline-1"><img src="docs/media/openssf-badge.svg" height="24" alt="OpenSSF Baseline level 1"></a></p>

<p align="center"><img src="docs/tapwise-demo.gif" width="640" alt="TouchSnap's Try It board, played by scripted taps: a tap, a double-tap, a two-finger right-click and a tap-tap-drag of the knight that drops the moment the finger lifts, each with its own water ripple"></p>

## What it does

- **Taps click instantly.** With “Use trackpad for dragging” on, macOS delays each tap to see if a drag is coming. TouchSnap doesn't.
- **Drags drop when you lift.** No more file, window or slider still stuck to the cursor. Hold fn for a long drag.
- **Two-finger tap right-clicks**, without misfiring after a scroll.
- **Cut and paste files in Finder** with ⌘X and ⌘V, on the Desktop too, with a pill that shows what’s cut.
- **A shelf for files.** Collect files from different folders at the top of the screen, in a side bar or in a floating pill, then drag them into any folder or app, like Mail or a website. Off until you switch it on.
- **A better Finder right-click menu:** New File, Copy Path, Open in VS Code or Terminal, and more, with icons in your own style and color. It also works in upload and save windows.
- **Go to Path:** paste a path in Finder, press Return, and you're there, like the address bar in Windows Explorer. Matching folders and files show as you type.
- **Finder keys like Windows:** Return opens, Delete goes back.

It's a tiny native menu-bar app (a 4 MB download). No Dock icon and no analytics: it only contacts GitHub, to check for updates. Formerly LiftDrop, and Tapwise before that.

## Install

**1. Get the app.** [Download TouchSnap.zip](https://github.com/usmannoor90/touchsnap/releases/latest/download/TouchSnap.zip), unzip it and drag **TouchSnap** into **Applications**. Or with [Homebrew](https://brew.sh):

```bash
brew tap usmannoor90/tap && brew trust --cask usmannoor90/tap/touchsnap && brew install --cask touchsnap
```

**2. Open it.** The first time, macOS warns you because TouchSnap isn't paid-signed by Apple. Go to **System Settings → Privacy & Security** and click **Open Anyway**.

**3. Follow the setup steps.** TouchSnap's window opens on its **General** page, with a button for each step that ticks off by itself:
- allow TouchSnap in **Accessibility** (on macOS 27.3 and later it's called **System & App Protection Override**)
- turn **off** macOS **Tap to click**
- turn **off** macOS **Use trackpad for dragging**

Now tap something. It clicks instantly.

<details>
<summary><b>More install help</b></summary>

- **macOS 13 or 14:** right-click TouchSnap.app → **Open** → **Open** instead of Open Anyway.
- **Or in Terminal:** `xattr -dr com.apple.quarantine /Applications/TouchSnap.app`
- **Where the two macOS settings are:** Tap to click is in System Settings → Trackpad → Point & Click. Use trackpad for dragging is in System Settings → Accessibility → Pointer Control → Trackpad Options. Pressing the trackpad down still clicks as normal.
- **Start at Login:** switch it on in the TouchSnap window → **General**, or in the menu-bar menu.
</details>

<details>
<summary><b>Updating, and coming from LiftDrop or Tapwise</b></summary>

- **Update:** TouchSnap window → **About & Help** → **Check for Updates** → **Update and Restart**. TouchSnap also looks once a day and shows a new version in its menu and in the window’s sidebar; nothing installs by itself, and you can switch the daily check off on the same page. Or `brew upgrade --cask touchsnap`.
- **Another Mac:** **About & Help** → **Settings backup** → **Save…** puts your switches, looks and right-click menu in one file. **Restore…** brings them back on the other Mac.
- **Remove it:** [every step, and the files it leaves](https://usmannoor90.github.io/touchsnap/remove-touchsnap/).
- **Accessibility stays allowed** across updates since 2.0.2. Coming from 2.0.0 or 2.0.1, remove TouchSnap in Privacy & Security → Accessibility (System & App Protection Override on macOS 27.3 and later) with **−** and allow it again.
- **From LiftDrop:** Check for Updates as usual. The update renames the app to TouchSnap and keeps your settings, permission and Start at Login. With Homebrew, run `brew trust --cask usmannoor90/tap/touchsnap` once, then `brew upgrade --cask` moves you over.
- **From Tapwise:** just open TouchSnap. It keeps your settings and permission, quits Tapwise and moves it to the Trash.
</details>

## Trackpad

### Tapping
A light touch clicks right away, like a Windows touchpad.

1. Tap once with one finger to click.
2. Tap twice quickly in the same spot to open a folder; three times to select a line.
3. Hold ⌘, ⇧, ⌥ or ⌃ while tapping for ⌘-click, ⇧-click and so on.

A resting palm or thumb never clicks, and you can tap with a finger while it rests there. Pressing the trackpad down, scrolling, pinching and swiping stay exactly as macOS does them.

### Dragging
Tap, then touch again and slide. It drops the moment you lift.

1. Tap once, then put your finger straight back down.
2. Slide to move the item; lift to drop it.
3. Just moving the cursor after a tap is safe: chess pieces, tabs and icons never get dragged by accident.

**Long drags:** hold **fn** and lift, and the item stays with the cursor. Put your finger back down to carry on, and let go of fn to drop. It also drops by itself after 30 seconds with no finger down. You can pick ⇧, ⌥ or ⌘ instead on the **Dragging** page, or turn it off.

It also draws in screen-selection tools, like screenshots and screen recording.

### Right-click
Tap with two fingers, anywhere. It doesn't misfire after a scroll.

### Try it
The **Try It** page in the TouchSnap window is a practice board that shows what TouchSnap understood from each touch.

## Finder

### Keys
**Return opens** the selected file or folder and **Delete goes back**, like Windows Explorer. Delete goes back in other apps’ upload and save windows too, and Return opens the selected folder in upload windows (in a save window it still saves). Renaming, search and ⌘Delete work as normal. Delete does nothing on keyboards where `[` needs Option, such as German.

### Cut & Paste

<p align="center"><img src="docs/media/cut-paste.gif" width="640" alt="Three photos cut with ⌘X: a glass pill springs out of the notch with a card for each, and ⌘V moves them to another folder; then cut again, × keeps one, and ⌘V moves the other two back"></p>

1. Select files and press **⌘X** (or right-click → Cut). A pill springs out of the notch with a card for each file.
2. Open another folder and press **⌘V** (or right-click → Paste Here) to move them. After ⌘V, **⌘Z** undoes the move; after Paste Here it can’t. While Paste Here works on a big move, the pill says “Moving…”.
3. Changed your mind? **×** on a card leaves that file where it is; **Esc** cancels the whole cut.

With more than four files, click **+N** to see them all. In other apps the pill stays small, as a reminder, on whichever desktop you’re on. If it covers something in Finder, its **⌃ arrow** makes it small, just the count; click it to open it again. To always start small, turn off **Open the pill full size** on the Cut & Paste page. While renaming or searching, ⌘X and ⌘V work on text as usual. Nothing is ever replaced without Finder asking first.

### Shelf
Optional. Collect files from different folders, then drag them into any folder or app, like Mail or a website. Switch it on in the TouchSnap window → **Shelf**. (To move files inside Finder only, [Cut & Paste](#cut--paste) is quicker.)

1. Start dragging files. A place to drop them opens at the top of the screen, under the notch if your Mac has one. Let go there.
2. Go to another folder, app or desktop. The shelf stays open with your files. If it covers something, its **⌃ arrow** makes it small, just the count; click it to open it again. Over a full-screen app it is small by itself.
3. Drag out one file, or **Drag all**. The shelf says whether they were moved or copied.

Another app uses the notch, or you want the shelf closer? Under **Where it opens** on the Shelf page, pick one of three places. They all work the same, and the ⌘X pill opens there too:

- **Top of the screen:** as above.
- **Side bar:** at the edge of the screen. Drag it up, down or to the other side.
- **Floating pill:** drag it anywhere by an empty part. It remembers the spot.

Under **How it looks**, pick Liquid Glass, Blur, Gradient or Solid, and a color: black, one of eight others, your own, or none for clear glass. Or start from one of six ready looks. Liquid Glass can be **Clear** or **Frosted**, each color has its own opacity, and **Use Everywhere** gives the window, the shelf and the Go to Path box the same look. A live shelf on the page shows each change at once, and the ⌘X pill looks the same.

The files stay in their folder until you drag them out; the shelf only remembers them. Dragging out works like a drag in Finder: on the same disk files **move**, so they leave the old folder (⌘Z in Finder undoes it). On another disk they are copied, and holding **⌥** always copies. **×** takes a file off the shelf and never deletes it. If Finder doesn’t move a file, for example because its name is taken and you choose Stop, it stays on the shelf. A file that macOS would soon delete, like a new screenshot dragged from its small preview, is first saved on your Desktop; the shelf says so. The shelf is for files and folders, not text or pictures dragged from a website, and it is empty again after TouchSnap quits.

### Right-Click Menu

<p align="center"><img src="docs/media/right-click.gif" width="640" alt="Right-click on empty space, New File makes untitled.md; on a file the menu has Cut, Copy Path, Copy Name and Open in"></p>

Optional. Switch it on in the TouchSnap window → **Right-Click Menu**. You get:

- **New File ▸** text, Markdown, HTML, Python, Swift… or any type you add
- **New Folder**
- **Cut** and **Paste Here**
- **Copy Path** (hold ⌥ for a Windows path) and **Copy Name**
- **Show or Hide Hidden Files**
- **Open in** VS Code, Terminal, iTerm or any app, plus **Choose App…**

System folders, like Library, are left alone: TouchSnap says so when you try. With more than 1,000 items selected, Cut and Open in aren’t offered; **⌘X** still works.

To set it up:
1. Click the folder, the file or the empty space in the sample window to see that menu.
2. Click an item for its options; **×** takes it off that menu.
3. Add your own apps; pinned ones show on the main menu, the rest under **Open in**.
4. Under **Menu icons**, pick the icons’ style and color: plain lines, a tile, a circle or no icons at all, in white, black, any color, or a color for each item.

Each app shows only on what it can open. Works in Finder windows on your Mac and external drives, in other apps’ upload and save windows, and on the Desktop on recent macOS.

### Go to Path

<p align="center"><img src="docs/media/go-to-path.gif" width="640" alt="The button in Finder's toolbar opens a box; a pasted path and Return open that folder in the same window; then ⌘G, a few typed letters and the arrow keys lead to another folder"></p>

Got a path? Paste it, press Return, and the folder or file opens.

1. Press **⌘G** in Finder, or click the **Go to Path** button in its toolbar. The button comes with the [Right-Click Menu](#right-click-menu).
2. Paste a path, or start typing. Matching folders and files show below.
3. Press **Return**. A folder opens in the same window, a file in its app.

Press ⌘G or click the button again to close the box; **Esc** closes it too.

| Key | What it does |
|---|---|
| **↑ ↓**, **Page Up**, **Page Down** | choose from the list |
| **→**, or the arrow beside a folder | shows what is in it |
| **←**, or the round arrow | goes back out |
| **Tab** | fills in the name |
| **⌘Return** | opens a folder in a new tab, or shows a file in Finder |
| **⇧Return** | opens a folder in a new window |
| **⌃Return**, or a right-click | the same menu you have in Finder |

While you type, **← →** move the cursor as usual. **Open in** picks another app. On the **Go to Path** page you choose what Return does, what the list shows, its size and how the box looks.

**In other apps’ upload and save windows:** press **⌘G** there, or right-click and choose **Go to Path…**. Return goes to the folder or selects the file; you still click Open yourself.

**Good to know**
- A path that leads nowhere? The box names the part that is missing and shows the last folder that is there.
- Quotes, `~` and `file://` are fine. Windows paths like `C:\…` can’t work on a Mac.
- No button? In Finder, choose **View → Customize Toolbar…** and drag **Go to Path** in. Drag it out there if you don’t want it. Turning the Right-Click Menu off takes the button away, and macOS does not put it back by itself.
- The first time, macOS asks whether TouchSnap may control Finder. Say no, and folders open in a new window instead. It may also ask whether TouchSnap may see your Desktop, Documents or Downloads: only to show what is in there while you type.

## The TouchSnap window

Open it from the menu-bar icon → **Open TouchSnap…**, or by opening TouchSnap again from Applications. Each page does one job. A small demo shows the gesture and what it does, and **How to use it** by the title has the steps.

The menu itself shows whether TouchSnap is working, with a Pause button and a tile for each quick switch. Point at a tile to see what it does; click it and the menu says what changed. With Full Keyboard Access or VoiceOver on, the tiles are plain menu items instead.

<p align="center"><img src="docs/media/settings-general.webp" width="400" alt="General page: status, Pause, Start at Login and the switch to show or hide TouchSnap in the menu bar"> <img src="docs/media/settings-tapping.webp" width="400" alt="Tapping page: a live demo and switch for each tap"><br>
<img src="docs/media/settings-cut-paste.webp" width="400" alt="Cut and Paste page: switches for ⌘X and ⌘V, the pill, and opening the pill full size"> <img src="docs/media/settings-shelf.webp" width="400" alt="Shelf page: the switch that opens the shelf when you drag files, a small demo, and what dragging out does"><br>
<img src="docs/media/settings-right-click-menu.webp" width="400" alt="Right-Click Menu page: a sample Finder window and the menu you build"> <img src="docs/media/settings-menu-icons.webp" width="400" alt="Menu icons settings: lines, tile, circle or no icons, line thickness, and white, black and other colors"><br>
<img src="docs/media/settings-shelf-look.webp" width="400" alt="How it looks, on the Shelf page: a live shelf, six ready looks and the four styles"> <img src="docs/media/settings-tap-ripple.webp" width="400" alt="Tap Ripple page: a preview to tap, the on switch and the colors"><br>
<img src="docs/media/settings-try-it.webp" width="400" alt="Try It page: a chess board to practise on and a list of every gesture TouchSnap saw"> <img src="docs/media/settings-appearance.webp" width="400" alt="Appearance page: a live picture of the TouchSnap window, six ready looks and the four styles"><br>
<img src="docs/media/settings-go-to-path.webp" width="400" alt="Go to Path page: the button to look for in Finder’s toolbar, Try It, the ⌘G switch, what Return does and what the list shows"></p>

| | Pages |
|---|---|
| | **General**: the setup steps (with a count in the sidebar until they're done), status, Pause, Start at Login, the menu-bar icon and Reset to Defaults |
| Trackpad | **Tapping** · **Dragging** · **Right-Click** · **Tap Ripple** · **Try It** |
| Finder | **Keys** · **Cut & Paste** · **Shelf** · **Right-Click Menu** · **Go to Path** |
| TouchSnap | **Appearance** (how this window looks) · **About & Help** (version, updates, Settings backup, Diagnostics for bug reports, Support TouchSnap) |

**Make it yours:** under **Customize**, **Tapping** has the double-tap speed and how long taps are ignored after typing; **Tap Ripple** shows a ripple wherever you tap, like water, a soap bubble or a glass drop, no two alike, with your own color, animation, size and speed (off at first); **Shelf** has its place, style, color and opacity; **Go to Path** has the ⌘G switch, what Return does, what the list shows, its size, style, color and opacity; **Appearance** gives the window itself the same choices, from clear Liquid Glass to a plain page; **Dragging** has the long-drag key and the time to start a drag. **General → Reset to Defaults** puts every switch and choice back, but leaves Start at Login and your right-click menu alone.

**Hide the icon:** turn off **Show TouchSnap in the menu bar** on the **General** page. TouchSnap keeps working. To get the window back, open TouchSnap again from Applications. The icon comes back by itself while a setup step is undone, such as a missing permission, so you can see the warning.

The window works with VoiceOver and the keyboard, and the demos hold still when Reduce Motion is on.

## Troubleshooting

<details><summary><b>Taps do nothing</b></summary>

Allow TouchSnap in System Settings → Privacy & Security → Accessibility. On macOS 27.3 and later that list is called **System & App Protection Override**: the one now named Accessibility is only for screen readers and the like, and TouchSnap can't be added there. If it's already on, remove it with **−** and allow it again.
</details>

<details><summary><b>Every tap is a double-click, or taps feel slow</b></summary>

macOS **Tap to click** or **Use trackpad for dragging** is still on. Turn both off.
</details>

<details><summary><b>Double-tapping a folder rarely opens it</b></summary>

Restart Finder once so it picks up the new double-click speed: `killall Finder`
</details>

<details><summary><b>A tap right after typing doesn't click</b></summary>

That's the palm guard. Taps within 0.3 s of a key press, or with a key pressed during the touch, are ignored. Change or turn off **Ignore taps while typing** on the **Tapping** page.
</details>

<details><summary><b>Tap-drag only starts sometimes</b></summary>

Touch again quickly after the tap (within 0.14 s), a tap-*tap* rhythm. Or choose a longer **Time to start a drag** on the **Dragging** page. Or press the trackpad down and drag.
</details>

<details><summary><b>The right-click items don't show</b></summary>

TouchSnap must be in Applications. On its **Right-Click Menu** page, click **Turn On in System Settings…** and switch TouchSnap on under Finder. Already on? Switch the menu off and on again on TouchSnap's page: updates up to 2.11.0 could stop it. The menu works in Finder windows, in other apps’ upload and save windows, and on the Desktop on recent macOS.

In iCloud Drive, macOS leaves them out, so TouchSnap shows its own menu there with the same items; **Finder Menu…** at the end opens Finder's. If an empty folder there shows only Finder's menu, turn on Finder's **View → Show Path Bar**. Other synced folders (Dropbox, OneDrive, Google Drive) may not show them at all. ⌘X and ⌘V don't use the menu.
</details>

<details><summary><b>There's a blue icon with a number in my menu bar</b></summary>

That's macOS 27.3, not TouchSnap, whose icon is a small hand. Apple shows the blue one for apps that have **System & App Protection Override**, which TouchSnap needs to send clicks. Click it to see which apps have it. Apple has no setting to hide it, and it can stay after you remove TouchSnap if other apps have the permission. Turn off apps you don't use in System Settings → Privacy & Security → System & App Protection Override.
</details>

<details><summary><b>Return, Delete or ⌘X stopped working in Finder</b></summary>

If macOS says TouchSnap's key handling is slowing your typing (a very busy Mac), TouchSnap turns Finder keys and cut and paste off so typing never lags. The menu-bar menu then says "Finder keys are paused". Quit and reopen TouchSnap to turn them back on.
</details>

<details><summary><b>TouchSnap doesn't start at login (you had Tapwise before)</b></summary>

If you turned on Start at Login before the rename from Tapwise (2.2.0), macOS may still try to open the old `/Applications/Tapwise.app` at login. Open TouchSnap, go to the **General** page and switch **Start TouchSnap at login** off, then on again. That points it at TouchSnap.

If that shows "Couldn't change Start at Login", point the old name at TouchSnap once, in Terminal:

```bash
ln -s /Applications/TouchSnap.app /Applications/Tapwise.app
```
</details>

## FAQ

<details><summary><b>How do I stop my MacBook trackpad from still dragging after I lift my finger?</b></summary>

That's the drag delay of macOS "Use trackpad for dragging". Turn it off and tap-tap-drag with TouchSnap: the item drops the instant you lift.
</details>

<details><summary><b>How do I get rid of the tap-to-click delay on a Mac?</b></summary>

The delay comes with macOS "Use trackpad for dragging". Turn that and "Tap to click" off and let TouchSnap handle taps. A tap clicks as soon as your finger lifts.
</details>

<details><summary><b>Can a Mac trackpad work like a Windows Precision Touchpad?</b></summary>

Yes for tapping, dragging, two-finger right-click and Finder's Return and Delete keys. Scrolling and swipes stay as macOS does them.
</details>

<details><summary><b>Is it an alternative to drag lock or three-finger drag?</b></summary>

Yes. You drag with tap-tap-drag, and nothing stays locked after you lift. For a long drag, hold fn while you lift, put your finger back down to carry on, and let go of fn to drop.
</details>

<details><summary><b>Does it work with a Magic Trackpad?</b></summary>

It should, but nobody has told us yet that they tried one. Built-in trackpads work. If you use a Magic Trackpad, please [tell us](https://github.com/usmannoor90/touchsnap/issues/new) how it goes. A Magic Mouse is ignored.
</details>

<details><summary><b>Is it safe and free?</b></summary>

Free and open source (MIT); if it helps you, you can [buy it a coffee on Patreon](https://www.patreon.com/TouchSnap). It needs Accessibility (System & App Protection Override on macOS 27.3) to send clicks. It has no analytics: it only contacts GitHub, to check for updates.
</details>

<details><summary><b>Will a macOS update break it?</b></summary>

It reads touches through Apple's private MultitouchSupport framework, which a future macOS could change. It runs on macOS 13 or later and is tested on macOS 27.
</details>

## For developers

How it's built, the gesture timings and safeguards, the Finder extension, tests and releases: **[DEVELOPERS.md](DEVELOPERS.md)**. Want to help? **[CONTRIBUTING.md](CONTRIBUTING.md)**.

## Feedback

[Tell us what worked and what didn't](https://github.com/usmannoor90/touchsnap/issues/new). For bugs, include your macOS version and About & Help → Copy Diagnostics.

## License

[MIT](LICENSE)
