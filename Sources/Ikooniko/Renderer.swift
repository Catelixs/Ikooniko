import AppKit
import CoreImage
import SwiftUI

/// Draws a design. All measures are for an icon of 1024 by 1024, where the tile is 824 wide, as Apple does it.
enum Renderer {
    static let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    /// The front of the folder of macOS.
    static let folderFront = CGRect(x: 62, y: 148, width: 900, height: 590)

    /// The whole folder with its tab. Measured, because another macOS draws another folder.
    static let folderBody: CGRect = {
        let usual = CGRect(x: 42, y: 136, width: 939, height: 754), side = 256
        guard let plain = plainFolder(side), let context = Bitmap.context(side, side) else { return usual }
        context.draw(plain, in: CGRect(x: 0, y: 0, width: side, height: side))
        guard let data = context.data?.bindMemory(to: UInt8.self, capacity: side * side * 4) else { return usual }
        var found = CGRect.null
        for y in 0..<side { for x in 0..<side where data[(y * side + x) * 4 + 3] > 20 { found = found.union(CGRect(x: x * 4, y: (side - 1 - y) * 4, width: 4, height: 4)) } }
        return found.width > 400 && found.height > 400 ? found : usual
    }()

    /// A point turned around 0. In small steps, because older Swift versions give up on long sums.
    static func turned(_ x: CGFloat, _ y: CGFloat, by angle: CGFloat) -> CGPoint {
        let along: CGFloat = CoreGraphics.cos(angle), up: CGFloat = CoreGraphics.sin(angle)
        return CGPoint(x: x * along - y * up, y: x * up + y * along)
    }

    /// A point on a circle.
    private static func around(_ middle: CGPoint, _ angle: CGFloat, _ radius: CGFloat) -> CGPoint {
        let step = turned(radius, 0, by: angle)
        return CGPoint(x: middle.x + step.x, y: middle.y + step.y)
    }

    /// Where something is on the icon.
    struct Place {
        var middle: CGPoint
        var size: CGSize
        /// In degrees, to the right.
        var turn: Double
        /// How far it goes from `x` 0 to 1, and the same for `y`.
        var reach: CGSize
        /// These follow a picture that is turned.
        var turnsAlong = false

        /// A step on the icon as a step of `x` and `y`.
        func step(_ x: Double, _ y: Double) -> CGPoint {
            let moved = Renderer.turned(x, y, by: turnsAlong ? turn * .pi / 180 : 0)
            return CGPoint(x: reach.width > 1 ? moved.x / reach.width : 0, y: reach.height > 1 ? moved.y / reach.height : 0)
        }
        func contains(_ point: CGPoint) -> Bool {
            let own = Renderer.turned(point.x - middle.x, point.y - middle.y, by: turn * .pi / 180)
            return abs(own.x) <= size.width / 2 && abs(own.y) <= size.height / 2
        }
    }

    static func place(_ design: Design) -> Place? {
        var picture = CGSize(width: 1, height: 1)
        if design.content == .image {
            guard let image = Images.load(design.image) else { return nil }
            picture = CGSize(width: image.width, height: image.height)
        }
        return place(design, picture)
    }

    private static func place(_ design: Design, _ picture: CGSize) -> Place {
        let onFolder = design.base == .folder, middle = onFolder ? CGPoint(x: folderFront.midX, y: folderFront.midY) : CGPoint(x: 512, y: 512)
        if design.coversFolder {
            // Large enough to reach every corner, also when it is turned. Then x and y go from one edge of the picture to the other.
            let angle: CGFloat = design.turn * .pi / 180, body = folderBody
            let along: CGFloat = abs(CoreGraphics.cos(angle)), up: CGFloat = abs(CoreGraphics.sin(angle))
            let need = CGSize(width: along * body.width + up * body.height, height: up * body.width + along * body.height)
            let scale = max(need.width / picture.width, need.height / picture.height) * max(1, design.size), size = CGSize(width: picture.width * scale, height: picture.height * scale)
            let reach = CGSize(width: size.width - need.width, height: size.height - need.height), x = design.x * reach.width, y = design.y * reach.height
            let moved = turned(x, y, by: -angle)
            return Place(middle: CGPoint(x: body.midX + moved.x, y: body.midY + moved.y), size: size, turn: design.turn, reach: reach, turnsAlong: true)
        }
        var box: CGSize
        switch design.content {
        case .none: box = .zero
        // Exactly over the original on a tile; as large as the front allows on a folder.
        case .original: box = onFolder ? CGSize(width: 640, height: 640) : CGSize(width: 1024, height: 1024)
        case .image:
            let area = onFolder ? CGSize(width: 520, height: 520) : body.size, across = area.width / picture.width, up = area.height / picture.height
            let scale = !onFolder && design.shape != .free ? max(across, up) : min(across, up)
            box = CGSize(width: picture.width * scale, height: picture.height * scale)
        case .symbol, .text: box = onFolder ? CGSize(width: 520, height: 520) : body.size
        }
        box = CGSize(width: box.width * design.size, height: box.height * design.size)
        return Place(middle: CGPoint(x: middle.x + design.x * 824, y: middle.y + design.y * 824), size: box, turn: design.turn, reach: CGSize(width: 824, height: 824))
    }

