# TouchSnap's look

Green and cream, taken from the app icon. The code is in `Sources/Tapwise/Theme.swift`;
views take colours, motion and glass from there, never their own.

- **Page:** one title, one line on what it is for, then the controls. How-to steps sit behind "How to use it".
- **Colour:** green means on, done or selected. Amber means it needs you. Cream is the trackpad: demos and the Try It board. Light and dark each have their own values.
- **Glass:** the sidebar and toolbar (macOS draws those), buttons, and the status panel on General, which floats over a green backdrop so there is something to refract. Settings rows stay solid, so text is easy to read. No glass on glass, and never under partial opacity.
- **Before macOS 26:** the same layout with plain materials and standard buttons.
- **Motion:** one spring without bounce, because everything here starts with a click or a key. Reduce Motion gets a short fade or a still picture.
- **Menu:** a status card and solid tiles on the menu's own glass. The keyboard and VoiceOver get plain items.
- **Demos:** the hand on the left, what the Mac does on the right. Play twice, then rest on the result.
- **Reading:** text is at least 4.5:1 (`Theme.quiet` for help text, not `.secondary`), and state is never color alone.
- **Pill:** black, so it joins the notch.

Considered and left out: following the Mac's accent colour (the app looked like any other), and glass
behind every card (hard to read, and nothing behind it to bend).
