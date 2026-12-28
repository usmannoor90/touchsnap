export const SOURCE = 'https://github.com/usmannoor90/touchsnap';

// The build also writes them into the page for search engines (server.jsx).
export const QUESTIONS = [
  ['Why does macOS warn me when I first open TouchSnap?', <>Apple checks apps from developers who pay for its $99-a-year program. TouchSnap is free and not part of it, so macOS can’t confirm who made it. The code is <a href={SOURCE}>public on GitHub</a> if you’d like to read it or build it yourself.</>],
  ['How do I stop my MacBook trackpad from still dragging after I lift my finger?', <>That is the macOS drag release delay. Install TouchSnap, turn off “Use trackpad for dragging”, and tap-tap-drag with TouchSnap: the item drops the instant you lift. <a href="mac-trackpad-drag-delay/">Why macOS does this, and every way to fix it</a>.</>],
  ['How do I get rid of the tap-to-click delay on a Mac?', <>The delay comes with macOS “Use trackpad for dragging”. Turn that and “Tap to click” off and let TouchSnap handle taps. A tap clicks as soon as your finger lifts.</>],
  ['Does it work with a Magic Trackpad?', <>Yes. Built-in trackpads and Magic Trackpads are supported; a Magic Mouse is ignored.</>],
  ['Can a Mac trackpad work like a Windows Precision Touchpad?', <>Yes for tapping, dragging and two-finger right-click. Scrolling, pinch and swipes stay as macOS does them.</>],
  ['Is TouchSnap an alternative to drag lock or three-finger drag?', <>Yes. You drag with the Windows tap-tap-drag gesture and nothing stays locked after you lift. For a long drag, hold fn while you lift, put your finger back down to carry on, and let go of fn to drop.</>],
  ['How do I add “New File”, “Cut” or “Open in Terminal” to the Finder right-click menu?', <>Open TouchSnap, go to the Right-Click Menu page and switch it on. You get New File, New Folder, Cut and Paste Here, Copy Path, Copy Name and Open in any app, and you choose which ones show on folders, files and empty space. It also works in other apps’ upload and save windows.</>],
  ['How do I open a folder by its path in Finder, like the address bar in Windows Explorer?', <>Finder can already do it: press ⇧⌘G and type the path. TouchSnap adds a button to Finder’s toolbar, and ⌘G, for a box that shows matching folders and files as you type, and opens them in the same window, a new tab, a new window or another app. It comes with the Right-Click Menu.</>],
  ['Do I have to allow Accessibility again after an update?', <>No, since 2.0.2: every release is signed with the same certificate, so macOS keeps the permission.</>],
  ['Is TouchSnap the same app as LiftDrop or Tapwise?', <>Yes, it is the same app under its new name. Updating from LiftDrop or Tapwise keeps your settings, permission and Start at Login.</>],
  ['Is TouchSnap a Mac app?', <>Yes. A free, open-source native macOS menu-bar app for MacBook trackpads and the Magic Trackpad, for macOS 13 or later on Apple silicon and Intel.</>],
];