    /// What the design is for.
    struct Subject {
        let original: (Int) -> CGImage?
        let isFolder: Bool
        init(isFolder: Bool, _ original: @escaping (Int) -> CGImage?) { (self.isFolder, self.original) = (isFolder, original) }
    }

    static func image(_ design: Design, for subject: Subject, pixels: Int) -> CGImage? {
        guard let context = Bitmap.context(pixels, pixels) else { return nil }
        let k = CGFloat(pixels) / 1024
        context.scaleBy(x: k, y: k)
        let all = CGRect(x: 0, y: 0, width: 1024, height: 1024)
        let shape = design.base == .tile ? path(design.shape, corner: design.corner) : nil

        if design.base == .folder {
            if let folder = folder(design, subject, pixels) {
                context.draw(folder, in: all)
                if design.pattern != .none {
                    context.saveGState()
                    context.clip(to: all, mask: folder)
                    context.clip(to: folderFront)
                    pattern(context, design, folderFront)
                    context.restoreGState()
                }
            }
        } else if let shape, design.fill != .none {
            context.saveGState()
            context.setAlpha(design.fillOpacity)
            if design.lift > 0 { context.setShadow(offset: CGSize(width: 0, height: -10 * k), blur: 22 * k, color: CGColor(gray: 0, alpha: design.lift)) }
            context.beginTransparencyLayer(auxiliaryInfo: nil)
            context.addPath(shape)
            context.setFillColor(NSColor(hex: design.colour).cgColor)
            context.fillPath()
            context.addPath(shape)
            context.clip()
            if design.fill == .gradient { gradient(context, design, body) }
            if design.pattern != .none { pattern(context, design, body.insetBy(dx: -12, dy: -12)) }
            context.endTransparencyLayer()
            context.restoreGState()
        }

        func layers(behind: Bool) {
            for layer in design.layers where layer.isBehind == behind {
                context.saveGState()
                if layer.staysInside {
                    if let shape { context.addPath(shape); context.clip() } else if design.base == .folder, let folder = plainFolder(pixels) { context.clip(to: all, mask: folder) }
                }
                content(context, layer.design(on: design.base), subject, pixels, k)
                context.restoreGState()
            }
        }
        layers(behind: true)
        context.saveGState()
        if let shape { context.addPath(shape); context.clip() }
        if design.coversFolder { cover(context, design, pixels) } else { content(context, design, subject, pixels, k) }
        context.restoreGState()

        if design.gloss > 0 {
            // Only on what was drawn already, so it follows every shape.
            context.saveGState()
            context.setBlendMode(.sourceAtop)
            context.addEllipse(in: CGRect(x: -260, y: 500, width: 1544, height: 900))
            context.clip()
            let colours = [CGColor(gray: 1, alpha: 0.12 * design.gloss), CGColor(gray: 1, alpha: 0.62 * design.gloss)] as CFArray
            if let shine = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colours, locations: [0, 1]) {
                context.drawLinearGradient(shine, start: CGPoint(x: 512, y: 500), end: CGPoint(x: 512, y: 924), options: [.drawsAfterEndLocation])
            }
            context.restoreGState()
        }
        if let shape, design.depth > 0 { relief(context, design, shape, k) }
        if let shape, design.border > 0 {
            context.saveGState()
            context.addPath(shape)
            context.clip()
            context.addPath(shape)
            context.setLineWidth(design.border * 824 * 2)
            context.setStrokeColor(NSColor(hex: design.borderColour).cgColor)
            context.strokePath()
            context.restoreGState()
        }
        layers(behind: false)
        if design.badge != .none { badge(context, design, k) }
        return context.makeImage()
    }

    // MARK: Parts

    /// Light falls from above: the upper edge is lit, the lower one is in the shade.
    private static func relief(_ context: CGContext, _ design: Design, _ shape: CGPath, _ k: CGFloat) {
        // The shadow of everything around the shape, that falls into it.
        let around = CGMutablePath()
        around.addRect(CGRect(x: -512, y: -512, width: 2048, height: 2048))
        around.addPath(shape)
        for (light, y, strength) in [(1.0, -34.0, 0.8), (0.0, 34.0, 0.6)] {
            context.saveGState()
            context.setBlendMode(.sourceAtop)
            context.addPath(shape)
            context.clip()
            context.setShadow(offset: CGSize(width: 0, height: y * k), blur: 52 * k, color: CGColor(gray: light, alpha: strength * design.depth))
            context.addPath(around)
            context.setFillColor(CGColor(gray: light, alpha: 1))
            context.fillPath(using: .evenOdd)
            context.restoreGState()
        }
    }

    static func path(_ shape: Design.Shape, corner: Double = 0.13) -> CGPath? {
        switch shape {
        case .free: return nil
        case .squircle: return RoundedRectangle(cornerRadius: 215, style: .continuous).path(in: body).cgPath
        case .rounded: return CGPath(roundedRect: body, cornerWidth: body.width * corner, cornerHeight: body.width * corner, transform: nil)
        case .circle: return CGPath(ellipseIn: body.insetBy(dx: -12, dy: -12), transform: nil)
        case .square: return CGPath(rect: body, transform: nil)
        case .hexagon:
            let sharp = CGMutablePath(), radius = 400.0
            for index in 0..<6 {
                let point = around(CGPoint(x: 512, y: 512), Double(index) * .pi / 3 + .pi / 2, radius)
                if index == 0 { sharp.move(to: point) } else { sharp.addLine(to: point) }
            }
            sharp.closeSubpath()
            // The thick outline makes the corners round.
            return sharp.union(sharp.copy(strokingWithWidth: 90, lineCap: .round, lineJoin: .round, miterLimit: 10))
        case .flower:
            var flower = CGPath(ellipseIn: CGRect(x: 262, y: 262, width: 500, height: 500), transform: nil)
            for index in 0..<8 {
                let radius = 132.0, petal = around(CGPoint(x: 512, y: 512), Double(index) * .pi / 4, 288)
                flower = flower.union(CGPath(ellipseIn: CGRect(x: petal.x - radius, y: petal.y - radius, width: radius * 2, height: radius * 2), transform: nil))
            }
            return flower
        case .leaf:
            // Two corners round, two almost sharp.
            let leaf = CGMutablePath(), large = 380.0, small = 70.0
            leaf.move(to: CGPoint(x: body.minX, y: body.midY))
            for (x, y, nextX, nextY, radius) in [(body.minX, body.maxY, body.maxX, body.maxY, large), (body.maxX, body.maxY, body.maxX, body.minY, small),
                                                 (body.maxX, body.minY, body.minX, body.minY, large), (body.minX, body.minY, body.minX, body.midY, small)] {
                leaf.addArc(tangent1End: CGPoint(x: x, y: y), tangent2End: CGPoint(x: nextX, y: nextY), radius: radius)
            }
            leaf.closeSubpath()
            return leaf
        case .drop:
            let drop = CGMutablePath()
            drop.move(to: CGPoint(x: 512, y: 944))
            drop.addCurve(to: CGPoint(x: 862, y: 430), control1: CGPoint(x: 600, y: 800), control2: CGPoint(x: 862, y: 640))
            drop.addArc(center: CGPoint(x: 512, y: 430), radius: 350, startAngle: 0, endAngle: .pi, clockwise: true)
            drop.addCurve(to: CGPoint(x: 512, y: 944), control1: CGPoint(x: 162, y: 640), control2: CGPoint(x: 424, y: 800))
            drop.closeSubpath()
            return drop
        case .shield:
            let shield = CGMutablePath()
            shield.move(to: CGPoint(x: 512, y: 934))
            shield.addCurve(to: CGPoint(x: 884, y: 826), control1: CGPoint(x: 620, y: 860), control2: CGPoint(x: 750, y: 826))
            shield.addCurve(to: CGPoint(x: 512, y: 80), control1: CGPoint(x: 904, y: 460), control2: CGPoint(x: 780, y: 190))
            shield.addCurve(to: CGPoint(x: 140, y: 826), control1: CGPoint(x: 244, y: 190), control2: CGPoint(x: 120, y: 460))
            shield.addCurve(to: CGPoint(x: 512, y: 934), control1: CGPoint(x: 274, y: 826), control2: CGPoint(x: 404, y: 860))
            shield.closeSubpath()
            return shield
        case .heart:
            let heart = CGMutablePath()
            heart.move(to: CGPoint(x: 512, y: 96))
            heart.addCurve(to: CGPoint(x: 80, y: 650), control1: CGPoint(x: 400, y: 220), control2: CGPoint(x: 80, y: 400))
            heart.addCurve(to: CGPoint(x: 512, y: 770), control1: CGPoint(x: 80, y: 940), control2: CGPoint(x: 420, y: 980))
            heart.addCurve(to: CGPoint(x: 944, y: 650), control1: CGPoint(x: 604, y: 980), control2: CGPoint(x: 944, y: 940))
            heart.addCurve(to: CGPoint(x: 512, y: 96), control1: CGPoint(x: 944, y: 400), control2: CGPoint(x: 624, y: 220))
            heart.closeSubpath()
            return heart
        case .star:
            let star = CGMutablePath()
            for index in 0..<10 {
                let radius = index.isMultiple(of: 2) ? 385.0 : 235.0, point = around(CGPoint(x: 512, y: 490), Double(index) * .pi / 5 + .pi / 2, radius)
                if index == 0 { star.move(to: point) } else { star.addLine(to: point) }
            }
            star.closeSubpath()
            return star.union(star.copy(strokingWithWidth: 120, lineCap: .round, lineJoin: .round, miterLimit: 10))
        }
    }

    private static func gradient(_ context: CGContext, _ design: Design, _ rect: CGRect) {
        var colours = [design.colour, design.colour3, design.colour2].filter { !$0.isEmpty }.map { NSColor(hex: $0).cgColor }
        // Around: back to the first colour, without a hard line.
        if design.blend == .turning { colours.append(colours[0]) }
        guard let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colours as CFArray, locations: nil) else { return }
        let turn = design.angle * .pi / 180, middle = CGPoint(x: rect.midX, y: rect.midY)
        switch design.blend {
        case .line:
            let dx: CGFloat = CoreGraphics.sin(turn), dy: CGFloat = CoreGraphics.cos(turn), half: CGFloat = (abs(dx) * rect.width + abs(dy) * rect.height) / 2
            context.drawLinearGradient(gradient, start: CGPoint(x: middle.x - dx * half, y: middle.y + dy * half),
                                       end: CGPoint(x: middle.x + dx * half, y: middle.y - dy * half), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        case .round: context.drawRadialGradient(gradient, startCenter: middle, startRadius: 0, endCenter: middle, endRadius: max(rect.width, rect.height) * 0.62, options: [.drawsAfterEndLocation])
        case .turning:
            // In narrow slices, each a little over the next, so no gaps show.
            let parts = 240, stops = colours.compactMap { NSColor(cgColor: $0) }, radius = hypot(rect.width, rect.height)
            for index in 0..<parts {
                let place = Double(index) / Double(parts) * Double(stops.count - 1), stop = min(Int(place), stops.count - 2)
                let slice: Double = 2 * .pi / Double(parts), angle: Double = .pi / 2 - turn - Double(index) * slice, end: Double = angle - slice * (index == parts - 1 ? 1 : 1.6)
                context.setFillColor((stops[stop].blended(withFraction: place - Double(stop), of: stops[stop + 1]) ?? stops[stop]).cgColor)
                context.move(to: middle)
                context.addLine(to: around(middle, angle, radius))
                context.addLine(to: around(middle, end, radius))
                context.fillPath()
            }
        }
    }

    private static func pattern(_ context: CGContext, _ design: Design, _ rect: CGRect) {
        let step = design.patternSize * 824, colour = NSColor(hex: design.patternColour).withAlphaComponent(design.patternStrength).cgColor, path = CGMutablePath()
        context.saveGState()
        defer { context.restoreGState() }
        context.setFillColor(colour)
        context.setStrokeColor(colour)
        let across = Int(rect.width / step) + 2, up = Int(rect.height / step) + 2
        // From the middle, so both sides are the same.
        func x(_ index: Int) -> CGFloat { rect.midX + CGFloat(index) * step }
        func y(_ index: Int) -> CGFloat { rect.midY + CGFloat(index) * step }
        switch design.pattern {
        case .none: return
        case .dots:
            for row in -up / 2 - 1...up / 2 + 1 {
                for column in -across / 2 - 1...across / 2 + 1 {
                    path.addEllipse(in: CGRect(x: x(column) + (row.isMultiple(of: 2) ? 0 : step / 2), y: y(row), width: 0, height: 0).insetBy(dx: -step * 0.2, dy: -step * 0.2))
                }
            }
            context.addPath(path)
            context.fillPath()
        case .stripes:
            for index in -across - 1...across + 1 {
                path.move(to: CGPoint(x: x(index) - rect.height / 2, y: rect.minY))
                path.addLine(to: CGPoint(x: x(index) + rect.height / 2, y: rect.maxY))
            }
            context.addPath(path)
            context.setLineWidth(step * 0.35)
            context.strokePath()
        case .grid:
            // Rectangles in one path, so crossings do not get darker.
            for index in -across / 2 - 1...across / 2 + 1 { path.addRect(CGRect(x: x(index) - step * 0.04, y: rect.minY, width: step * 0.08, height: rect.height)) }
            for index in -up / 2 - 1...up / 2 + 1 { path.addRect(CGRect(x: rect.minX, y: y(index) - step * 0.04, width: rect.width, height: step * 0.08)) }
            context.addPath(path)
            context.fillPath()
        case .waves:
            for row in -up / 2 - 1...up / 2 + 1 {
                path.move(to: CGPoint(x: x(-across / 2 - 1), y: y(row)))
                for column in -across / 2 - 1...across / 2 + 1 {
                    path.addQuadCurve(to: CGPoint(x: x(column) + step / 2, y: y(row)), control: CGPoint(x: x(column) + step / 4, y: y(row) + step * 0.4))
                    path.addQuadCurve(to: CGPoint(x: x(column + 1), y: y(row)), control: CGPoint(x: x(column) + step * 0.75, y: y(row) - step * 0.4))
                }
            }
            context.addPath(path)
            context.setLineWidth(step * 0.14)
            context.strokePath()
        case .checks:
            for row in -up / 2 - 1...up / 2 + 1 { for column in -across / 2 - 1...across / 2 + 1 where (row + column).isMultiple(of: 2) { path.addRect(CGRect(x: x(column), y: y(row), width: step, height: step)) } }
            context.addPath(path)
            context.fillPath()
        case .rays:
            // The size decides how many there are.
            let count = max(4, Int((1.6 / design.patternSize).rounded())), middle = CGPoint(x: rect.midX, y: rect.midY), radius = hypot(rect.width, rect.height)
            for index in 0..<count {
                let from: Double = Double(index) / Double(count) * 2 * .pi, to: Double = from + .pi / Double(count)
                path.move(to: middle)
                path.addLine(to: around(middle, from, radius))
                path.addLine(to: around(middle, to, radius))
                path.closeSubpath()
            }
            context.addPath(path)
            context.fillPath()
        }
    }

    private static func content(_ context: CGContext, _ design: Design, _ subject: Subject, _ pixels: Int, _ k: CGFloat) {
        let onFolder = design.base == .folder
        var picture: CGImage?
        switch design.content {
        case .none: return
        case .original:
            // A folder on itself would only show another folder.
            guard !(onFolder && subject.isFolder) else { return }
            picture = subject.original(pixels)
        case .image: picture = Images.load(design.image)
        case .symbol, .text:
            let area = onFolder ? 520.0 : 824.0, sharp = max(32, Int(area * design.size * k))
            picture = design.content == .symbol ? glyph(symbol: design.symbol, design.ink, sharp, design.weight) : glyph(text: design.text, design.ink, sharp, font: design.font)
        }
        guard var picture else { return }
        let spot = Self.place(design, CGSize(width: picture.width, height: picture.height)), box = spot.size
        context.setAlpha(design.opacity)
        if !design.isPlain, design.content == .original || design.content == .image { picture = filtered(picture, design) }
        context.translateBy(x: spot.middle.x, y: spot.middle.y)
        context.rotate(by: -design.turn * .pi / 180)
        if design.shadow > 0 {
            // A coloured one is a glow, so it is stronger and not only below.
            let isGlow = design.shadowColour != "#000000"
            context.setShadow(offset: CGSize(width: 0, height: isGlow ? 0 : -14 * k * design.shadow), blur: (isGlow ? 90 : 44) * k * design.shadow,
                              color: NSColor(hex: design.shadowColour).withAlphaComponent((isGlow ? 1 : 0.6) * design.shadow).cgColor)
        }
        func flip() { if design.flip { context.scaleBy(x: -1, y: 1) } }
        let place = CGRect(x: -box.width / 2, y: -box.height / 2, width: box.width, height: box.height)
        if design.outline > 0, let edge = silhouette(picture, design.outlineColour) {
            // Together one layer, so there is one shadow and one opacity.
            context.beginTransparencyLayer(auxiliaryInfo: nil)
            flip()
            let radius = design.outline * 824
            for index in 0..<32 {
                let step = around(.zero, Double(index) * .pi / 16, radius)
                context.draw(edge, in: place.offsetBy(dx: step.x, dy: step.y))
            }
            context.draw(picture, in: place)
            context.endTransparencyLayer()
        } else {
            flip()
            context.draw(picture, in: place)
        }
    }

    /// The image as if it is printed on the folder: cut to its shape, with the fold and the shadows of the folder over it.
    private static func cover(_ context: CGContext, _ design: Design, _ pixels: Int) {
        guard var picture = Images.load(design.image), let folder = plainFolder(pixels), let light = light(folder), let sheet = Bitmap.context(pixels, pixels), let print = Bitmap.context(pixels, pixels) else { return }
        if !design.isPlain { picture = filtered(picture, design) }
        let spot = place(design, CGSize(width: picture.width, height: picture.height)), k = CGFloat(pixels) / 1024, all = CGRect(x: 0, y: 0, width: pixels, height: pixels)
        sheet.interpolationQuality = .high
        sheet.scaleBy(x: k, y: k)
        sheet.translateBy(x: spot.middle.x, y: spot.middle.y)
        sheet.rotate(by: -design.turn * .pi / 180)
        if design.flip { sheet.scaleBy(x: -1, y: 1) }
        sheet.draw(picture, in: CGRect(x: -spot.size.width / 2, y: -spot.size.height / 2, width: spot.size.width, height: spot.size.height))
        guard let drawn = sheet.makeImage() else { return }
        print.draw(drawn, in: all)
        // Only where the image is: a see-through part shows the folder itself.
        print.clip(to: all, mask: drawn)
        print.setBlendMode(.multiply)
        print.draw(light, in: all)
        guard let done = print.makeImage() else { return }
        let whole = CGRect(x: 0, y: 0, width: 1024, height: 1024)
        context.clip(to: whole, mask: folder)
        context.setAlpha(design.opacity)
        context.draw(done, in: whole)
    }

    private static func filtered(_ picture: CGImage, _ design: Design) -> CGImage {
        let input = CIImage(cgImage: picture)
        var output = input
        switch design.filter {
        case .none: break
        case .grey: output = input.applyingFilter("CIPhotoEffectMono")
        case .invert: output = input.applyingFilter("CIColorInvert")
        case .duotone:
            output = input.applyingFilter("CIFalseColor", parameters: ["inputColor0": CIColor(color: NSColor(hex: design.dark)) ?? .black, "inputColor1": CIColor(color: NSColor(hex: design.light)) ?? .white])
        }
        if design.filter != .none, design.strength < 1 { output = input.applyingFilter("CIDissolveTransition", parameters: [kCIInputTargetImageKey: output, kCIInputTimeKey: design.strength]) }
        if design.brightness != 0 || design.saturation != 1 || design.contrast != 1 {
            output = output.applyingFilter("CIColorControls", parameters: [kCIInputBrightnessKey: design.brightness, kCIInputSaturationKey: design.saturation, kCIInputContrastKey: design.contrast])
        }
        // As a part of the picture, so every size of the icon looks the same.
        let side = max(input.extent.width, input.extent.height), amount = design.effectSize
        switch design.effect {
        case .none: break
        case .pixels:
            // Whole squares: from 32 across to 8.
            let count = (32 - 24 * amount).rounded()
            output = output.clampedToExtent().applyingFilter("CIPixellate", parameters: [kCIInputScaleKey: side / count, kCIInputCenterKey: CIVector(x: 0, y: 0)]).cropped(to: input.extent)
        case .poster: output = output.applyingFilter("CIColorPosterize", parameters: ["inputLevels": (8 - 6 * amount).rounded()])
        case .print:
            // The raster fills the see-through parts too, so the outline of the picture cuts it.
            output = output.applyingFilter("CICMYKHalftone", parameters: [kCIInputWidthKey: side * (0.012 + 0.03 * amount), kCIInputCenterKey: CIVector(x: input.extent.midX, y: input.extent.midY), "inputSharpness": 0.7])
                .cropped(to: input.extent).applyingFilter("CISourceInCompositing", parameters: [kCIInputBackgroundImageKey: input])
        case .soft: output = output.applyingGaussianBlur(sigma: side * 0.05 * amount).cropped(to: input.extent)
        }
        return Bitmap.ci.createCGImage(output, from: input.extent) ?? picture
    }

    /// The same outline in one colour.
    private static func silhouette(_ picture: CGImage, _ hex: String) -> CGImage? {
        guard let context = Bitmap.context(picture.width, picture.height) else { return nil }
        let all = CGRect(x: 0, y: 0, width: picture.width, height: picture.height)
        context.draw(picture, in: all)
        context.setBlendMode(.sourceIn)
        context.setFillColor(NSColor(hex: hex).cgColor)
        context.fill(all)
        return context.makeImage()
    }

    /// A symbol of Apple, as large as fits in a square.
    static func glyph(symbol name: String, _ ink: String, _ pixels: Int, _ weight: Design.Weight = .thick) -> CGImage? {
        let weights: [Design.Weight: NSFont.Weight] = [.thin: .thin, .normal: .regular, .thick: .semibold, .extra: .black]
        guard let symbol = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: CGFloat(pixels), weight: weights[weight] ?? .semibold).applying(.init(paletteColors: [NSColor(hex: ink)]))) else { return nil }
        return Bitmap.draw(pixels, pixels) { all in
            let scale = min(all.width / symbol.size.width, all.height / symbol.size.height), size = CGSize(width: symbol.size.width * scale, height: symbol.size.height * scale)
            symbol.draw(in: NSRect(x: all.midX - size.width / 2, y: all.midY - size.height / 2, width: size.width, height: size.height))
        }
    }

    private static let parts = NSCache<NSString, NSValue>()

    /// How much of its square a symbol or text takes: a word is wide and low.
    static func part(_ design: Design) -> CGSize {
        let key = "\(design.content)|\(design.content == .symbol ? design.symbol : design.text)|\(design.font)|\(design.weight)" as NSString, side = 64
        if let known = parts.object(forKey: key) { return known.sizeValue }
        var found = CGSize(width: 1, height: 1)
        if let glyph = design.content == .symbol ? glyph(symbol: design.symbol, "#FFFFFF", side, design.weight) : glyph(text: design.text, "#FFFFFF", side, font: design.font), let context = Bitmap.context(side, side) {
            context.draw(glyph, in: CGRect(x: 0, y: 0, width: side, height: side))
            if let data = context.data?.bindMemory(to: UInt8.self, capacity: side * side * 4) {
                // It is in the middle, so the farthest point on either side counts.
                var (across, up) = (0, 0)
                for y in 0..<side { for x in 0..<side where data[(y * side + x) * 4 + 3] > 20 { (across, up) = (max(across, abs(2 * x + 1 - side) + 1), max(up, abs(2 * y + 1 - side) + 1)) } }
                if across > 0 { found = CGSize(width: max(0.1, Double(across) / Double(side)), height: max(0.1, Double(up) / Double(side))) }
            }
        }
        parts.setObject(NSValue(size: found), forKey: key)
        return found
    }

    /// The fonts of macOS that every Mac has.
    static let letters: [(id: String, design: NSFontDescriptor.SystemDesign)] = [("", .rounded), ("system", .default), ("serif", .serif), ("mono", .monospaced)]

    /// A font that is not on this Mac becomes the usual one.
    static func font(_ name: String, _ size: CGFloat) -> NSFont {
        let system = NSFont.systemFont(ofSize: size, weight: .bold)
        if let own = letters.first(where: { $0.id == name }) { return system.fontDescriptor.withDesign(own.design).flatMap { NSFont(descriptor: $0, size: size) } ?? system }
        let plain = NSFontDescriptor(fontAttributes: [.family: name])
        guard let font = NSFont(descriptor: plain.withSymbolicTraits(.bold), size: size) ?? NSFont(descriptor: plain, size: size), font.familyName == name else { return self.font("", size) }
        return font
    }

    static func glyph(text: String, _ ink: String, _ pixels: Int, font: String = "") -> CGImage? {
        guard !text.isEmpty else { return nil }
        func line(_ size: CGFloat) -> CTLine {
            CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: Self.font(font, size), .foregroundColor: NSColor(hex: ink)]))
        }
        guard let context = Bitmap.context(pixels, pixels) else { return nil }
        // What is really drawn, not the room a line of text takes.
        let rough = CTLineGetBoundsWithOptions(line(100), .useGlyphPathBounds), usual = CTLineGetBoundsWithOptions(line(100), [])
        let bounds = rough.width > 1 ? rough.union(CTLineGetImageBounds(line(100), context)) : usual
        let area = bounds.isNull || bounds.width < 1 ? usual : bounds
        let scale = CGFloat(pixels) / max(area.width, area.height, 1) * 0.98
        // The same line, only drawn larger or smaller: small letters of macOS stand wider apart, and then the last one falls off.
        context.translateBy(x: CGFloat(pixels) / 2 - area.midX * scale, y: CGFloat(pixels) / 2 - area.midY * scale)
        context.scaleBy(x: scale, y: scale)
        context.textPosition = .zero
        CTLineDraw(line(100), context)
        return context.makeImage()
    }

    private static func badge(_ context: CGContext, _ design: Design, _ k: CGFloat) {
        let side = design.badgeSize * 1024, near = 40 + side / 2, far = 1024 - near
        let left = design.badgeCorner == .topLeft || design.badgeCorner == .bottomLeft, top = design.badgeCorner == .topLeft || design.badgeCorner == .topRight
        let circle = CGRect(x: (left ? near : far) - side / 2, y: (top ? far : near) - side / 2, width: side, height: side)
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: -8 * k), blur: 24 * k, color: CGColor(gray: 0, alpha: 0.4))
        context.setFillColor(NSColor(hex: design.badgeColour).cgColor)
        switch design.badgePlate {
        case .circle: context.fillEllipse(in: circle)
        case .tile:
            context.addPath(RoundedRectangle(cornerRadius: side * 0.26, style: .continuous).path(in: circle).cgPath)
            context.fillPath()
        case .none: break
        }
        context.restoreGState()
        let room = design.badgePlate == .none ? 0 : side * 0.22, inside = circle.insetBy(dx: room, dy: room), sharp = max(16, Int(inside.width * k))
        if let glyph = design.badge == .symbol ? glyph(symbol: design.badgeSymbol, design.badgeInk, sharp) : glyph(text: design.badgeText, design.badgeInk, sharp) { context.draw(glyph, in: inside) }
    }

    // MARK: Folder

    /// The folder of this macOS version, so a coloured one fits with the others.
    static func plainFolder(_ pixels: Int) -> CGImage? {
        Bitmap.draw(pixels, pixels) { NSWorkspace.shared.icon(for: .folder).draw(in: $0) }
    }

    private static let folders = NSCache<NSString, CGImage>()

    private static func folder(_ design: Design, _ subject: Subject, _ pixels: Int) -> CGImage? {
        // Downloads and such have a sign on them. It stays, unless something else comes in its place.
        if subject.isFolder, design.content == .none || design.content == .original, let own = subject.original(pixels) {
            guard design.fill != .none, let own = Bitmap.draw(pixels, pixels, { NSImage(cgImage: own, size: .zero).draw(in: $0) }) else { return own }
            return tinted(own, design)
        }
        let key = "\(design.fill)\(design.colour)\(design.colour2)\(design.colour3)\(design.blend)\(design.angle)\(pixels)" as NSString
        if let known = folders.object(forKey: key) { return known }
        guard let plain = plainFolder(pixels) else { return nil }
        let result = design.fill == .none ? plain : tinted(plain, design) ?? plain
        folders.setObject(result, forKey: key)
        return result
    }

    /// Light and shadow stay; the blue makes place for another colour.
    private static func tinted(_ plain: CGImage, _ design: Design) -> CGImage? {
        let pixels = plain.width
        guard let light = light(plain), let context = Bitmap.context(pixels, pixels) else { return nil }
        let k = CGFloat(pixels) / 1024, all = CGRect(x: 0, y: 0, width: 1024, height: 1024)
        context.scaleBy(x: k, y: k)
        context.draw(light, in: all)
        context.setBlendMode(.multiply)
        context.clip(to: all, mask: plain)
        if design.fill == .gradient { gradient(context, design, folderFront) } else {
            context.setFillColor(NSColor(hex: design.colour).cgColor)
            context.fill(all)
        }
        // A multiplied black folder has no shape left; a little light brings its edges back.
        if NSColor(hex: design.colour).luminance < 0.25 {
            context.setBlendMode(.screen)
            context.setAlpha(0.14)
            context.draw(light, in: all)
        }
        return context.makeImage()
    }

    /// Only the light and shadow of a folder, with its front almost white.
    private static func light(_ plain: CGImage) -> CGImage? {
        let pixels = plain.width, input = CIImage(cgImage: plain)
        let grey = input.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0])
        // How light the front is on average becomes "exactly the chosen colour".
        guard let grey = Bitmap.ci.createCGImage(grey, from: input.extent), let tiny = Bitmap.context(1, 1) else { return nil }
        let k = CGFloat(pixels) / 1024, front = folderFront.insetBy(dx: 120, dy: 120)
        guard let part = grey.cropping(to: CGRect(x: front.minX * k, y: (1024 - front.maxY) * k, width: front.width * k, height: front.height * k).integral) else { return nil }
        tiny.draw(part, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        let mean = max(0.2, CGFloat(tiny.data?.load(as: UInt8.self) ?? 180) / 255), gain = 1 / mean
        let light = CIImage(cgImage: grey).applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: gain, y: 0, z: 0), "inputGVector": CIVector(x: 0, y: gain, z: 0), "inputBVector": CIVector(x: 0, y: 0, z: gain)
        ])
        return Bitmap.ci.createCGImage(light, from: input.extent)
    }
}
