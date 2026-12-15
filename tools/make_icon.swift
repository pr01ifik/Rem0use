import AppKit
import CoreGraphics

// Icon: a Mac and an iPhone, linked by a wireless signal.
let size = 1024
let cs = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
ctx.translateBy(x: 0, y: CGFloat(size)); ctx.scaleBy(x: 1, y: -1)   // y-down
let S = CGFloat(size)
func col(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(colorSpace: cs, components: [r, g, b, a])! }
func rr(_ r: CGRect, _ c: CGFloat) -> CGPath { CGPath(roundedRect: r, cornerWidth: c, cornerHeight: c, transform: nil) }
func fill(_ p: CGPath, _ c: CGColor) { ctx.addPath(p); ctx.setFillColor(c); ctx.fillPath() }
func gradient(in p: CGPath, _ colors: [CGColor], from: CGPoint, to: CGPoint) {
    ctx.saveGState(); ctx.addPath(p); ctx.clip()
    ctx.drawLinearGradient(CGGradient(colorsSpace: cs, colors: colors as CFArray, locations: nil)!, start: from, end: to, options: [])
    ctx.restoreGState()
}
func shadowed(_ blur: CGFloat, _ dy: CGFloat, _ alpha: CGFloat, _ body: () -> Void) {
    ctx.saveGState(); ctx.setShadow(offset: CGSize(width: 0, height: dy), blur: blur, color: col(0, 0.03, 0.18, alpha)); body(); ctx.restoreGState()
}

// Background
ctx.drawLinearGradient(CGGradient(colorsSpace: cs, colors: [col(0.02, 0.07, 0.24), col(0.04, 0.36, 0.88), col(0.12, 0.84, 0.96)] as CFArray, locations: [0, 0.55, 1])!,
                       start: .zero, end: CGPoint(x: S, y: S), options: [])
ctx.drawRadialGradient(CGGradient(colorsSpace: cs, colors: [col(1, 1, 1, 0.25), col(1, 1, 1, 0)] as CFArray, locations: [0, 1])!,
                       startCenter: CGPoint(x: 300, y: 250), startRadius: 0, endCenter: CGPoint(x: 300, y: 250), endRadius: 650, options: [])

ctx.translateBy(x: 20, y: 60)
// Mac (display + base)
let screenFrame = CGRect(x: 110, y: 190, width: 600, height: 390)
shadowed(40, 24, 0.5) { fill(rr(screenFrame, 38), col(0.93, 0.93, 0.96)) }
let screen = screenFrame.insetBy(dx: 24, dy: 24)
let screenPath = rr(screen, 20)
gradient(in: screenPath, [col(0.03, 0.09, 0.26), col(0.07, 0.27, 0.62)], from: screen.origin, to: CGPoint(x: screen.maxX, y: screen.maxY))
// little window + cursor on the Mac screen
fill(rr(CGRect(x: screen.minX + 40, y: screen.minY + 40, width: 220, height: 120), 14), col(1, 1, 1, 0.14))
fill(rr(CGRect(x: screen.minX + 40, y: screen.minY + 176, width: 150, height: 22), 11), col(1, 1, 1, 0.14))
let cur = CGMutablePath()
let k: CGFloat = 8.5, ox = screen.minX + 300, oy = screen.minY + 200
for (i, p) in [(0, 0), (0, 17), (4.2, 13.2), (7.2, 20), (10.2, 18.7), (7.4, 12.2), (12.6, 12.2)].enumerated() {
    let pt = CGPoint(x: ox + CGFloat(p.0) * k, y: oy + CGFloat(p.1) * k)
    i == 0 ? cur.move(to: pt) : cur.addLine(to: pt)
}
cur.closeSubpath()
shadowed(10, 4, 0.5) { fill(cur, col(1, 1, 1)) }
ctx.addPath(cur); ctx.setStrokeColor(col(0.04, 0.15, 0.45)); ctx.setLineWidth(3); ctx.setLineJoin(.round); ctx.strokePath()
// base
let base = rr(CGRect(x: 60, y: 596, width: 700, height: 34), 17)
shadowed(24, 14, 0.4) { fill(base, col(0.82, 0.82, 0.88)) }
fill(rr(CGRect(x: 350, y: 596, width: 120, height: 14), 7), col(0.68, 0.68, 0.76))

// iPhone (in front, lower right)
let phone = CGRect(x: 600, y: 400, width: 270, height: 520)
shadowed(44, 26, 0.55) { fill(rr(phone, 62), col(0.03, 0.05, 0.12)) }
ctx.addPath(rr(phone.insetBy(dx: 4, dy: 4), 58)); ctx.setStrokeColor(col(0.85, 0.85, 0.92)); ctx.setLineWidth(8); ctx.strokePath()
let pscreen = phone.insetBy(dx: 16, dy: 16)
gradient(in: rr(pscreen, 48), [col(0.35, 0.95, 0.95), col(0.10, 0.60, 0.98), col(0.12, 0.25, 0.80)], from: pscreen.origin, to: CGPoint(x: pscreen.maxX, y: pscreen.maxY))
fill(rr(CGRect(x: phone.midX - 46, y: phone.minY + 30, width: 92, height: 28), 14), col(0.02, 0.03, 0.08))
// touch spot + trackpad hint
ctx.drawRadialGradient(CGGradient(colorsSpace: cs, colors: [col(1, 1, 1, 0.9), col(1, 1, 1, 0)] as CFArray, locations: [0, 1])!,
                       startCenter: CGPoint(x: phone.midX, y: phone.midY + 50), startRadius: 0,
                       endCenter: CGPoint(x: phone.midX, y: phone.midY + 50), endRadius: 80, options: [])
fill(rr(CGRect(x: pscreen.minX + 24, y: pscreen.maxY - 110, width: pscreen.width - 48, height: 70), 24), col(1, 1, 1, 0.22))

// wireless arcs between phone and Mac
ctx.setLineCap(.round)
let c = CGPoint(x: phone.minX + 20, y: phone.minY - 20)
for (i, r) in [60.0, 105.0, 150.0].enumerated() {
    ctx.setStrokeColor(col(1, 1, 1, 0.95 - 0.22 * CGFloat(i)))
    ctx.setLineWidth(22)
    ctx.addArc(center: c, radius: CGFloat(r), startAngle: -.pi * 0.95, endAngle: -.pi * 0.52, clockwise: false)
    ctx.strokePath()
}

let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
