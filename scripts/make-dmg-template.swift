// Draws dmg/template@2x.png: a guide for designing the install window's
// background, with the art size, icon spots and label zones from
// dmg/settings.py marked on it, and the exact outlines of the icons as this
// Mac's Finder draws them (from the installed CompyCoach, if there is one).
//
//   swift scripts/make-dmg-template.swift        (run from the repo root)
//
// Design on top of it at 1320 x 800, then export the art (without the guide)
// as dmg/background@2x.png and a 660 x 400 copy as dmg/background.png.

import AppKit

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let settingsURL = root.appendingPathComponent("dmg/settings.py")
guard let settings = try? String(contentsOf: settingsURL, encoding: .utf8) else {
    fatalError("Couldn't read \(settingsURL.path) — run from the repo root.")
}

// Pull the numbers out of settings.py so the guide can't drift from the layout.
func numbers(_ s: Substring) -> [CGFloat] {
    s.split(whereSeparator: { !"0123456789.".contains($0) }).compactMap { Double($0) }.map { CGFloat($0) }
}
func line(_ key: String) -> Substring {
    guard let l = settings.split(separator: "\n").first(where: { $0.hasPrefix(key + " =") }) else {
        fatalError("No \(key) in settings.py")
    }
    return l
}
let art = numbers(line("art_size"))
let (width, height) = (art[0], art[1])
let iconSize = numbers(line("icon_size"))[0]
let textSize = numbers(line("text_size"))[0]
var spots: [(name: String, center: CGPoint)] = []
if let start = settings.range(of: "icon_locations = {") {
    for l in settings[start.upperBound...].split(separator: "\n") {
        if l.contains("}") && !l.contains(":") { break }
        let n = numbers(l.split(separator: ":").last ?? "")
        guard n.count >= 2 else { continue }
        let name = l.contains("Applications") ? "Applications" : "CompyCoach"
        spots.append((name, CGPoint(x: n[n.count - 2], y: n[n.count - 1])))
    }
}

let scale: CGFloat = 2
let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: Int(width * scale), pixelsHigh: Int(height * scale),
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
rep.size = NSSize(width: width, height: height)  // draw in points
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

// Finder measures from the top left; AppKit from the bottom left.
func flip(_ r: CGRect) -> CGRect { CGRect(x: r.minX, y: height - r.maxY, width: r.width, height: r.height) }

let guide = NSColor(srgbRed: 1, green: 0.23, blue: 0.48, alpha: 1)
let ink = NSColor(white: 0.25, alpha: 1)

func text(_ s: String, at p: CGPoint, size: CGFloat = 11, color: NSColor = ink, centered: Bool = false,
          weight: NSFont.Weight = .medium) {
    let style = NSMutableParagraphStyle()
    style.alignment = centered ? .center : .left
    let attrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: size, weight: weight),
        .foregroundColor: color, .paragraphStyle: style,
    ]
    let w: CGFloat = centered ? 300 : width
    let x = centered ? p.x - w / 2 : p.x
    NSString(string: s).draw(in: flip(CGRect(x: x, y: p.y, width: w, height: size * 1.5)), withAttributes: attrs)
}

// Canvas with a 20 pt grid.
NSColor(white: 0.97, alpha: 1).setFill()
CGRect(x: 0, y: 0, width: width, height: height).fill()
NSColor(white: 0.90, alpha: 1).setStroke()
for x in stride(from: CGFloat(20), to: width, by: 20) {
    let p = NSBezierPath(); p.move(to: .init(x: x, y: 0)); p.line(to: .init(x: x, y: height)); p.lineWidth = 0.5; p.stroke()
}
for y in stride(from: CGFloat(20), to: height, by: 20) {
    let p = NSBezierPath(); p.move(to: .init(x: 0, y: y)); p.line(to: .init(x: width, y: y)); p.lineWidth = 0.5; p.stroke()
}

// The icons as this Mac's Finder draws them, at 2x. On macOS 26 the system
// fits the app's full-bleed square into its own rounded tile; macOS 13-15 draw
// the square as is, filling the whole slot.
func systemIcon(_ name: String) -> NSImage {
    if name == "Applications" {
        // Finder shows the symlink as the folder plus its alias arrow: on
        // macOS 26 a 33 pt round badge, measured from a real window.
        let folder = NSWorkspace.shared.icon(forFile: "/Applications")
        return NSImage(size: NSSize(width: iconSize, height: iconSize), flipped: true) { r in
            folder.draw(in: r, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            NSColor(white: 0.93, alpha: 1).setFill()
            NSBezierPath(ovalIn: CGRect(x: 18.5 - 16.5, y: 109.5 - 16.5, width: 33, height: 33)).fill()
            return true
        }
    }
    let installed = "/Applications/CompyCoach.app"
    if FileManager.default.fileExists(atPath: installed) { return NSWorkspace.shared.icon(forFile: installed) }
    return NSImage(contentsOf: root.appendingPathComponent("AppIcon.icns"))!
}
func iconBitmap(_ image: NSImage) -> NSBitmapImageRep {
    let px = Int(iconSize * scale)
    let r = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    r.size = NSSize(width: iconSize, height: iconSize)
    let saved = NSGraphicsContext.current
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: r)
    image.draw(in: NSRect(x: 0, y: 0, width: iconSize, height: iconSize))
    NSGraphicsContext.current?.flushGraphics()
    NSGraphicsContext.current = saved
    return r
}
// Both bitmaps are 8-bit RGBA, top row first.
func opaque(_ r: NSBitmapImageRep, _ x: Int, _ y: Int) -> Bool {
    guard x >= 0, y >= 0, x < r.pixelsWide, y < r.pixelsHigh else { return false }
    return r.bitmapData![y * r.bytesPerRow + x * 4 + 3] > 127
}
func pt(_ v: CGFloat) -> String { v == v.rounded() ? "\(Int(v))" : String(format: "%.1f", v) }

