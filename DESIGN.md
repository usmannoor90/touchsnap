# TouchSnap's look

Green and cream, taken from the app icon. The code is in `Sources/Tapwise/Theme.swift`;
views take colours, motion and glass from there, never their own.

**The identity, meant to last:** deep green glass that answers a tap. One tap, rings spreading from it at once:
that is what TouchSnap does, so it is what TouchSnap looks like. In the app it is `TapBackdrop` (the status
card and the menu); on the website it is the ripple on the trackpad and the floor under the 3D Mac (`site/src/mac.js`).
Use it once per screen and keep everything around it quiet.
Each gesture has its own ripple: a tap spreads out, a double-tap sends two, two fingers make two that cross, a drop closes in.
The light follows the day (`Daylight`): only the light changes, never the green, and it stays off the text.
`TapRipple` takes the ripple out on the screen, off until someone asks for it. Its color and animation are the user's (`RippleColor`, the Tap Ripple page).
Ripples move like water, not like a diagram: they slow by drag and never stop dead, no circle is perfect, no two taps match, and crests run through the wave.
The ripple, the shelf, the icons in Finder's menu and what the window is made of are the user's to recolor; switches, marks and the status card stay green, so TouchSnap is always recognized.

**On the website green is rare, so it means something:** the page is neutral (`#F4F5F6`, ink `#101214`, one dark section for the shelf), and `#0B7148` is only for the logo, Download, check marks and the moment a tap or a drop works. Never a green background, heading or decoration. Other color comes from pictures: the blue wallpaper and the app itself.

| | Light | Dark |
|---|---|---|
| Green: on, done, selected | `#0B7148` | `#4FD39A` |
| Page | `#F4F9F6` | `#0C1712` |
| Signature glass | `#0F7D52` to `#04261A` | the same |
| Cream: the trackpad only | `#F3EBD6` | the same |
| Mint: light on the glass | `#A5F3CB` | the same |

- **Page:** one title, one line on what it is for, then the controls. How-to steps sit behind "How to use it".
- **Colour:** green means on, done or selected. Amber means it needs you. Cream is the trackpad: demos and the Try It board. Light and dark each have their own values.
- **Glass:** the window, buttons, the pill, and the status panel on General, which floats over a green backdrop so there is something to refract. The window is one sheet of clear glass from edge to edge (so no NavigationSplitView: macOS gives its sidebar a glass panel of its own). The list and the page sit on two panels (`WindowWords`), blurred and shaded with the page's color, never glass themselves; around and between them the glass is clear. So without a color text is at least 4.5:1 over a white page in dark mode and a black one in light mode. Never partial opacity on the glass itself.
- **The user's window:** the same choices as the shelf's (`Look`, `LookGlass`, the Appearance page). Without a color it follows light and dark mode; colors are dark shades, so the window turns dark with them. Solid without a color is the plain page. Green stays the color of what is on, done or selected, in every look.
- **The path box:** the same choices again (`Look.path`, the Go to Path page), but no Center: Finder's own words are right behind it, so its words sit on a dark, blurred panel with clear glass around it. Text is at least 4.5:1 in every color, also on the chosen row over a white page.
- **Before macOS 26:** the same layout with plain materials and standard buttons.
- **Motion:** one spring without bounce, because everything here starts with a click or a key. Reduce Motion gets a short fade or a still picture.
- **Menu:** a status card, one line that explains the tile under the pointer and says what a click changed, and solid tiles on the menu's own glass. The keyboard and VoiceOver get plain items.
- **Finder's right-click menu:** plain line symbols that match Finder's own, beside the apps' own icons. Their style, thickness and color are the user's (`MenuIcons`, the Right-Click Menu page). Finished pictures, because Finder draws plain symbols black.
- **Demos:** the hand on the left, what the Mac does on the right. Play twice, then rest on the result.
- **Reading:** text is at least 4.5:1 (`Theme.quiet` for help text, not `.secondary`), and state is never color alone.
- **Pill:** Apple's clear Liquid Glass, in a panel drawn as if it were active (`GlassPanel`): in any other window macOS draws glass flat and grey. Behind the words it is blurred and dark, fading out before the edge, where the glass bends what is behind it. Only the notch is black, melting into the glass around it. The glass runs on past the edge of the screen, so there is no line there. All text on it is at least 4.5:1, over a white page too. Files held above it light up the edge. Solid with Reduce Transparency, black with Increase Contrast.
- **The user's pill:** style, colors and darkness are theirs to choose (`ShelfLook`, `LookGlass`), over the real pill as a live preview. Every color is turned to the same dark shade, so the cream words always read; with no color a dark shadow around the words does that, stronger as the user makes the center clearer (fully clear over a page of text is their choice, and the setting says what it costs); icons, "Drag all" and the lit edge take a light shade of it. One pill for everything up there: what is cut on top, the shelf below it. Mint (or the user's color) marks the shelf, orange scissors a cut.
- **Where the pill is:** the user's choice (`ShelfPlace`): the top of the screen, a side bar, or a floating pill. The same parts, words and glass in all three; the side bar lays them out two cards wide. The edge it is attached to stays put while it grows, and it never leaves the screen (`pillRect`). Any empty part or title moves it.

Considered and left out: blue, violet, coral and lime palettes (green was already on the icon, the site and the videos, and dates slower), following the Mac's accent colour (the app looked like any other), and glass
behind every card (hard to read, and nothing behind it to bend).
