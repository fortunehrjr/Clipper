// Draws the Clipper app icon: a glossy blue plastic clothes peg clipping a cloth onto a wire line.
// Usage: swift make_icon.swift out.png
import AppKit
import CoreGraphics

let S: CGFloat = 1024
let cs = CGColorSpace(name: CGColorSpace.displayP3)!
let ctx = CGContext(data: nil, width: Int(S), height: Int(S), bitsPerComponent: 8, bytesPerRow: 0,
                    space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
// Work top-down (y grows downward) for easier reasoning.
ctx.translateBy(x: 0, y: S)
ctx.scaleBy(x: 1, y: -1)

func c(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(colorSpace: cs, components: [r, g, b, a])! }
func gradient(_ colors: [CGColor], _ locs: [CGFloat]) -> CGGradient { CGGradient(colorsSpace: cs, colors: colors as CFArray, locations: locs)! }

// MARK: Squircle (Apple-style continuous corners)
func squircle(_ rect: CGRect, n: CGFloat = 5) -> CGPath {
    let p = CGMutablePath()
    let a = rect.width / 2, b = rect.height / 2, cx = rect.midX, cy = rect.midY
    let steps = 720
    for i in 0...steps {
        let t = CGFloat(i) / CGFloat(steps) * 2 * .pi
        let ct = cos(t), st = sin(t)
        let x = cx + a * (ct >= 0 ? 1 : -1) * pow(abs(ct), 2 / n)
        let y = cy + b * (st >= 0 ? 1 : -1) * pow(abs(st), 2 / n)
        i == 0 ? p.move(to: CGPoint(x: x, y: y)) : p.addLine(to: CGPoint(x: x, y: y))
    }
    p.closeSubpath()
    return p
}

let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
let tilePath = squircle(tile)

// Drop shadow under the tile
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: c(0, 0.05, 0.2, 0.35))
ctx.addPath(tilePath); ctx.setFillColor(c(0.2, 0.45, 0.9)); ctx.fillPath()
ctx.restoreGState()

ctx.saveGState()
ctx.addPath(tilePath); ctx.clip()

// Background: sky blue, deepening downward
ctx.drawLinearGradient(gradient([c(0.40, 0.72, 1.0), c(0.16, 0.47, 0.96), c(0.07, 0.27, 0.78)], [0, 0.55, 1]),
                       start: CGPoint(x: 512, y: 100), end: CGPoint(x: 512, y: 924), options: [])
// Soft glow top-left
ctx.drawRadialGradient(gradient([c(1, 1, 1, 0.30), c(1, 1, 1, 0)], [0, 1]),
                       startCenter: CGPoint(x: 330, y: 220), startRadius: 0,
                       endCenter: CGPoint(x: 330, y: 220), endRadius: 520, options: [])

ctx.translateBy(x: 0, y: 26) // breathing room at the top
// MARK: Wire (sags gently toward the middle)
let wireY: (CGFloat) -> CGFloat = { x in
    let t = (x - 100) / 824
    return 372 * (1 - t) * (1 - t) + 2 * t * (1 - t) * 428 + 372 * t * t
}
let wire = CGMutablePath()
wire.move(to: CGPoint(x: 60, y: 362))
wire.addQuadCurve(to: CGPoint(x: 964, y: 362), control: CGPoint(x: 512, y: 438))
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 12, color: c(0, 0.08, 0.3, 0.35))
ctx.addPath(wire); ctx.setLineWidth(11); ctx.setLineCap(.round); ctx.setStrokeColor(c(0.86, 0.90, 0.96)); ctx.strokePath()
ctx.restoreGState()
ctx.addPath(wire); ctx.setLineWidth(3); ctx.setStrokeColor(c(1, 1, 1, 0.9))
ctx.saveGState(); ctx.translateBy(x: 0, y: -2.5); ctx.addPath(wire); ctx.strokePath(); ctx.restoreGState()