// Outline pixels are painted last, straight into the bitmap.
var outlines: [(origin: CGPoint, bitmap: NSBitmapImageRep)] = []

for spot in spots {
    let c = spot.center
    let slot = CGRect(x: c.x - iconSize / 2, y: c.y - iconSize / 2, width: iconSize, height: iconSize)
    let icon = systemIcon(spot.name)
    let bitmap = iconBitmap(icon)
    outlines.append((slot.origin, bitmap))

    // Faint copy of the real icon.
    icon.draw(in: flip(slot), from: .zero, operation: .sourceOver, fraction: 0.22)

    // Visible shape, in points from the top left of the art.
    var minX = Int.max, minY = Int.max, maxX = -1, maxY = -1
    for y in 0..<bitmap.pixelsHigh { for x in 0..<bitmap.pixelsWide where opaque(bitmap, x, y) {
        minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
    } }
    let shape = CGRect(x: slot.minX + CGFloat(minX) / scale, y: slot.minY + CGFloat(minY) / scale,
                       width: CGFloat(maxX - minX + 1) / scale, height: CGFloat(maxY - minY + 1) / scale)

    // The full slot, dashed.
    let box = NSBezierPath(rect: flip(slot))
    box.lineWidth = 1
    box.setLineDash([4, 3], count: 2, phase: 0)
    guide.setStroke(); box.stroke()

    // Center cross.
    let cross = NSBezierPath()
    cross.move(to: .init(x: c.x - 6, y: height - c.y)); cross.line(to: .init(x: c.x + 6, y: height - c.y))
    cross.move(to: .init(x: c.x, y: height - c.y - 6)); cross.line(to: .init(x: c.x, y: height - c.y + 6))
    cross.lineWidth = 1; cross.stroke()

    let isApp = spot.name != "Applications"
    let notes = isApp ? [
        "\(spot.name) · center \(pt(c.x)), \(pt(c.y))",
        "Solid: macOS 26 tile, \(pt(shape.width)) × \(pt(shape.height)) pt, x \(pt(shape.minX))–\(pt(shape.maxX)), y \(pt(shape.minY))–\(pt(shape.maxY))",
        "Dashed: macOS 13–15 draw the icon as this full \(Int(iconSize)) pt square",
    ] : [
        "\(spot.name) · center \(pt(c.x)), \(pt(c.y))",
        "Solid: folder + arrow, \(pt(shape.width)) × \(pt(shape.height)) pt, x \(pt(shape.minX))–\(pt(shape.maxX)), y \(pt(shape.minY))–\(pt(shape.maxY))",
        "Includes the round alias arrow Finder adds at its bottom left",
    ]
    for (i, note) in notes.enumerated() {
        text(note, at: CGPoint(x: c.x, y: slot.minY - 12 - CGFloat(notes.count - i) * 11),
             size: i == 0 ? 9 : 8, color: guide, centered: true)
    }

    // Finder's label sits just under the icon. Measured on macOS 26 at 13 pt:
    // ink runs from 79 pt (cap top) to 89 pt (descenders) below the center.
    let labelZone = CGRect(x: c.x - 80, y: c.y + iconSize / 2 + 10, width: 160, height: textSize + 8)
    guide.withAlphaComponent(0.12).setFill()
    NSBezierPath(roundedRect: flip(labelZone), xRadius: 4, yRadius: 4).fill()
    text(spot.name, at: CGPoint(x: c.x, y: labelZone.minY + 1.5), size: textSize, color: ink, centered: true, weight: .regular)
    text("Finder label: dark or light text, picked to suit the art behind it",
         at: CGPoint(x: c.x, y: labelZone.maxY + 4), size: 8, color: guide, centered: true)
}

text("\(Int(width)) × \(Int(height)) pt art (Finder's title bar sits above it, not in the image)",
     at: CGPoint(x: 12, y: height - 40), size: 10)
text("Export dmg/background.png at \(Int(width)) × \(Int(height)) and dmg/background@2x.png at \(Int(width * scale)) × \(Int(height * scale))",
     at: CGPoint(x: 12, y: height - 24), size: 10)

// Trace each icon's edge at full resolution.
NSGraphicsContext.current?.flushGraphics()
NSGraphicsContext.current = nil
let edgeRGBA: [UInt8] = [255, 59, 122, 255]  // guide pink
for (origin, bitmap) in outlines {
    let ox = Int(origin.x * scale), oy = Int(origin.y * scale)
    for y in 0..<bitmap.pixelsHigh { for x in 0..<bitmap.pixelsWide where opaque(bitmap, x, y) {
        let edge = !opaque(bitmap, x - 1, y) || !opaque(bitmap, x + 1, y) || !opaque(bitmap, x, y - 1) || !opaque(bitmap, x, y + 1)
        if edge {
            let i = (oy + y) * rep.bytesPerRow + (ox + x) * 4
            for k in 0..<4 { rep.bitmapData![i + k] = edgeRGBA[k] }
        }
    } }
}

let out = root.appendingPathComponent("dmg/template@2x.png")
try! rep.representation(using: .png, properties: [:])!.write(to: out)
print("Wrote \(out.path)")
