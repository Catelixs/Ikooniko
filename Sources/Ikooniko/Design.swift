import Foundation

/// Everything that makes up an icon. The same design gives a different result per app or folder when it
/// uses the original icon, so one design can restyle a whole Mac.
struct Design: Codable, Hashable {
    enum Base: String, Codable, CaseIterable { case tile, folder }
    enum Shape: String, Codable, CaseIterable {
        case free, squircle, rounded, circle, square, hexagon, flower, leaf, drop, shield, heart, star
        var title: String {
            switch self {
            case .free: return L("Its own shape")
            case .squircle: return L("Mac shape")
            case .rounded: return L("Rounded")
            case .circle: return L("Circle")
            case .square: return L("Square")
            case .hexagon: return L("Hexagon")
            case .flower: return L("Flower")
            case .leaf: return L("Leaf")
            case .drop: return L("Drop")
            case .shield: return L("Shield")
            case .heart: return L("Heart")
            case .star: return L("Star")
            }
        }
    }
    enum Fill: String, Codable, CaseIterable {
        case none, solid, gradient
        var title: String {
            switch self {
            case .none: return L("None")
            case .solid: return L("One colour")
            case .gradient: return L("Gradient")
            }
        }
    }
    enum Blend: String, Codable, CaseIterable {
        case line, round, turning
        var title: String {
            switch self {
            case .line: return L("Straight")
            case .round: return L("From the middle")
            case .turning: return L("Around")
            }
        }
    }
    enum Pattern: String, Codable, CaseIterable {
        case none, dots, stripes, grid, waves, checks, rays
        var title: String {
            switch self {
            case .none: return L("None")
            case .dots: return L("Dots")
            case .stripes: return L("Stripes")
            case .grid: return L("Grid")
            case .waves: return L("Waves")
            case .checks: return L("Checks")
            case .rays: return L("Rays")
            }
        }
    }
    enum Weight: String, Codable, CaseIterable {
        case thin, normal, thick, extra
        var title: String {
            switch self {
            case .thin: return L("Thin")
            case .normal: return L("Normal")
            case .thick: return L("Thick")
            case .extra: return L("Extra thick")
            }
        }
    }
    enum Plate: String, Codable, CaseIterable {
        case circle, tile, none
        var title: String {
            switch self {
            case .circle: return L("Circle")
            case .tile: return L("Mac shape")
            case .none: return L("None")
            }
        }
    }
    enum Content: String, Codable, CaseIterable {
        case none, original, image, symbol, text
        var title: String {
            switch self {
            case .none: return L("None")
            case .original: return L("Original")
            case .image: return L("Image")
            case .symbol: return L("Symbol")
            case .text: return L("Emoji or text")
            }
        }
    }
    enum Filter: String, Codable, CaseIterable {
        case none, grey, duotone, invert
        var title: String {
            switch self {
            case .none: return L("Own colours")
            case .grey: return L("Black and white")
            case .duotone: return L("Two colours")
            case .invert: return L("Inverted")
            }
        }
    }
    /// What happens to the picture itself.
    enum Effect: String, Codable, CaseIterable {
        case none, pixels, poster, print, soft
        var title: String {
            switch self {
            case .none: return L("None")
            case .pixels: return L("Pixels")
            case .poster: return L("Poster")
            case .print: return L("Newspaper")
            case .soft: return L("Out of focus")
            }
        }
    }
    enum Badge: String, Codable, CaseIterable {
        case none, symbol, text
        var title: String {
            switch self {
            case .none: return L("None")
            case .symbol: return L("Symbol")
            case .text: return L("Emoji or text")
            }
        }
    }
    enum Corner: String, Codable, CaseIterable {
        case topLeft, topRight, bottomLeft, bottomRight
        var title: String {
            switch self {
            case .topLeft: return L("Top left")
            case .topRight: return L("Top right")
            case .bottomLeft: return L("Bottom left")
            case .bottomRight: return L("Bottom right")
            }
        }
    }

    static let sizeRange = 0.1...2.0, moveRange = -0.5...0.5, turnRange = -180.0...180.0, borderRange = 0.0...0.12, badgeRange = 0.2...0.55, opacityRange = 0.05...1.0
    static let cornerRange = 0.0...0.5, patternRange = 0.04...0.3, outlineRange = 0.0...0.08, brightRange = -0.5...0.5, strongRange = 0.0...2.0, contrastRange = 0.5...1.5