// MARK: Cloth hanging over the wire
let clothL: CGFloat = 268, clothR: CGFloat = 756
let cloth = CGMutablePath()
cloth.move(to: CGPoint(x: clothL, y: wireY(clothL) - 2))
var x = clothL
while x < clothR { x += 8; cloth.addLine(to: CGPoint(x: min(x, clothR), y: wireY(min(x, clothR)) - 2)) }
cloth.addCurve(to: CGPoint(x: clothR + 18, y: 820), control1: CGPoint(x: clothR + 6, y: 520), control2: CGPoint(x: clothR + 14, y: 700))
cloth.addCurve(to: CGPoint(x: 640, y: 836), control1: CGPoint(x: 730, y: 846), control2: CGPoint(x: 690, y: 820))
cloth.addCurve(to: CGPoint(x: 512, y: 826), control1: CGPoint(x: 595, y: 850), control2: CGPoint(x: 555, y: 812))
cloth.addCurve(to: CGPoint(x: 380, y: 842), control1: CGPoint(x: 470, y: 840), control2: CGPoint(x: 425, y: 856))
cloth.addCurve(to: CGPoint(x: clothL - 18, y: 818), control1: CGPoint(x: 330, y: 828), control2: CGPoint(x: 300, y: 846))
cloth.addCurve(to: CGPoint(x: clothL, y: wireY(clothL) - 2), control1: CGPoint(x: clothL - 12, y: 700), control2: CGPoint(x: clothL - 6, y: 520))
cloth.closeSubpath()

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -16), blur: 26, color: c(0, 0.06, 0.3, 0.38))
ctx.addPath(cloth); ctx.setFillColor(c(0.97, 0.98, 1)); ctx.fillPath()
ctx.restoreGState()

ctx.saveGState()
ctx.addPath(cloth); ctx.clip()
// Folds: soft vertical shading bands
ctx.drawLinearGradient(gradient([c(0.80, 0.86, 0.96), c(1, 1, 1), c(0.88, 0.92, 0.99), c(1, 1, 1),
                                 c(0.84, 0.89, 0.98), c(0.99, 1, 1), c(0.80, 0.86, 0.96)],
                                [0, 0.16, 0.34, 0.5, 0.68, 0.84, 1]),
                       start: CGPoint(x: clothL - 20, y: 0), end: CGPoint(x: clothR + 20, y: 0), options: [])
// Subtle pattern rows near the hem, a nod to printed fabric.
for row in 0..<2 {
    let y = 730 + CGFloat(row) * 44
    var px = clothL + 10 + CGFloat(row) * 24
    while px < clothR {
        ctx.setFillColor(c(0.20, 0.50, 0.97, 0.16))
        ctx.fillEllipse(in: CGRect(x: px, y: y, width: 26, height: 26))
        ctx.setFillColor(c(0.20, 0.50, 0.97, 0.22))
        ctx.fillEllipse(in: CGRect(x: px + 8, y: y + 8, width: 10, height: 10))
        px += 48
    }
}
// Fold over the wire: the top strip
let foldTop = CGMutablePath()
foldTop.move(to: CGPoint(x: clothL, y: wireY(clothL) - 20))
x = clothL
while x < clothR { x += 8; foldTop.addLine(to: CGPoint(x: min(x, clothR), y: wireY(min(x, clothR)) - 20)) }
x = clothR
while x > clothL { foldTop.addLine(to: CGPoint(x: x, y: wireY(x) + 26)); x -= 8 }
foldTop.closeSubpath()
ctx.restoreGState()

ctx.saveGState()
ctx.addPath(foldTop); ctx.clip()
ctx.drawLinearGradient(gradient([c(1, 1, 1), c(0.86, 0.90, 0.98)], [0, 1]),
                       start: CGPoint(x: 0, y: 380), end: CGPoint(x: 0, y: 430), options: [])
ctx.restoreGState()
// Thin crease line under the fold
ctx.saveGState()
let crease = CGMutablePath()
crease.move(to: CGPoint(x: clothL + 4, y: wireY(clothL) + 26))
x = clothL + 4
while x < clothR - 4 { x += 8; crease.addLine(to: CGPoint(x: min(x, clothR - 4), y: wireY(min(x, clothR - 4)) + 26)) }
ctx.addPath(crease); ctx.setLineWidth(3); ctx.setStrokeColor(c(0.55, 0.65, 0.85, 0.35)); ctx.strokePath()
ctx.restoreGState()

