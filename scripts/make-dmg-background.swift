// Draws the install window's background: dmg/background.png (660 x 400) and
// dmg/background@2x.png (1320 x 800).
//
//   swift scripts/make-dmg-background.swift        (run from the repo root)
//
// The arrow is the app icon's extrusion, done the way the takeover's numbers
// are (CompyCoach/ExtrudedText.swift): Finder draws the icon on top as the
// crisp face, and behind it the icon's tile is pushed straight back toward
// Applications, narrowing as it goes, into a solid arrowhead. The walls are
// painted in coarse cells, noise-dithered across the same four ramp tones,
// lit at the icon and darkening toward the head. The head has short pixel
// walls of its own, down and to the right, away from the light.
//
// Positions are in points from the top left, matching dmg/settings.py:
// CompyCoach centered at (178, 200), Applications at (457, 200).

import AppKit
import CoreText

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let W: CGFloat = 660, H: CGFloat = 400

// MARK: Palette (DBP tokens)

func rgb(_ hex: UInt32) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255, alpha: 1)
}
let paper = rgb(0xece4d3)   // n-100
let face = rgb(0x0d0d0d)    // the app icon's tile
// ExtrudedText's wall ramp, lit (near the face) to dark (at the back).
let tones: [[UInt8]] = [[0x5a, 0x58, 0x52], [0x3f, 0x3d, 0x38], [0x2d, 0x2b, 0x28], [0x1a, 0x19, 0x17]]

// MARK: Geometry

let center = CGPoint(x: 178, y: 200)
let tileSide: CGFloat = 104        // macOS 26 draws the 128 pt icon as a 104 pt tile
let tileRadius: CGFloat = 27       // circular stand-in, just inside its continuous corners
let tileRight = center.x + tileSide / 2

// The band: the tile pushed straight right, shrinking evenly, so its edges run
// straight from the tile's right-hand corners to the head.
let startScale: CGFloat = 0.97     // first stamp tucks fully under the tile
let bandEndX: CGFloat = 354        // right edge of the last stamp, inside the head
let bandEndHeight: CGFloat = 40
let stamps = 200

// Head: a plain triangle whose back overlaps the band's end, so they read as one piece.
let headBackX: CGFloat = 340
let headTipX: CGFloat = 388        // the folder starts at 398
let headHalfHeight: CGFloat = 46
func arrowhead(offset: CGPoint = .zero) -> CGPath {
    let path = CGMutablePath()
    path.move(to: CGPoint(x: headTipX + offset.x, y: center.y + offset.y))
    path.addLine(to: CGPoint(x: headBackX + offset.x, y: center.y + headHalfHeight + offset.y))
    path.addLine(to: CGPoint(x: headBackX + offset.x, y: center.y - headHalfHeight + offset.y))
    path.closeSubpath()
    return path
}
// The head's own walls, in ExtrudedText's proportions (down-right, away from the light).
let headDepth = CGSize(width: 0.045 * 110, height: 0.065 * 110)
let headLayers = 24

// Tone along the band: starts partway into the ramp, so the speckle begins
// right at the icon's edge, and reaches the darkest tone at the head.
let bandToneStart = 0.18

// MARK: Walls, painted at cell resolution

let cell: CGFloat = 2  // points per wall cell

/// Stable white-noise threshold per cell, so the grain is random but fixed.
func noise(_ x: Int, _ y: Int) -> Double {
    let s = sin(Double(x) * 12.9898 + Double(y) * 78.233) * 43758.5453
    return s - floor(s)
}

/// Each covered cell gets a depth from 0 (at a face) to 1 (furthest back).
func wallDepths() -> (w: Int, h: Int, depth: [Double?], isHead: [Bool]) {
    let w = Int(W / cell), h = Int(H / cell)
    let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                        space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setShouldAntialias(false)
    ctx.setAllowsAntialiasing(false)
    ctx.translateBy(x: 0, y: CGFloat(h))
    ctx.scaleBy(x: 1 / cell, y: -1 / cell)  // y-down points

    // The band. Green marks its cells.
    let endScale = bandEndHeight / tileSide
    let endCenterX = bandEndX - bandEndHeight / 2
    ctx.setFillColor(red: 0, green: 1, blue: 0, alpha: 1)
    for i in 0...stamps {
        let t = CGFloat(i) / CGFloat(stamps)
        let s = startScale + (endScale - startScale) * t
        let x = center.x + (endCenterX - center.x) * t
        let side = tileSide * s, r = tileRadius * s
        ctx.addPath(CGPath(roundedRect: CGRect(x: x - side / 2, y: center.y - side / 2, width: side, height: side),
                           cornerWidth: r, cornerHeight: r, transform: nil))
        ctx.fillPath()
    }
    // The head's walls on top, far layers first. Blue marks them; red is the layer.
    for layer in stride(from: headLayers, through: 1, by: -1) {
        let k = CGFloat(layer) / CGFloat(headLayers)
        ctx.setFillColor(red: CGFloat(layer) / 255, green: 0, blue: 1, alpha: 1)
        ctx.addPath(arrowhead(offset: CGPoint(x: headDepth.width * k, y: headDepth.height * k)))
        ctx.fillPath()
    }

    let px = ctx.data!.bindMemory(to: UInt8.self, capacity: w * h * 4)
    var depth = [Double?](repeating: nil, count: w * h)
    var isHead = [Bool](repeating: false, count: w * h)
    for y in 0..<h { for x in 0..<w {
        let p = (y * w + x) * 4
        guard px[p + 3] >= 128 else { continue }
        if px[p + 2] > 127 {
            isHead[y * w + x] = true
            depth[y * w + x] = Double(px[p]) / Double(headLayers)
        } else {
            let along = Double(((CGFloat(x) + 0.5) * cell - tileRight) / (headBackX - tileRight))
            depth[y * w + x] = bandToneStart + (1 - bandToneStart) * max(0, min(1, along))
        }
    } }
    return (w, h, depth, isHead)
}

