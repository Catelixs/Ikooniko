import AppKit

/// Ready-made styles. They work with the original icons on your own Mac, so there are no logos of others in Ikooniko.
struct Look: Identifiable {
    let id: String
    let name: String
    let app: Design
    let folder: Design

    func design(isFolder: Bool) -> Design { isFolder ? folder : app }
    /// The same style for the whole Mac at once.
    var pack: Pack { Pack(id: "ikooniko.\(id)", name: name, author: "Ikooniko", apps: app, folders: folder) }
}

enum Looks {
    /// The original icon in two colours, from dark to light.
    static func two(_ dark: String, _ light: String, _ change: (inout Design) -> Void = { _ in }) -> Design {
        Design { $0.filter = .duotone; $0.dark = dark; $0.light = light; change(&$0) }
    }

    /// The original icon, smaller, on a background.
    static func tile(_ colour: String, _ colour2: String? = nil, _ shape: Design.Shape = .squircle, _ size: Double = 0.74, _ change: (inout Design) -> Void = { _ in }) -> Design {
        Design { $0.shape = shape; $0.fill = colour2 == nil ? .solid : .gradient; $0.colour = colour; $0.colour2 = colour2 ?? colour; $0.size = size; $0.shadow = 0.4; change(&$0) }
    }

    static func folder(_ colour: String, _ colour2: String? = nil) -> Design {
        Design { $0.base = .folder; $0.content = .none; $0.fill = colour2 == nil ? .solid : .gradient; $0.colour = colour; $0.colour2 = colour2 ?? colour }
    }

    static let all: [Look] = [
        Look(id: "graphite", name: "Graphite", app: Design { $0.filter = .grey }, folder: folder("#8E9299")),
        Look(id: "midnight", name: "Midnight", app: two("#0A1030", "#A9C2FF"), folder: folder("#34488F")),
        Look(id: "ocean", name: "Ocean", app: two("#04293A", "#A8F0F2"), folder: folder("#2BB5C4", "#1B6FA8")),
        Look(id: "forest", name: "Forest", app: two("#10291B", "#DDF3C6"), folder: folder("#5C9A63")),
        Look(id: "rose", name: "Rose", app: two("#6B2145", "#FFE6EE"), folder: folder("#F29BB8")),
        Look(id: "sunset", name: "Sunset", app: two("#43135C", "#FFC98F"), folder: folder("#FF9F7C", "#B565A7")),
        Look(id: "gold", name: "Gold", app: two("#2A1B00", "#FFE39A") { $0.gloss = 0.35 }, folder: folder("#E8B93E")),
        Look(id: "neon", name: "Neon", app: two("#16003B", "#3DFFD2"), folder: folder("#7B2BFF", "#15C7B0")),
        Look(id: "lavender", name: "Lavender", app: two("#3E2F73", "#F3EDFF"), folder: folder("#B7A1F2")),
        Look(id: "paper", name: "Paper", app: tile("#FFFFFF"), folder: folder("#F1EEE6")),
        Look(id: "night", name: "Night", app: tile("#23252D", "#0E0F14"), folder: folder("#34363F")),
        Look(id: "candy", name: "Candy", app: tile("#FF9AD5", "#8E7BFF"), folder: folder("#FF9AD5", "#8E7BFF")),
        Look(id: "mint", name: "Mint", app: tile("#D7FBE8", "#7FDDB9"), folder: folder("#8FE3C0")),
        Look(id: "bubble", name: "Bubble", app: tile("#CFEBFF", "#6FB4FF", .circle, 0.66) { $0.gloss = 0.7 }, folder: folder("#8CC8FF")),
        Look(id: "honeycomb", name: "Honeycomb", app: tile("#FFD76A", "#F59A23", .hexagon, 0.62), folder: folder("#F8B33A")),
        Look(id: "frame", name: "Frame", app: Design { $0.shape = .squircle; $0.border = 0.045; $0.borderColour = "#FFFFFF" }, folder: folder("#DDE3EA")),
        Look(id: "round", name: "Round", app: Design { $0.shape = .circle }, folder: folder("#5AA9FF")),
        Look(id: "sticker", name: "Sticker", app: Design { $0.size = 0.94; $0.outline = 0.035; $0.shadow = 0.5 }, folder: folder("#FFD43B")),
        Look(id: "aurora", name: "Aurora", app: tile("#3DDC97", "#7A3CFF") { $0.colour3 = "#2FA8FF"; $0.angle = 35 }, folder: Design { $0 = folder("#3DDC97", "#7A3CFF"); $0.colour3 = "#2FA8FF"; $0.angle = 35 }),
        Look(id: "dots", name: "Polka dots", app: tile("#FF8FA3", nil, .squircle, 0.7) { $0.pattern = .dots; $0.patternStrength = 0.45 }, folder: Design { $0 = folder("#FF8FA3"); $0.pattern = .dots; $0.patternStrength = 0.4 }),
        Look(id: "glow", name: "Glow", app: tile("#15131F", "#241B3D", .squircle, 0.7) { $0.shadow = 0.9; $0.shadowColour = "#8E6BFF" }, folder: folder("#4A3A7A")),
        Look(id: "button", name: "Button", app: tile("#FFFFFF", "#C9D3E2", .squircle, 0.72) { $0.depth = 0.8 }, folder: folder("#C9D3E2")),
        Look(id: "pixel", name: "Pixels", app: Design { $0.effect = .pixels; $0.effectSize = 0.35 }, folder: Design { $0 = folder("#6CCB5F"); $0.pattern = .checks; $0.patternStrength = 0.2; $0.patternSize = 0.06 }),
        Look(id: "comic", name: "Comic", app: tile("#FFD43B", "#FF6A3D", .squircle, 0.7) { $0.pattern = .rays; $0.patternStrength = 0.35; $0.outline = 0.03; $0.effect = .poster; $0.effectSize = 0.4 }, folder: Design { $0 = folder("#FFD43B"); $0.pattern = .rays; $0.patternStrength = 0.4 })
    ]