    var base = Base.tile
    var shape = Shape.free
    var fill = Fill.none
    var colour = "#5AA9FF"
    var colour2 = "#7A4DFF"
    /// 0 is from top to bottom.
    var angle = 0.0
    /// A third colour in the middle of the gradient; empty for two.
    var colour3 = ""
    var blend = Blend.line
    /// For the rounded shape, as a part of its side.
    var corner = 0.13
    /// How solid the background is.
    var fillOpacity = 1.0
    /// The shadow below the whole icon.
    var lift = 0.3
    var pattern = Pattern.none
    var patternColour = "#FFFFFF"
    var patternStrength = 0.25
    var patternSize = 0.1

    var content = Content.original
    /// The name of a file in `Images`.
    var image = ""
    /// An image on a folder: over the whole folder instead of small on the front.
    var fills = false
    var symbol = "star.fill"
    var text = "✨"
    /// The colour of a symbol or text.
    var ink = "#FFFFFF"
    /// Empty for the usual round letters, one of `Letters`, or the name of any font on this Mac.
    var font = ""
    var size = 1.0
    var x = 0.0
    var y = 0.0
    var turn = 0.0
    var shadow = 0.0
    var shadowColour = "#000000"
    var flip = false
    /// A line around the picture itself, like a sticker.
    var outline = 0.0
    var outlineColour = "#FFFFFF"
    /// Of a symbol.
    var weight = Weight.thick
    /// How solid the picture is; at 1 nothing shines through.
    var opacity = 1.0
    /// More pictures, symbols and texts, from the back to the front.
    var layers: [Layer] = []

    var filter = Filter.none
    var dark = "#1B1F4B"
    var light = "#FFFFFF"
    /// How much of the filter there is; less leaves more of its own colours.
    var strength = 1.0
    var brightness = 0.0
    var saturation = 1.0
    var contrast = 1.0
    var effect = Effect.none
    var effectSize = 0.3

    var border = 0.0
    var borderColour = "#FFFFFF"
    var gloss = 0.0
    /// Light on the upper edge and dark on the lower one, like a button.
    var depth = 0.0

    var badge = Badge.none
    var badgeSymbol = "heart.fill"
    var badgeText = "1"
    var badgeColour = "#FF453A"
    var badgeInk = "#FFFFFF"
    var badgeCorner = Corner.bottomRight
    var badgeSize = 0.36
    var badgePlate = Plate.circle

    /// The style of `Backdrop` these colours come from; empty when someone chose them. With another wallpaper they can match again.
    var match = ""

    init() {}
    init(_ change: (inout Design) -> Void) { change(&self) }

