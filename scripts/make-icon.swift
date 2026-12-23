// Draws the TouchSnap logo: a pointing-hand cursor tapping a cream trackpad, with click rays
// and a tap ripple, on a dark-green squircle. Same design as the Figma file "TouchSnap icon"
// (Icon / D Hand) and the 3D icon on the website.
// Usage: swift scripts/make-icon.swift <out.png>   (1024x1024)
import AppKit

let size = 1024
let cs = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
// Draw top-down like the Figma/SVG source: y grows downward.
ctx.translateBy(x: 0, y: CGFloat(size)); ctx.scaleBy(x: 1, y: -1)

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: a)
}
func vertical(_ path: CGPath, _ top: UInt32, _ bottom: UInt32) {
    let box = path.boundingBox
    ctx.saveGState(); ctx.addPath(path); ctx.clip()
    let g = CGGradient(colorsSpace: cs, colors: [rgb(top), rgb(bottom)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: box.minY), end: CGPoint(x: 0, y: box.maxY), options: [])
    ctx.restoreGState()
}
// Shadow offsets are in device space (y up), so "down" is a negative height.
func shadow(_ dx: CGFloat, _ dy: CGFloat, _ blur: CGFloat, _ a: CGFloat) {
    ctx.setShadow(offset: CGSize(width: dx, height: -dy), blur: blur, color: rgb(0, a))
}
let dark = 0x06291c as UInt32

// Body on Apple's 824 pt icon grid, with a soft drop shadow and a faint inner edge.
let body = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 185, cornerHeight: 185, transform: nil)
ctx.saveGState(); shadow(0, 12, 28, 0.3); ctx.addPath(body); ctx.setFillColor(rgb(0x04261a)); ctx.fillPath(); ctx.restoreGState()
vertical(body, 0x0f7d52, 0x04261a)
ctx.addPath(CGPath(roundedRect: CGRect(x: 102, y: 102, width: 820, height: 820), cornerWidth: 183, cornerHeight: 183, transform: nil))
ctx.setStrokeColor(rgb(0xffffff, 0.16)); ctx.setLineWidth(4); ctx.strokePath()

// Trackpad.
let pad = CGPath(roundedRect: CGRect(x: 220, y: 332, width: 584, height: 404), cornerWidth: 60, cornerHeight: 60, transform: nil)
ctx.saveGState(); shadow(0, 14, 28, 0.28); ctx.addPath(pad); ctx.setFillColor(rgb(0xdccda6)); ctx.fillPath(); ctx.restoreGState()
vertical(pad, 0xf4ead3, 0xdccda6)
ctx.addPath(CGPath(roundedRect: CGRect(x: 222, y: 334, width: 580, height: 400), cornerWidth: 58, cornerHeight: 58, transform: nil))
ctx.setStrokeColor(rgb(0xffffff, 0.6)); ctx.setLineWidth(4); ctx.strokePath()

// Tap point: ripple rings and three click rays fanning up from the fingertip.
let tip = CGPoint(x: 512, y: 520)
for (r, a, w) in [(40.0, 0.35, 7.0), (70.0, 0.16, 6.0)] {
    ctx.addEllipse(in: CGRect(x: tip.x - r, y: tip.y - r, width: 2 * r, height: 2 * r))
    ctx.setStrokeColor(rgb(dark, a)); ctx.setLineWidth(w); ctx.strokePath()
}
ctx.setLineCap(.round); ctx.setLineWidth(20); ctx.setStrokeColor(rgb(dark))
for deg in [45.0, 90.0, 135.0] {
    let a = deg * .pi / 180
    ctx.move(to: CGPoint(x: tip.x + cos(a) * 62, y: tip.y - sin(a) * 62))
    ctx.addLine(to: CGPoint(x: tip.x + cos(a) * 112, y: tip.y - sin(a) * 112))
}
ctx.strokePath()

// Pointing hand, drawn on a 20x24 grid with the fingertip at (7.5, 1), scaled so it sits on the tap point.
let k: CGFloat = 12.5
func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: tip.x + (x - 7.5) * k, y: tip.y + (y - 1) * k) }
let hand = CGMutablePath()
hand.move(to: P(6, 2.5))
for seg: [CGFloat] in [[6, 1, 7.5, 1], [9, 1, 9, 2.5], [9, 10], [10.2, 9.2, 11.3, 10], [12.6, 9.3, 13.8, 10.3],
                       [15.2, 9.8, 16.2, 11], [17.2, 11.6, 17, 13], [16.8, 17], [16.5, 21, 12.5, 21], [8.5, 21],
                       [6, 21, 4.8, 19], [2.4, 15.2], [1.6, 13.6, 3, 13.2], [4.2, 13, 5.2, 14.4], [6, 15.4]] {
    if seg.count == 4 { hand.addQuadCurve(to: P(seg[2], seg[3]), control: P(seg[0], seg[1])) } else { hand.addLine(to: P(seg[0], seg[1])) }
}
hand.closeSubpath()
ctx.saveGState(); shadow(8, 14, 14, 0.22); ctx.addPath(hand); ctx.setFillColor(rgb(0xffffff)); ctx.fillPath(); ctx.restoreGState()
ctx.addPath(hand); ctx.setStrokeColor(rgb(dark)); ctx.setLineWidth(0.9 * k); ctx.setLineJoin(.round); ctx.strokePath()
// Creases between the folded fingers.
ctx.setLineWidth(0.45 * k)
for (x, y1, y2) in [(11.3, 11.6, 13.2), (13.8, 11.8, 13.4)] as [(CGFloat, CGFloat, CGFloat)] {
    ctx.move(to: P(x, y1)); ctx.addLine(to: P(x, y2))
}
ctx.strokePath()

let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