let walls = wallDepths()

/// Ramp color for a cell, dithered between neighboring tones.
func wallColor(_ x: Int, _ y: Int, _ d: Double) -> [UInt8] {
    let tone = max(0, min(1, d)) * Double(tones.count - 1)
    var b = Int(tone)
    if noise(x, y) < tone - Double(b) { b += 1 }
    return tones[min(b, tones.count - 1)]
}

// MARK: Headings

let fontURL = root.appendingPathComponent("CompyCoach/BigShoulders-VariableFont_opsz,wght.ttf")
CTFontManagerRegisterFontsForURL(fontURL as CFURL, .process, nil)

func display(_ capHeight: CGFloat, weight: Double) -> NSFont {
    guard let probe = NSFont(name: "Big Shoulders", size: 100) else {
        fatalError("Couldn't load Big Shoulders from \(fontURL.path)")
    }
    let size = capHeight / (probe.capHeight / 100)
    let base = NSFont(name: "Big Shoulders", size: size)!
    let wght = NSNumber(value: 0x77676874)
    let descriptor = base.fontDescriptor.addingAttributes([
        NSFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String): [wght: weight]
    ])
    return NSFont(descriptor: descriptor, size: size)!
}

let headingFont = display(26, weight: 800)
/// Draws `text` with its cap top-left at `p` (y-down points).
func heading(_ text: String, capTopLeft p: CGPoint) {
    let attrs: [NSAttributedString.Key: Any] = [.font: headingFont, .foregroundColor: face, .kern: 0.01 * headingFont.pointSize]
    let baseline = p.y + headingFont.capHeight
    NSAttributedString(string: text, attributes: attrs).draw(at: CGPoint(x: p.x, y: H - baseline + headingFont.descender))
}

// MARK: Render

func render(scale: CGFloat) -> Data {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(W * scale), pixelsHigh: Int(H * scale),
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: W, height: H)
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    paper.setFill()
    CGRect(x: 0, y: 0, width: W, height: H).fill()

    // Walls: one solid square per cell (AppKit is y-up, cells are y-down).
    func paintCells(head: Bool) {
        for y in 0..<walls.h { for x in 0..<walls.w where walls.isHead[y * walls.w + x] == head {
            guard let d = walls.depth[y * walls.w + x] else { continue }
            let c = wallColor(x, y, d)
            NSColor(srgbRed: CGFloat(c[0]) / 255, green: CGFloat(c[1]) / 255, blue: CGFloat(c[2]) / 255, alpha: 1).setFill()
            CGRect(x: CGFloat(x) * cell, y: H - CGFloat(y + 1) * cell, width: cell, height: cell).fill()
        } }
    }
    paintCells(head: false)
    // The head's walls only on its shadow side: right of its back edge and below
    // its upper edge, so whole cells can't poke out past the crisp face toward the light.
    NSGraphicsContext.saveGraphicsState()
    let tip = CGPoint(x: headTipX, y: center.y), top = CGPoint(x: headBackX, y: center.y - headHalfHeight)
    let far: CGFloat = 1000
    let shadowSide = NSBezierPath()
    for p in [top, CGPoint(x: tip.x + (tip.x - top.x) * far, y: tip.y + (tip.y - top.y) * far),
              CGPoint(x: headBackX, y: H + far)] {
        let q = NSPoint(x: p.x, y: H - p.y)
        if shadowSide.isEmpty { shadowSide.move(to: q) } else { shadowSide.line(to: q) }
    }
    shadowSide.close()
    shadowSide.addClip()
    paintCells(head: true)
    NSGraphicsContext.restoreGraphicsState()

    // Arrowhead face, crisp.
    let ctx = NSGraphicsContext.current!.cgContext
    ctx.saveGState()
    ctx.translateBy(x: 0, y: H)
    ctx.scaleBy(x: 1, y: -1)
    ctx.addPath(arrowhead())
    ctx.setFillColor(face.cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    // Headings, left-aligned with what they name: the tile and the folder.
    heading("DRAG", capTopLeft: CGPoint(x: 126, y: 102))
    heading("INTO", capTopLeft: CGPoint(x: 398, y: 102))

    NSGraphicsContext.current?.flushGraphics()
    NSGraphicsContext.current = nil
    return rep.representation(using: .png, properties: [:])!
}

try! render(scale: 1).write(to: root.appendingPathComponent("dmg/background.png"))
try! render(scale: 2).write(to: root.appendingPathComponent("dmg/background@2x.png"))
print("Wrote dmg/background.png and dmg/background@2x.png")

// Keep clear of what Finder draws on top: both labels, and the folder's alias arrow.
let keepClear: [(String, CGRect)] = [
    ("CompyCoach label", CGRect(x: 134, y: 274, width: 88, height: 20)),
    ("Applications label", CGRect(x: 413, y: 274, width: 88, height: 20)),
    ("alias arrow", CGRect(x: 395, y: 229, width: 33, height: 33)),
]
let head = arrowhead()
for (name, zone) in keepClear {
    var hits = 0
    for y in 0..<walls.h { for x in 0..<walls.w {
        let p = CGPoint(x: (CGFloat(x) + 0.5) * cell, y: (CGFloat(y) + 0.5) * cell)
        guard zone.contains(p) else { continue }
        if walls.depth[y * walls.w + x] != nil || head.contains(p) { hits += 1 }
    } }
    if hits > 0 { print("warning: the arrow covers \(hits) cells of the \(name)") }
}
