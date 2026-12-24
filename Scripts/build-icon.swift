import AppKit

// App icon: a folder and an app whose old look peels off like a sticker, with a new look underneath.
func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

func shadowed(_ blur: CGFloat, _ body: () -> Void) {
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = color(0x1A0B40, 0.38)
    shadow.shadowBlurRadius = blur * NSGraphicsContext.current!.cgContext.ctm.a
    shadow.shadowOffset = NSSize(width: 0, height: -12 * NSGraphicsContext.current!.cgContext.ctm.a)
    shadow.set()
    body()
    NSGraphicsContext.restoreGraphicsState()
}

func draw() {
    let base = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 200, yRadius: 200)
    NSGradient(colors: [color(0x6FD3FF), color(0x6C6BFF), color(0xB04CF0)])!.draw(in: base, angle: -60)

    // Folder
    let back = NSBezierPath(roundedRect: NSRect(x: 214, y: 330, width: 500, height: 400), xRadius: 56, yRadius: 56)
    back.append(NSBezierPath(roundedRect: NSRect(x: 214, y: 600, width: 230, height: 190), xRadius: 56, yRadius: 56))
    back.windingRule = .nonZero
    shadowed(30) { color(0xFFFFFF, 0.72).setFill(); back.fill() }
    let front = NSBezierPath(roundedRect: NSRect(x: 214, y: 300, width: 500, height: 370), xRadius: 60, yRadius: 60)
    NSGradient(colors: [.white, color(0xE3E6FF)])!.draw(in: front, angle: -90)

    // App, with its old look being peeled off like a sticker: underneath, a new look.
    let peel: CGFloat = 200
    let rect = NSRect(x: 474, y: 212, width: 340, height: 340)
    let tile = NSBezierPath(roundedRect: rect, xRadius: 92, yRadius: 92)
    shadowed(44) { color(0xFF8A5C).setFill(); tile.fill() }
    let fold = rect.maxX + rect.maxY - peel   // the fold line is x + y = fold
    NSGradient(colors: [color(0x34E0A1), color(0x0A84FF)])!.draw(in: tile, angle: -60)   // the new look
    NSGraphicsContext.saveGraphicsState()
    let keep = NSBezierPath()
    keep.move(to: .zero); keep.line(to: NSPoint(x: fold, y: 0)); keep.line(to: NSPoint(x: 0, y: fold)); keep.close()
    keep.addClip()
    NSGradient(colors: [color(0xFFC15E), color(0xFF5F8F)])!.draw(in: tile, angle: -60)   // the old look
    NSGraphicsContext.restoreGraphicsState()
    // The flap, folded back over the old look: one smooth teardrop curl, lighter at the fold, rosier at the tip.
    let top = NSPoint(x: rect.maxX - peel, y: rect.maxY), side = NSPoint(x: rect.maxX, y: rect.maxY - peel)
    let tip = NSPoint(x: rect.maxX - peel * 0.86, y: rect.maxY - peel * 0.86)
    let along = CGVector(dx: peel * 0.30, dy: -peel * 0.30)      // the tip's tangent runs parallel to the fold
    let flap = NSBezierPath()
    flap.move(to: top)
    flap.curve(to: tip, controlPoint1: NSPoint(x: top.x - peel * 0.06, y: top.y - peel * 0.42), controlPoint2: NSPoint(x: tip.x - along.dx, y: tip.y - along.dy))
    flap.curve(to: side, controlPoint1: NSPoint(x: tip.x + along.dx, y: tip.y + along.dy), controlPoint2: NSPoint(x: side.x - peel * 0.42, y: side.y - peel * 0.06))
    flap.close()
    shadowed(34) { color(0xFFE3EC).setFill(); flap.fill() }
    NSGradient(colors: [.white, color(0xFFF1F5), color(0xFFC9D8)], atLocations: [0, 0.45, 1], colorSpace: .sRGB)!
        .draw(in: flap, angle: -135)
    // A soft shade along the fold, so it reads as a bend and not a cut.
    NSGraphicsContext.saveGraphicsState()
    flap.addClip()
    let bend = NSBezierPath(); bend.move(to: top); bend.line(to: side)
    bend.lineWidth = peel * 0.10; color(0xE8A9BE, 0.35).setStroke(); bend.stroke()
    NSGraphicsContext.restoreGraphicsState()
}

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = size * scale
        let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
                                     hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: image)
        NSGraphicsContext.current?.cgContext.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
        draw()
        let name = "icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"
        try! image.representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent(name))
    }
}