// MARK: The peg (side view, handles up, jaws biting down over the wire)
let cx: CGFloat = 512
let notchY: CGFloat = wireY(512) + 2   // hole the wire runs through

func pegHalf(_ m: CGFloat) -> CGPath {
    // m = -1 for left half, +1 for right half
    func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: cx + m * x, y: y) }
    let p = CGMutablePath()
    p.move(to: P(14, 132))                                   // inner top
    p.addQuadCurve(to: P(78, 118), control: P(44, 112))      // rounded top of handle
    p.addQuadCurve(to: P(94, 150), control: P(96, 124))
    // Outer edge of handle with finger grip waves
    p.addCurve(to: P(86, 200), control1: P(98, 165), control2: P(80, 185))
    p.addCurve(to: P(84, 248), control1: P(96, 215), control2: P(78, 232))
    p.addCurve(to: P(70, 300), control1: P(92, 262), control2: P(78, 285))
    // Down past the spring to the jaw
    p.addCurve(to: P(46, 470), control1: P(60, 360), control2: P(54, 420))
    p.addCurve(to: P(26, 600), control1: P(40, 520), control2: P(34, 570))
    p.addQuadCurve(to: P(5, 612), control: P(18, 616))       // rounded jaw tip
    p.addLine(to: P(4, notchY + 17))
    // notch around the wire
    p.addQuadCurve(to: P(4, notchY - 17), control: P(30, notchY))
    p.addLine(to: P(5, 330))
    p.addQuadCurve(to: P(14, 132), control: P(6, 230))       // inner edge opens up toward the handle
    p.closeSubpath()
    return p
}

let blueTop = c(0.10, 0.36, 0.95), blueMid = c(0.20, 0.55, 1.0), blueDeep = c(0.04, 0.20, 0.66)

// Peg shadow on cloth and background
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 10, height: -18), blur: 22, color: c(0, 0.05, 0.25, 0.45))
ctx.beginTransparencyLayer(auxiliaryInfo: nil)
for m in [-1.0, 1.0] as [CGFloat] { ctx.addPath(pegHalf(m)); ctx.setFillColor(blueTop); ctx.fillPath() }
ctx.endTransparencyLayer()
ctx.restoreGState()