    /// How something looks when nothing was changed.
    static func standard(isFolder: Bool) -> Design { Design { if isFolder { $0.base = .folder; $0.content = .none } } }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func number(_ key: CodingKeys, _ range: ClosedRange<Double>, _ usual: Double) -> Double {
            let value = c.value(key, usual)
            return value.isFinite ? min(max(value, range.lowerBound), range.upperBound) : usual
        }
        func hex(_ key: CodingKeys, _ usual: String) -> String {
            let value = c.value(key, usual)
            return value.range(of: "^#[0-9A-Fa-f]{6}$", options: .regularExpression) != nil ? value.uppercased() : usual
        }
        base = c.value(.base, base); shape = c.value(.shape, shape); fill = c.value(.fill, fill)
        colour = hex(.colour, colour); colour2 = hex(.colour2, colour2); angle = number(.angle, Self.turnRange, angle)
        content = c.value(.content, content); image = c.value(.image, image).cut(1000); fills = c.value(.fills, fills); symbol = c.value(.symbol, symbol).cut(100)
        text = c.value(.text, text).cut(12); ink = hex(.ink, ink); font = c.value(.font, font).cut(80)
        size = number(.size, Self.sizeRange, size); x = number(.x, Self.moveRange, x); y = number(.y, Self.moveRange, y)
        turn = number(.turn, Self.turnRange, turn); shadow = number(.shadow, 0...1, shadow); opacity = number(.opacity, Self.opacityRange, opacity)
        filter = c.value(.filter, filter); dark = hex(.dark, dark); light = hex(.light, light)
        border = number(.border, Self.borderRange, border); borderColour = hex(.borderColour, borderColour); gloss = number(.gloss, 0...1, gloss)
        badge = c.value(.badge, badge); badgeSymbol = c.value(.badgeSymbol, badgeSymbol).cut(100); badgeText = c.value(.badgeText, badgeText).cut(4)
        badgeColour = hex(.badgeColour, badgeColour); badgeInk = hex(.badgeInk, badgeInk); badgeCorner = c.value(.badgeCorner, badgeCorner)
        badgeSize = number(.badgeSize, Self.badgeRange, badgeSize); badgePlate = c.value(.badgePlate, badgePlate)
        colour3 = hex(.colour3, colour3); blend = c.value(.blend, blend); corner = number(.corner, Self.cornerRange, corner)
        fillOpacity = number(.fillOpacity, 0...1, fillOpacity); lift = number(.lift, 0...1, lift)
        pattern = c.value(.pattern, pattern); patternColour = hex(.patternColour, patternColour)
        patternStrength = number(.patternStrength, 0...1, patternStrength); patternSize = number(.patternSize, Self.patternRange, patternSize)
        shadowColour = hex(.shadowColour, shadowColour); flip = c.value(.flip, flip); weight = c.value(.weight, weight)
        outline = number(.outline, Self.outlineRange, outline); outlineColour = hex(.outlineColour, outlineColour)
        strength = number(.strength, 0...1, strength); brightness = number(.brightness, Self.brightRange, brightness)
        saturation = number(.saturation, Self.strongRange, saturation); contrast = number(.contrast, Self.contrastRange, contrast)
        effect = c.value(.effect, effect); effectSize = number(.effectSize, 0...1, effectSize); depth = number(.depth, 0...1, depth)
        layers = c.list(.layers, Layer.self, most: Layer.most)
        match = c.value(.match, match)
        if !Backdrop.ids.contains(match) { match = "" }
    }

    /// Everything a wallpaper decides.
    static let matched: [WritableKeyPath<Design, String>] = [\.colour, \.colour2, \.colour3, \.dark, \.light]
    func hasColours(of other: Design) -> Bool { Self.matched.allSatisfy { self[keyPath: $0] == other[keyPath: $0] } }
    func coloured(as other: Design) -> Design {
        var new = self
        for path in Self.matched { new[keyPath: path] = other[keyPath: path] }
        new.match = other.match
        return new
    }

    /// Nothing about its own colours was changed.
    var isPlain: Bool { filter == .none && brightness == 0 && saturation == 1 && contrast == 1 && effect == .none }

    /// The names of all images in it.
    var images: [String] { (content == .image ? [image] : []) + layers.filter { $0.kind == .image }.map(\.image) }

    /// The size a kind of picture starts with.
    var usualSize: Double {
        switch content {
        case .none: return 1
        case .original: return base == .folder ? 0.8 : fill == .none ? 1 : 0.72
        case .image: return base == .folder && !fills ? 0.8 : 1
        case .symbol, .text: return base == .folder ? 0.7 : 0.58
        }
    }

    /// The image is printed on the whole folder.
    var coversFolder: Bool { base == .folder && content == .image && fills }

    /// Smaller than the folder would leave a bare edge.
    var sizes: ClosedRange<Double> { coversFolder ? 1...Self.sizeRange.upperBound : Self.sizeRange }

    // MARK: Layers

    /// Everything on the icon, from the back to the front. Nil is the picture of the icon itself.
    var order: [Int?] {
        let all = layers.indices, main: [Int?] = content == .none ? [] : [nil]
        return all.filter { layers[$0].isBehind }.map(Optional.some) + main + all.filter { !layers[$0].isBehind }.map(Optional.some)
    }

    /// One place to the front (1) or to the back (-1). Returns where it is now.
    @discardableResult mutating func move(_ item: Int?, _ step: Int) -> Int? {
        var order = order
        guard let from = order.firstIndex(of: item), order.indices.contains(from + step) else { return item }
        order.swapAt(from, from + step)
        let main = order.firstIndex(of: nil)
        layers = order.enumerated().compactMap { place, index in
            guard let index else { return nil }
            var layer = layers[index]
            // Without a picture there is nothing to be behind.
            layer.isBehind = main.map { place < $0 } ?? false
            return layer
        }
        guard item != nil else { return nil }
        return from + step - (main.map { $0 < from + step } == true ? 1 : 0)
    }

    /// The image of a layer goes over the whole folder. What was the picture of the icon becomes a layer on top of it.
    mutating func cover(with index: Int) {
        guard base == .folder, layers.indices.contains(index), layers[index].kind == .image else { return }
        let name = layers.remove(at: index).image
        if let old = Layer(of: self), old.image != name { layers.insert(old, at: layers.firstIndex { !$0.isBehind } ?? layers.count) }
        use(image: name, isCutOut: false)
        cover(true)
    }

    mutating func cover(_ on: Bool) {
        fills = on
        (x, y, turn) = (0, 0, 0)
        size = usualSize
    }

    // MARK: Choices that need something else to be visible

    /// The original icon fills the whole tile, so a background only shows when it is a little smaller.
    mutating func choose(fill new: Fill) {
        fill = new
        guard base == .tile, new != .none else { return }
        if shape == .free { shape = .squircle }
        if content == .original, size > 0.9 { size = 0.72 }
    }

    mutating func choose(content new: Content) {
        guard new != content else { return }
        content = new
        (x, y, turn) = (0, 0, 0)
        if new == .symbol || new == .text, base == .tile, fill == .none { choose(fill: .gradient) }
        size = usualSize
    }

    mutating func choose(base new: Base) {
        guard new != base else { return }
        base = new
        if new == .tile {
            if shape == .free, content != .original { shape = .squircle }
            if content == .none || content == .symbol || content == .text, fill == .none { fill = .gradient }
        }
        size = usualSize
    }

    /// Someone's own image: a photo fills the Mac shape or the folder, a picture with see-through edges keeps its own.
    mutating func use(image name: String, isCutOut: Bool) {
        // Another image keeps the choice someone made for the one before.
        fills = !isCutOut && (content != .image || fills)
        content = .image
        image = name
        (x, y, turn, filter) = (0, 0, 0, .none)
        size = usualSize
        if base == .tile {
            shape = isCutOut ? .free : .squircle
            if isCutOut { fill = .none }
        }
    }
}