    /// What the Icon Creator begins with.
    static let start = tile("#5AA9FF", "#7A4DFF", .squircle, 0.58) { $0.content = .symbol; $0.shadow = 0 }

    /// A style for an icon of your own: the picture of now, in the colours and shape of the style.
    static func restyle(_ now: Design, as look: Look) -> Design {
        var new = now
        guard now.base == .tile else { (new.fill, new.colour, new.colour2) = (look.folder.fill, look.folder.colour, look.folder.colour2); (new.colour3, new.pattern, new.patternStrength) = (look.folder.colour3, look.folder.pattern, look.folder.patternStrength); return new }
        let style = look.app
        (new.gloss, new.border, new.borderColour, new.shadow) = (style.gloss, style.border, style.borderColour, style.shadow)
        (new.depth, new.outline) = (style.depth, style.outline)
        if now.content == .image || now.content == .original { (new.effect, new.effectSize) = (style.effect, style.effectSize) }
        (new.colour3, new.pattern, new.patternColour, new.patternStrength, new.patternSize, new.shadowColour) = (style.colour3, style.pattern, style.patternColour, style.patternStrength, style.patternSize, style.shadowColour)
        new.shape = style.shape == .free ? .squircle : style.shape
        if style.filter == .duotone {
            // Dark behind, light in front.
            (new.fill, new.colour, new.colour2, new.ink) = (.gradient, look.folder.colour, style.dark, style.light)
            if now.content == .image || now.content == .original { (new.filter, new.dark, new.light) = (.duotone, style.dark, style.light) }
        } else {
            new.filter = style.filter
            (new.fill, new.colour, new.colour2) = style.fill == .none ? (look.folder.fill, look.folder.colour, look.folder.colour2) : (style.fill, style.colour, style.colour2)
            new.ink = NSColor(hex: new.colour).luminance > 0.62 ? "#1C1C22" : "#FFFFFF"
        }
        return new
    }

    /// The same styles as packs, for the whole Mac at once.
    static let packs: [Pack] = all.map(\.pack)

    static let folderColours = ["#FF6259", "#FF9F2E", "#FFD43B", "#6CCB5F", "#2BB5C4", "#4C8DFF", "#7A5CFF", "#C65CFF", "#FF7DB4", "#A5795A", "#8E9299", "#2F323A"]