for m in [-1.0, 1.0] as [CGFloat] {
    let half = pegHalf(m)
    ctx.saveGState()
    ctx.addPath(half); ctx.clip()
    // Body: plastic blue with a lit outer face
    let outer = cx + m * 96, inner = cx + m * 2
    ctx.drawLinearGradient(gradient(m < 0 ? [c(0.42, 0.74, 1.0), blueMid, blueTop, blueDeep]
                                          : [c(0.30, 0.62, 1.0), blueMid, blueTop, blueDeep],
                                    [0, 0.3, 0.7, 1]),
                           start: CGPoint(x: outer, y: 0), end: CGPoint(x: inner, y: 0), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    // Vertical shading: darker at the jaw
    ctx.drawLinearGradient(gradient([c(1, 1, 1, 0.10), c(0, 0, 0, 0), c(0, 0.05, 0.25, 0.25)], [0, 0.5, 1]),
                           start: CGPoint(x: 0, y: 118), end: CGPoint(x: 0, y: 612), options: [])
    // Gloss streak along the outer face
    let streak = CGMutablePath()
    streak.move(to: CGPoint(x: cx + m * 66, y: 140))
    streak.addCurve(to: CGPoint(x: cx + m * 34, y: 560), control1: CGPoint(x: cx + m * 74, y: 260), control2: CGPoint(x: cx + m * 44, y: 440))
    ctx.addPath(streak); ctx.setLineWidth(9); ctx.setLineCap(.round)
    ctx.setStrokeColor(c(1, 1, 1, m < 0 ? 0.55 : 0.30)); ctx.strokePath()
    // Finger grip grooves
    for gy in [176.0, 224.0] as [CGFloat] {
        let g = CGMutablePath()
        g.move(to: CGPoint(x: cx + m * 30, y: gy)); g.addLine(to: CGPoint(x: cx + m * 80, y: gy - 4))
        ctx.addPath(g); ctx.setLineWidth(6); ctx.setStrokeColor(c(0.02, 0.15, 0.5, 0.35)); ctx.strokePath()
        let h = CGMutablePath()
        h.move(to: CGPoint(x: cx + m * 30, y: gy + 5)); h.addLine(to: CGPoint(x: cx + m * 80, y: gy + 1))
        ctx.addPath(h); ctx.setLineWidth(3); ctx.setStrokeColor(c(1, 1, 1, 0.25)); ctx.strokePath()
    }
    ctx.restoreGState()
    // Crisp edge
    ctx.addPath(half); ctx.setLineWidth(2); ctx.setStrokeColor(c(0.02, 0.14, 0.45, 0.55)); ctx.strokePath()
}

// Wire passing through the peg's hole (drawn on top so it reads as gripped)
ctx.saveGState()
ctx.setFillColor(c(0.86, 0.90, 0.96))
ctx.fillEllipse(in: CGRect(x: cx - 8, y: notchY - 8, width: 16, height: 16))
ctx.restoreGState()

// MARK: Steel spring wrapped around both halves
let springTop: CGFloat = 300, springH: CGFloat = 56, springW: CGFloat = 168
let springRect = CGRect(x: cx - springW / 2, y: springTop, width: springW, height: springH)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -6), blur: 8, color: c(0, 0.05, 0.25, 0.45))
ctx.addPath(CGPath(roundedRect: springRect, cornerWidth: 26, cornerHeight: 26, transform: nil))
ctx.setFillColor(c(0.75, 0.79, 0.86)); ctx.fillPath()
ctx.restoreGState()
ctx.saveGState()
ctx.addPath(CGPath(roundedRect: springRect, cornerWidth: 26, cornerHeight: 26, transform: nil)); ctx.clip()
ctx.drawLinearGradient(gradient([c(0.98, 0.99, 1), c(0.80, 0.84, 0.90), c(0.55, 0.60, 0.70), c(0.85, 0.88, 0.93)], [0, 0.35, 0.75, 1]),
                       start: CGPoint(x: 0, y: springTop), end: CGPoint(x: 0, y: springTop + springH), options: [])
// Coil turns
for i in 0..<7 {
    let x0 = springRect.minX + 18 + CGFloat(i) * 22
    let coil = CGMutablePath()
    coil.move(to: CGPoint(x: x0, y: springTop - 4))
    coil.addLine(to: CGPoint(x: x0 + 12, y: springTop + springH + 4))
    ctx.addPath(coil); ctx.setLineWidth(5); ctx.setStrokeColor(c(0.35, 0.40, 0.50, 0.55)); ctx.strokePath()
    let shine = CGMutablePath()
    shine.move(to: CGPoint(x: x0 + 5, y: springTop - 4))
    shine.addLine(to: CGPoint(x: x0 + 17, y: springTop + springH + 4))
    ctx.addPath(shine); ctx.setLineWidth(3); ctx.setStrokeColor(c(1, 1, 1, 0.7)); ctx.strokePath()
}
ctx.restoreGState()
ctx.addPath(CGPath(roundedRect: springRect, cornerWidth: 26, cornerHeight: 26, transform: nil))
ctx.setLineWidth(2); ctx.setStrokeColor(c(0.30, 0.35, 0.45, 0.6)); ctx.strokePath()

// Inner rim highlight on the tile
ctx.restoreGState()
ctx.saveGState()
ctx.addPath(tilePath); ctx.setLineWidth(3); ctx.setStrokeColor(c(1, 1, 1, 0.18)); ctx.strokePath()
ctx.restoreGState()

let img = ctx.makeImage()!
let rep = NSBitmapImageRep(cgImage: img)
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon.png"
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
print("Wrote \(out)")