/// Something extra on an icon: a picture, symbol or text with its own place.
struct Layer: Codable, Hashable {
    enum Kind: String, Codable, CaseIterable {
        case symbol, text, image
        var title: String {
            switch self {
            case .symbol: return L("Symbol")
            case .text: return L("Emoji or text")
            case .image: return L("Image")
            }
        }
    }
    static let most = 8, sizeRange = 0.05...1.5

    var kind = Kind.symbol
    var symbol = "sparkles"
    var text = "✨"
    var image = ""
    var ink = "#FFFFFF"
    var font = ""
    var weight = Design.Weight.thick
    var size = 0.3
    var x = 0.24
    var y = 0.24
    var turn = 0.0
    var opacity = 1.0
    var shadow = 0.3
    var flip = false
    /// Below the picture of the icon instead of over it.
    var isBehind = false
    /// Cut off at the edge of the shape. Otherwise it may stick out.
    var staysInside = false

    init() {}
    init(_ change: (inout Layer) -> Void) { change(&self) }

    /// The picture of an icon as a layer. Nil for what cannot be one.
    init?(of design: Design) {
        guard let kind: Kind = design.content == .symbol ? .symbol : design.content == .text ? .text : design.content == .image && !design.coversFolder ? .image : nil else { return nil }
        self.kind = kind
        (symbol, text, image, ink, font, weight) = (design.symbol, design.text, design.image, design.ink, design.font, design.weight)
        (size, x, y, turn, opacity, shadow, flip) = (min(max(design.size, Self.sizeRange.lowerBound), Self.sizeRange.upperBound), design.x, design.y, design.turn, design.opacity, design.shadow, design.flip)
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        // The rules for its values are those of a design.
        let checked = try Design(from: decoder)
        kind = try c.decode(Kind.self, forKey: .kind)
        symbol = c.value(.symbol, symbol).cut(100); text = c.value(.text, text).cut(12); image = c.value(.image, image).cut(1000)
        (ink, font, weight, turn, flip) = (checked.ink, checked.font, checked.weight, checked.turn, checked.flip)
        func number(_ key: CodingKeys, _ range: ClosedRange<Double>, _ usual: Double) -> Double {
            let value = c.value(key, usual)
            return value.isFinite ? min(max(value, range.lowerBound), range.upperBound) : usual
        }
        size = number(.size, Self.sizeRange, size); x = number(.x, Design.moveRange, x); y = number(.y, Design.moveRange, y)
        opacity = number(.opacity, Design.opacityRange, opacity); shadow = number(.shadow, 0...1, shadow)
        isBehind = c.value(.isBehind, isBehind); staysInside = c.value(.staysInside, staysInside)
    }

    /// The same thing as a design of its own, so it is drawn by the same rules.
    func design(on base: Design.Base) -> Design {
        Design {
            $0.base = base
            $0.content = kind == .symbol ? .symbol : kind == .text ? .text : .image
            ($0.symbol, $0.text, $0.image, $0.ink, $0.font, $0.weight) = (symbol, text, image, ink, font, weight)
            ($0.size, $0.x, $0.y, $0.turn, $0.opacity, $0.shadow, $0.flip) = (size, x, y, turn, opacity, shadow, flip)
        }
    }
}
