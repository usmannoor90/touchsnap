# TouchSnap's look

Green and cream, taken from the app icon. The code is in `Sources/Tapwise/Theme.swift`;
views take colours, motion and glass from there, never their own.

**The identity, meant to last:** deep green glass that answers a tap. One tap, rings spreading from it at once:
that is what TouchSnap does, so it is what TouchSnap looks like. In the app it is `TapBackdrop` (the status
card and the menu); on the website it is `docs/ripple.js` behind every page, with the glass in `docs/glass.css` (the guide pages share `docs/guide.css` too).
Use it once per screen and keep everything around it quiet.
Each gesture has its own ripple: a tap spreads out, a double-tap sends two, two fingers make two that cross, a drop closes in.
The light follows the day (`Daylight`, and `sun()` on the website): only the light changes, never the green, and it stays off the text.
`TapRipple` takes the ripple out on the screen, off until someone asks for it. Its color and animation are the user's (`RippleColor`, the Tap Ripple page).
Ripples move like water, not like a diagram: they slow by drag and never stop dead, no circle is perfect, no two taps match, and crests run through the wave.
The ripple and the icons in Finder's menu are the only things they recolor: TouchSnap itself stays green, so it is always recognized.

| | Light | Dark |
|---|---|---|
| Green: on, done, selected | `#0B7148` | `#4FD39A` |
| Page | `#F4F9F6` | `#0C1712` |
| Signature glass | `#0F7D52` to `#04261A` | the same |
| Cream: the trackpad only | `#F3EBD6` | the same |
| Mint: light on the glass | `#A5F3CB` | the same |

- **Page:** one title, one line on what it is for, then the controls. How-to steps sit behind "How to use it".
- **Colour:** green means on, done or selected. Amber means it needs you. Cream is the trackpad: demos and the Try It board. Light and dark each have their own values.
- **Glass:** the sidebar and toolbar (macOS draws those), buttons, the pill, and the status panel on General, which floats over a green backdrop so there is something to refract. Settings rows stay solid, so text is easy to read. No glass on glass, and never under partial opacity.
- **Before macOS 26:** the same layout with plain materials and standard buttons.
- **Motion:** one spring without bounce, because everything here starts with a click or a key. Reduce Motion gets a short fade or a still picture.
- **Menu:** a status card, one line that explains the tile under the pointer and says what a click changed, and solid tiles on the menu's own glass. The keyboard and VoiceOver get plain items.
- **Finder's right-click menu:** plain line symbols that match Finder's own, beside the apps' own icons. Their style, thickness and color are the user's (`MenuIcons`, the Right-Click Menu page). Finished pictures, because Finder draws plain symbols black.
- **Demos:** the hand on the left, what the Mac does on the right. Play twice, then rest on the result.
- **Reading:** text is at least 4.5:1 (`Theme.quiet` for help text, not `.secondary`), and state is never color alone.
- **Pill:** solid black at the notch, so it joins it, melting into dark glass below (`CutPillView.black`), with a thin light edge. Names sit on dark tiles, so they read over a white page too; all of it is at least 4.5:1 there. Files held above it light the glass green from below. Solid black with Reduce Transparency or Increase Contrast. One pill for everything up there: what is cut on top, the shelf below it. Mint marks the shelf, orange scissors a cut.

Considered and left out: blue, violet, coral and lime palettes (green was already on the icon, the site and the videos, and dates slower), following the Mac's accent colour (the app looked like any other), and glass
behind every card (hard to read, and nothing behind it to bend).