    static func surprise(isFolder: Bool) -> Design {
        func colour(_ hue: Double, _ saturation: Double, _ brightness: Double) -> String { hsb(hue.truncatingRemainder(dividingBy: 1), saturation, brightness) }
        let hue = Double.random(in: 0...1), other = hue + [0.08, 0.14, 0.33, 0.5].randomElement()!
        if isFolder {
            var design = folder(colour(hue, 0.6, 0.98), Bool.random() ? colour(other, 0.65, 0.85) : nil)
            design.content = [.symbol, .symbol, .none].randomElement()!
            design.symbol = Symbols.all.randomElement()!
            design.size = 0.7
            return design
        }
        switch Int.random(in: 0..<5) {
        case 0: return two(colour(hue, 0.8, 0.28), colour(other, 0.25, 1))
        case 1: return tile(colour(hue, 0.35, 1), colour(other, 0.7, 0.85), [.squircle, .circle, .hexagon].randomElement()!, 0.68) { $0.gloss = [0, 0.4].randomElement()! }
        case 2: return tile(colour(hue, 0.5, 1), colour(other, 0.7, 0.8), [.squircle, .flower, .circle].randomElement()!, 0.62) { $0.pattern = [.dots, .stripes, .waves, .grid].randomElement()!; $0.patternStrength = 0.3 }
        case 3: return tile(colour(hue, 0.6, 1), colour(other + 0.1, 0.75, 0.8)) { $0.colour3 = colour(other, 0.5, 1); $0.blend = [.line, .round].randomElement()!; $0.angle = 35 }
        default: return two(colour(hue, 0.8, 0.3), colour(hue, 0.15, 1)) { $0.shape = .squircle; $0.border = 0.04; $0.borderColour = colour(other, 0.6, 1) }
        }
    }

    private static func hsb(_ h: Double, _ s: Double, _ b: Double) -> String {
        let i = Int(h * 6), f = h * 6 - Double(i), p = b * (1 - s), q = b * (1 - f * s), t = b * (1 - (1 - f) * s)
        let (red, green, blue) = [(b, t, p), (q, b, p), (p, b, t), (p, q, b), (t, p, b), (b, p, q)][i % 6]
        return String(format: "#%02X%02X%02X", Int(red * 255), Int(green * 255), Int(blue * 255))
    }
}

enum Symbols {
    static let groups: [(title: String, names: [String])] = [
        ("Popular", ["star.fill", "heart.fill", "bolt.fill", "sparkles", "flame.fill", "crown.fill", "moon.fill", "sun.max.fill", "cloud.fill", "snowflake", "drop.fill", "leaf.fill"]),
        ("Work", ["briefcase.fill", "doc.fill", "doc.text.fill", "folder.fill", "tray.full.fill", "calendar", "chart.bar.fill", "chart.pie.fill", "envelope.fill", "paperclip", "signature", "building.2.fill",
                  "eurosign", "creditcard.fill", "cart.fill", "bag.fill", "archivebox.fill", "checkmark.seal.fill"]),
        ("Making", ["paintbrush.fill", "paintpalette.fill", "pencil", "scissors", "camera.fill", "photo.fill", "film", "video.fill", "music.note", "mic.fill", "headphones", "guitars.fill", "theatermasks.fill",
                    "cube.fill", "hammer.fill", "wrench.and.screwdriver.fill", "ruler.fill", "wand.and.stars"]),
        ("Computer", ["terminal.fill", "chevron.left.forwardslash.chevron.right", "curlybraces", "gearshape.fill", "cpu.fill", "externaldrive.fill", "internaldrive.fill", "server.rack", "desktopcomputer", "laptopcomputer",
                      "iphone", "keyboard.fill", "printer.fill", "wifi", "globe", "link", "lock.fill", "key.fill", "shield.fill", "ladybug.fill", "arrow.down", "arrow.down.circle.fill"]),
        ("Life", ["house.fill", "person.fill", "person.2.fill", "book.fill", "books.vertical.fill", "graduationcap.fill", "gamecontroller.fill", "dice.fill", "puzzlepiece.fill", "sportscourt.fill", "dumbbell.fill",
                  "bicycle", "car.fill", "airplane", "map.fill", "mountain.2.fill", "beach.umbrella.fill", "fork.knife", "cup.and.saucer.fill", "birthday.cake.fill", "gift.fill", "cross.case.fill", "pawprint.fill", "tree.fill"]),
        ("Signs", ["checkmark", "xmark", "plus", "exclamationmark", "questionmark", "flag.fill", "bookmark.fill", "tag.fill", "pin.fill", "bell.fill", "eye.fill", "hand.raised.fill", "hand.thumbsup.fill", "clock.fill",
                   "trash.fill", "magnifyingglass", "circle.fill", "square.fill", "triangle.fill", "hexagon.fill", "infinity", "number"])
    ]
    static let all = groups.flatMap(\.names)
}
