# TouchSnap's look

Calm and neutral, the same in the app and on the website: a soft gray page, near-black words, the blue desktop in every drawing,
and green, from the app icon, only where something is on, done or just worked. The code is in `Sources/Tapwise/Theme.swift`;
views take colours, motion and glass from there, never their own.

**The identity, meant to last:** dark water that answers a tap in green. One tap, rings spreading from it at once:
that is what TouchSnap does, so it is what TouchSnap looks like. In the app it is `TapBackdrop` (the status
card and the menu); on the website it is the ripple on the trackpad and the floor under the 3D Mac (`site/src/mac.js`).
Use it once per screen and keep everything around it quiet.
Each gesture has its own ripple: a tap spreads out, a double-tap sends two, two fingers make two that cross, a drop closes in.
At rest the water has no color; the wave of a tap lights it up green.
The light follows the day (`Daylight`), and it stays off the text.
`TapRipple` takes the ripple out on the screen, off until someone asks for it. Its color and animation are the user's (`RippleColor`, the Tap Ripple page).
Ripples move like water, not like a diagram: they slow by drag and never stop dead, no circle is perfect, no two taps match, and crests run through the wave.
The ripple, the shelf, the icons in Finder's menu and what the window is made of are the user's to recolor; switches and check marks stay green, so TouchSnap is always recognized.

**Green is rare, so it means something:** in the app it is only for switches that are on, check marks, the open page's icon, the one main button and the moment a tap works. On the website the page is neutral (`#F4F5F6`, ink `#101214`, one dark section for the shelf), and `#0B7148` is only for the logo, Download, check marks and the moment a tap or a drop works. Never a green background, heading or decoration. Other color comes from pictures: the blue wallpaper and the app itself.

| | Light | Dark |
|---|---|---|
| Green: on, done, just worked | `#0B7148` | `#4FD39A` |
| Page | `#F4F5F6` | `#101214` |
| Help text | `#555B62` | `#AEB4BA` |
| Signature water | `#2A2F34` to `#0B0C0E` | the same |
| Trackpad in drawings: silver | `#FFFFFF` to `#E4E7E9` | `#565C62` to `#3B4046` |
| Mint: a tap's light, a pressed key | `#A5F3CB` | the same |
| Cream: words on the pill and the path box | `#F3EBD6` | the same |

- **Page:** one big, tight title, one line on what it is for, then the controls. How-to steps sit behind "How to use it".
- **Colour:** green means on or done. Amber means it needs you. What is picked is black on white (white on black in the dark), or a white card in the list, never green. Light and dark each have their own values.
- **Glass:** the window, buttons, the pill, and the status panel on General, which floats over the dark water so there is something to refract. The window is one sheet of clear glass from edge to edge (so no NavigationSplitView: macOS gives its sidebar a glass panel of its own). Liquid Glass is Apple's own, Clear or Frosted, and a color is its tint (`glassPanel`): no blur, shade or line of our own on it, so without a color the words are as easy to read as Apple's glass lets them be. The other styles show with thin lines where the list and the page end (`WindowWords`). Never partial opacity on the glass itself.
- **Look settings:** one page part for all of them (`LookSections`): live picture, ready looks, style, what belongs to that style, colors, Use Everywhere, Reset. Opacity shows only under a picked color, and each color of a gradient has its own.
- **The user's window:** the same choices as the shelf's (`Look`, `LookGlass`, the Appearance page). Without a color it follows light and dark mode; colors are dark shades, so the window turns dark with them. Solid without a color is the plain page. Green stays the color of what is on or done, in every look.
- **The path box:** the same choices again (`Look.path`, the Go to Path page). Finder's own words are right behind it, so Frosted is its standard; on Clear a shadow lies behind the words.
- **Before macOS 26:** the same layout with plain materials and standard buttons.
- **Motion:** one spring without bounce, because everything here starts with a click or a key. Reduce Motion gets a short fade or a still picture.
- **Menu:** a status card, one quiet line that explains the switch under the pointer and says what a click changed, then the switches. What is on is a lifted card with a filled circle, what is off only a ring. It stays macOS's own menu: a shade of the page lies over its glass, behind everything (`MenuHost`), because that glass alone is too light for the words over a bright window. The keyboard and VoiceOver get plain items.
- **Finder's right-click menu:** plain line symbols that match Finder's own, beside the apps' own icons. Their style, thickness and color are the user's (`MenuIcons`, the Right-Click Menu page). Finished pictures, because Finder draws plain symbols black.
- **Demos:** the hand on a silver trackpad on the left, what the Mac does on the right, on the website's blue desktop (`Wallpaper`). Play twice, then rest on the result.
- **Reading:** text is at least 4.5:1 (`Theme.quiet` for help text, not `.secondary`), and state is never color alone.
- **Pill:** Apple's clear Liquid Glass, in a panel drawn as if it were active (`GlassPanel`): in any other window macOS draws glass flat and grey. Behind the words it is blurred and dark, fading out before the edge, where the glass bends what is behind it. Only the notch is black, melting into the glass around it. The glass runs on past the edge of the screen, so there is no line there. All text on it is at least 4.5:1, over a white page too. Files held above it light up the edge. Solid with Reduce Transparency, black with Increase Contrast.
- **The user's pill:** style, colors and opacity are theirs to choose (`ShelfLook`, `LookGlass`), over the real pill as a live preview. Every color is turned to the same dark shade, so the cream words always read at the standard opacity (lower is their choice, and the setting says what it costs); on Clear glass a dark shadow around the words does that (clear over a page of text is their choice, and the setting says what it costs); icons, "Drag all" and the lit edge take a light shade of it. One pill for everything up there: what is cut on top, the shelf below it. Mint (or the user's color) marks the shelf, orange scissors a cut.
- **Where the pill is:** the user's choice (`ShelfPlace`): the top of the screen, a side bar, or a floating pill. The same parts, words and glass in all three; the side bar lays them out two cards wide. The edge it is attached to stays put while it grows, and it never leaves the screen (`pillRect`). Any empty part or title moves it.

Considered and left out: blue, violet, coral and lime palettes (green was already on the icon, the site and the videos, and dates slower), following the Mac's accent colour (the app looked like any other), and glass
behind every card (hard to read, and nothing behind it to bend).
