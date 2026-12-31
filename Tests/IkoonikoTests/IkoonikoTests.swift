import AppKit
import Testing
@testable import Ikooniko

/// Works only in folders of its own, never with real apps or the user's settings.
@Suite("Ikooniko", .serialized)
struct IkoonikoTests {
    private let work: URL

    init() throws {
        _ = Self.tidy
        // Before anything reads it.
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("ikooniko-test-home-\(ProcessInfo.processInfo.processIdentifier)")
        setenv("IKOONIKO_HOME", home.path, 1)
        try #require(AppInfo.support.path == home.path)
        work = FileManager.default.temporaryDirectory.appendingPathComponent("ikooniko-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
    }

    /// Throws away what earlier runs left behind, once, and what this one leaves when it is done.
    /// Not with IKOONIKO_PARTS: then several parts run next to each other, and this would throw away what another one is using.
    private static let tidy: Void = {
        guard ProcessInfo.processInfo.environment["IKOONIKO_PARTS"] == nil else { return }
        let files = FileManager.default, place = files.temporaryDirectory
        func clean() {
            for name in (try? files.contentsOfDirectory(atPath: place.path)) ?? [] where ["ikooniko-test-", "ikooniko-stress-", "ikooniko-online-", "Ikooniko-Download-", "Ikooniko-Online-"].contains(where: name.hasPrefix) {
                try? files.removeItem(at: place.appendingPathComponent(name))
            }
        }
        clean()
        atexit {
            let files = FileManager.default, place = files.temporaryDirectory
            for name in (try? files.contentsOfDirectory(atPath: place.path)) ?? [] where name.hasPrefix("ikooniko-") { try? files.removeItem(at: place.appendingPathComponent(name)) }
        }
    }()

    private func folder(_ name: String) throws -> Target {
        let url = work.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return .folder(url)
    }

    private func picture(_ colour: NSColor, width: Int = 300, height: Int = 200, inset: CGFloat = 0) throws -> Data {
        try #require(Bitmap.draw(width, height) { colour.setFill(); $0.insetBy(dx: inset, dy: inset).fill() }.flatMap(Bitmap.png))
    }

    /// The colour in the middle of an image, or somewhere else (0 to 1, from the top left).
    private func pixel(_ image: CGImage?, _ x: Double = 0.5, _ y: Double = 0.5) throws -> NSColor {
        let rep = NSBitmapImageRep(cgImage: try #require(image))
        return try #require(rep.colorAt(x: Int(Double(rep.pixelsWide) * x), y: Int(Double(rep.pixelsHigh) * y))?.usingColorSpace(.sRGB))
    }

    private func icon(_ target: Target) -> CGImage? { Bitmap.draw(256, 256) { NSWorkspace.shared.icon(forFile: target.path).draw(in: $0) } }
    private let red = Design { $0.shape = .square; $0.fill = .solid; $0.colour = "#FF0000"; $0.content = .none }
    private let green = Design { $0.shape = .square; $0.fill = .solid; $0.colour = "#00FF00"; $0.content = .none }

    // MARK: Designs

    @Test func theCalmStyleCanBeReadOnEveryTheme() {
        func over(_ top: NSColor, _ below: NSColor) -> NSColor {
            let t = top.usingColorSpace(.sRGB)!, b = below.usingColorSpace(.sRGB)!, a = t.alphaComponent
            func mix(_ one: CGFloat, _ two: CGFloat) -> CGFloat { one * a + two * (1 - a) }
            return NSColor(srgbRed: mix(t.redComponent, b.redComponent), green: mix(t.greenComponent, b.greenComponent), blue: mix(t.blueComponent, b.blueComponent), alpha: 1)
        }
        func contrast(_ one: NSColor, _ two: NSColor) -> Double {
            let l = [one.brightnessForEye, two.brightnessForEye].sorted()
            return Double((l[1] + 0.05) / (l[0] + 0.05))
        }
        for theme in UITheme.allCases {
            for dark in [true, false] {
                var values = Preferences()
                values.uiTheme = theme
                let style = Style(values, dark: dark, mood: nil)
                for back in style.colours {
                    // Straight on the window a theme with its own colours uses the letters of ordinary text.
                    let letters = NSColor(white: dark ? 1 : 0, alpha: 0.85), plain = contrast(over(letters, back), back)
                    #expect(plain >= 4.5, "text on window, \(theme), dark \(dark): \(plain)")
                    let places = [("panel", over(style.box, back)), ("sidebar", over(NSColor(style.sidebar), back))] + (style.isCalm ? [("window", back)] : [])
                    for (place, below) in places {
                        for (name, colour) in [("quiet", FamilyColour.quiet), ("notice", FamilyColour.notice)] {
                            let found = contrast(FamilyColour.fixed(colour, dark: dark), below)
                            #expect(found >= 4.5, "\(name) on \(place), \(theme), dark \(dark): \(found)")
                        }
                    }
                }
                let button = contrast(NSColor(style.onAccent), style.accent)
                #expect(button >= 4.5, "button \(theme), dark \(dark): \(button)")
            }
        }
    }

    @Test func everyDesignDraws() throws {
        let target = try folder("Draw")
        for base in Design.Base.allCases { for shape in Design.Shape.allCases { for content in Design.Content.allCases { for fill in Design.Fill.allCases {
            let design = Design { $0.base = base; $0.shape = shape; $0.content = content; $0.fill = fill; $0.gloss = 0.5; $0.border = 0.05; $0.badge = .symbol; $0.filter = .duotone }
            #expect(Renderer.image(design, for: Library.subject(target), pixels: 64)?.width == 64)
        } } } }
    }

    @Test func standardIsTheOriginal() throws {
        let app = Target.app(URL(fileURLWithPath: "/System/Applications/Calculator.app"))
        let drawn = Renderer.image(.standard(isFolder: false), for: Library.subject(app), pixels: 256), original = icon(app)
        for (x, y) in [(0.5, 0.5), (0.3, 0.3), (0.02, 0.02)] {
            let a = try pixel(drawn, x, y), b = try pixel(original, x, y)
            #expect(abs(a.redComponent - b.redComponent) < 0.03 && abs(a.alphaComponent - b.alphaComponent) < 0.03)
        }
    }

    @Test func folderGetsTheChosenColour() throws {
        let target = try folder("Colour")
        for hex in ["#FF6259", "#6CCB5F", "#4C8DFF", "#2F323A", "#F1EEE6"] {
            let design = Design { $0.base = .folder; $0.content = .none; $0.fill = .solid; $0.colour = hex }
            let got = try pixel(Renderer.image(design, for: Library.subject(target), pixels: 256), 0.5, 0.56), want = NSColor(hex: hex)
            let red: CGFloat = abs(got.redComponent - want.redComponent), green: CGFloat = abs(got.greenComponent - want.greenComponent), blue: CGFloat = abs(got.blueComponent - want.blueComponent)
            #expect(red < 0.16 && green < 0.16 && blue < 0.16, "\(hex) became \(got.hex)")
            #expect(try pixel(Renderer.image(design, for: Library.subject(target), pixels: 256), 0.01, 0.01).alphaComponent < 0.05)
        }
    }

    @Test func damagedValuesBecomeUsual() throws {
        let json = #"{"shape": "banana", "size": 900, "colour": "red; rm -rf", "content": "symbol", "text": "0123456789abcdefgh", "new": true}"#
        let design = try JSONDecoder().decode(Design.self, from: Data(json.utf8))
        #expect(design.shape == .free && design.size == Design.sizeRange.upperBound && design.colour == Design().colour && design.content == .symbol && design.text.count == 12)
        let all = Design { $0.base = .folder; $0.x = 0.2; $0.badge = .text; $0.dark = "#102030" }
        #expect(try JSONDecoder().decode(Design.self, from: JSONEncoder().encode(all)) == all)
    }

    @Test func backgroundBecomesVisible() {
        let design = Design { $0.choose(fill: .solid) }
        #expect(design.shape == .squircle && design.size < 0.9)
    }

    @Test func symbolsExist() {
        for name in Symbols.all { #expect(NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil, "\(name)") }
        #expect(Set(Looks.all.map(\.id)).count == Looks.all.count)
        for _ in 0..<50 { #expect(Looks.surprise(isFolder: Bool.random()) != Design()) }
    }

    // MARK: Images

    @Test func imagesAreTrimmedAndKeptOnce() throws {
        let photo = try #require(Images.add(try picture(.red))), cut = try #require(Images.add(try picture(.blue, inset: 40)))
        #expect(!photo.isCutOut && cut.isCutOut)
        #expect(Images.load(cut.name)?.width == 220 && Images.load(cut.name)?.height == 120)
        #expect(Images.add(try picture(.red))?.name == photo.name)
        #expect(Images.add(Data("no picture".utf8)) == nil)
        #expect(Images.url("../../secret.png") == nil)
        let svg = work.appendingPathComponent("a.svg")
        try Data(#"<svg xmlns="http://www.w3.org/2000/svg" width="20" height="20"><circle cx="10" cy="10" r="8" fill="red"/></svg>"#.utf8).write(to: svg)
        #expect(Images.add(svg)?.isCutOut == true)
    }

    // MARK: Own things and the wallpaper

    @Test @MainActor func ownThingsAreKept() throws {
        let library = Library.shared, image = try #require(Images.add(try picture(.cyan, inset: 30)))
        library.addColour("#123456"); library.addColour("#123456"); library.addImage(image.name); library.addApp("/x/One.app")
        #expect(library.colours == ["#123456"] && library.images.first == image.name && library.apps == ["/x/One.app"])
        #expect(library.usedImages.contains(image.name) && Images.thumb(image.name) != nil)
        let saved = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: AppInfo.support.appendingPathComponent("library.json"))) as? [String: Any])
        #expect(saved["colours"] as? [String] == ["#123456"] && saved["apps"] as? [String] == ["/x/One.app"])
        library.removeColour("#123456"); library.removeImage(image.name); library.removeApp("/x/One.app")
        #expect(library.colours.isEmpty && !library.images.contains(image.name) && library.apps.isEmpty)
        let ring = try #require(Bitmap.draw(200, 200) { NSColor.red.setFill(); NSBezierPath(ovalIn: $0).fill() }), photo = try #require(Images.add(try picture(.red)))
        let flat = try #require(Images.load(photo.name))
        #expect(Images.isCutOut(ring) && !Images.isCutOut(flat))
    }

    /// An app outside the Applications folder can be added, one of macOS cannot.
    @Test @MainActor func appsFromElsewhere() throws {
        let app = work.appendingPathComponent("Elsewhere.app")
        try FileManager.default.createDirectory(at: app.appendingPathComponent("Contents"), withIntermediateDirectories: true)
        let path = app.resolvingSymlinksInPath().path
        Studio.shared.drop([app])
        #expect(Studio.shared.selected.map(\.path) == [path] && Library.shared.apps == [path])
        #expect(Target.apps([path]).contains { $0.path == path && !$0.isProtected })
        Studio.shared.remove(try #require(Studio.shared.target(path)))
        #expect(Library.shared.apps.isEmpty)
        Studio.shared.drop([URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app")])
        #expect(Library.shared.apps.isEmpty)
        Library.shared.message = nil
    }

    @Test func stylesFollowTheWallpaper() throws {
        let orangeAndBlue = try #require(Bitmap.draw(200, 100) { NSColor.orange.setFill(); $0.fill(); NSColor.blue.setFill(); NSRect(x: 0, y: 0, width: 70, height: 100).fill() })
        let palette = try #require(Backdrop.Palette(of: orangeAndBlue)), hues = [palette.first.hue, palette.second.hue].sorted()
        #expect(hues[0] < 0.15 && (0.55...0.75).contains(hues[1]))
        let greyImage = try #require(Bitmap.draw(50, 50) { NSColor.gray.setFill(); $0.fill() }), grey = try #require(Backdrop.Palette(of: greyImage))
        #expect(grey.first.strength < 0.15)
        #expect(Backdrop.looks(palette).map(\.name) == Backdrop.names && Set(Backdrop.looks(palette).map(\.app)).count == Backdrop.ids.count)
        #expect(!grey.isDark || !palette.isGrey && grey.isGrey)
        // An app gets the colour of the wallpaper that is nearest to its own.
        let red = Backdrop.ideas(palette, own: 0.02, isFolder: false), violet = Backdrop.ideas(palette, own: 0.7, isFolder: false)
        #expect(red.count == Backdrop.ids.count && red != violet)
        #expect(NSColor(hex: red[1].colour).hueComponent < 0.2 && (0.5...0.8).contains(NSColor(hex: violet[1].colour).hueComponent))
        #expect(Backdrop.ideas(palette, own: nil, isFolder: true).allSatisfy { $0.base == .folder && !$0.match.isEmpty })
    }

    /// Every click another idea; another wallpaper is noticed; colours chosen by hand stay.
    @Test @MainActor func findMatch() async throws {
        func wallpaper(_ colour: NSColor) throws -> CGImage { try #require(Bitmap.draw(96, 60) { colour.setFill(); $0.fill() }) }
        let studio = Studio.shared, library = Library.shared, target = try folder("Match")
        studio.add(folder: target.url)
        Backdrop.shared.pretend(try wallpaper(.orange))
        #expect(studio.idea == nil)
        studio.match()
        let first = studio.design(for: target)
        #expect(studio.idea?.number == 1 && !first.match.isEmpty)
        studio.match()
        #expect(studio.idea?.number == 2 && studio.design(for: target) != first)
        for _ in 2..<Backdrop.ids.count { studio.match() }
        #expect(studio.idea?.number == Backdrop.ids.count)
        studio.match()
        #expect(studio.design(for: target) == first)
        // Size is no colour, so it still belongs to the wallpaper.
        studio.change { $0.content = .symbol; $0.size = 0.5 }
        #expect(studio.design(for: target).match == first.match)
        let mine = studio.design(for: target)
        #expect(await library.apply([(target, mine)]) == [target.path])
        studio.forgetDrafts()
        #expect(studio.outdated.isEmpty)
        Backdrop.shared.pretend(try wallpaper(.green))
        #expect(studio.outdated == [target])
        studio.matchAgain()
        let new = studio.design(for: target)
        #expect(!new.hasColours(of: mine) && new.size == 0.5 && new.content == .symbol && new.match == mine.match && studio.outdated.isEmpty)
        studio.change { $0.colour = "#123456" }
        #expect(studio.design(for: target).match.isEmpty)
        studio.forgetDrafts()
        await library.apply([(target, nil)])
        studio.remove(target)
    }

    /// Every option does something, and is still there after saving. Older icons without them stay the same.
    @Test func moreOptions() throws {
        let target = try folder("Options"), subject = Library.subject(target)
        let image = try #require(Images.add(try picture(.systemTeal, width: 200, height: 200, inset: 30)))
        var base = Design { $0.shape = .rounded; $0.fill = .gradient; $0.content = .image; $0.image = image.name; $0.size = 0.6; $0.shadow = 0.5; $0.filter = .duotone; $0.badge = .symbol; $0.pattern = .dots }
        let changes: [(String, (inout Design) -> Void)] = [
            ("corner", { $0.corner = 0.4 }), ("colour3", { $0.colour3 = "#00FF00" }), ("round", { $0.blend = .round }), ("turning", { $0.blend = .turning }), ("fillOpacity", { $0.fillOpacity = 0.3 }),
            ("lift", { $0.lift = 0 }), ("stripes", { $0.pattern = .stripes }), ("grid", { $0.pattern = .grid }), ("waves", { $0.pattern = .waves }), ("patternColour", { $0.patternColour = "#000000" }),
            ("patternStrength", { $0.patternStrength = 1 }), ("patternSize", { $0.patternSize = 0.25 }), ("shadowColour", { $0.shadowColour = "#FF0000" }), ("outline", { $0.outline = 0.05 }),
            ("strength", { $0.strength = 0.2 }), ("brightness", { $0.brightness = 0.3 }), ("saturation", { $0.saturation = 0 }), ("contrast", { $0.contrast = 0.5 }), ("badgePlate", { $0.badgePlate = .none }),
            ("flower", { $0.shape = .flower }), ("leaf", { $0.shape = .leaf }), ("drop", { $0.shape = .drop }), ("shield", { $0.shape = .shield }), ("heart", { $0.shape = .heart }), ("star", { $0.shape = .star }),
            ("checks", { $0.pattern = .checks }), ("rays", { $0.pattern = .rays }), ("depth", { $0.depth = 0.7 }), ("layer", { $0.layers = [Layer { $0.ink = "#00FF00" }] }),
            ("pixels", { $0.contrast = 0.9; $0.effect = .pixels }), ("print", { $0.effect = .print }), ("soft", { $0.effect = .soft; $0.effectSize = 1 })
        ]
        func drawn(_ design: Design) throws -> Data { try #require(Renderer.image(design, for: subject, pixels: 128).flatMap(Bitmap.png)) }
        let plain = try drawn(base)
        for (name, change) in changes {
            var design = base
            change(&design)
            #expect(try drawn(design) != plain, "\(name) does nothing")
            #expect(try JSONDecoder().decode(Design.self, from: JSONEncoder().encode(design)) == design, "\(name) is not kept")
        }
        base.content = .symbol; base.symbol = "arrow.right"
        let arrow = try drawn(base)
        base.flip = true
        #expect(try drawn(base) != arrow)
        base.flip = false; base.weight = .thin
        #expect(try drawn(base) != arrow)
        for shape in Design.Shape.allCases { if let path = Renderer.path(shape) { #expect(CGRect(x: 40, y: 40, width: 944, height: 944).contains(path.boundingBoxOfPath), "\(shape) is too large") } }
        #expect(try JSONDecoder().decode(Design.self, from: Data(#"{"fill": "solid", "match": "nonsense", "colour3": "red", "corner": 9}"#.utf8)) == Design { $0.fill = .solid; $0.corner = 0.5 })
    }

    /// Every effect changes an icon, but not the empty space around it.
    @Test func effects() throws {
        let subject = Renderer.Subject(isFolder: false) { size in Bitmap.draw(size, size) { all in NSGradient(colors: [.systemRed, .systemYellow, .systemBlue])?.draw(in: NSBezierPath(ovalIn: all.insetBy(dx: all.width * 0.12, dy: all.width * 0.12)), angle: 30) } }
        func drawn(_ effect: Design.Effect, _ pixels: Int = 256) -> CGImage? { Renderer.image(Design { $0.effect = effect; $0.effectSize = 0.6 }, for: subject, pixels: pixels) }
        let plain = try #require(drawn(.none).flatMap(Bitmap.png))
        for effect in Design.Effect.allCases where effect != .none {
            #expect(try #require(drawn(effect).flatMap(Bitmap.png)) != plain, "\(effect) does nothing")
            #expect(try pixel(drawn(effect), 0.02, 0.02).alphaComponent < 0.05, "\(effect) fills the corners")
            #expect(try pixel(drawn(effect)).alphaComponent > 0.95, "\(effect) is see-through")
            // The same colours in a small one, roughly.
            #expect(drawn(effect, 32) != nil)
        }
    }

    /// A heavy icon in all its sizes must stay quick, also with many of them.
    @Test func staysQuick() throws {
        let image = try #require(Images.add(try picture(.orange, width: 1024, height: 1024, inset: 60))), subject = Library.subject(try folder("Quick"))
        for effect in Design.Effect.allCases {
            let design = Design { $0.use(image: image.name, isCutOut: true); $0.choose(fill: .gradient); $0.effect = effect; $0.depth = 1; $0.outline = 0.05; $0.pattern = .rays; $0.layers = (0..<Layer.most).map { index in Layer { $0.x = Double(index) / 20 } } }
            _ = Renderer.image(design, for: subject, pixels: 64)
            let start = Date()
            for pixels in [16, 32, 64, 128, 256, 512, 1024] { _ = Renderer.image(design, for: subject, pixels: pixels) }
            let time = Date().timeIntervalSince(start)
            print("QUICK \(effect): \(Int(time * 1000)) ms")
            #expect(time < 3, "\(effect) takes \(time)")
        }
    }

    // MARK: Layers and more

    @Test func layers() throws {
        let target = try folder("Layers"), subject = Library.subject(target)
        func drawn(_ body: (inout Layer) -> Void) throws -> NSColor {
            let design = Design { $0.shape = .circle; $0.fill = .solid; $0.colour = "#0000FF"; $0.content = .none; $0.layers = [Layer { $0.symbol = "square.fill"; $0.ink = "#FF0000"; $0.shadow = 0; $0.x = 0.42; $0.y = 0.42; body(&$0) }] }
            return try pixel(Renderer.image(design, for: subject, pixels: 256), 0.84, 0.16)
        }
        // It sticks out of the circle, unless it has to stay inside.
        #expect(try drawn { _ in }.redComponent > 0.9 && drawn { _ in }.alphaComponent > 0.9)
        #expect(try drawn { $0.staysInside = true }.alphaComponent < 0.1)
        // Behind something that covers it.
        var design = Design { $0.shape = .square; $0.fill = .solid; $0.colour = "#0000FF"; $0.content = .symbol; $0.symbol = "square.fill"; $0.ink = "#00FF00"; $0.size = 0.9; $0.layers = [Layer { $0.symbol = "circle.fill"; $0.ink = "#FF0000"; $0.x = 0; $0.y = 0 }] }
        #expect(try pixel(Renderer.image(design, for: subject, pixels: 256)).redComponent > 0.9)
        design.layers[0].isBehind = true
        #expect(try pixel(Renderer.image(design, for: subject, pixels: 256)).greenComponent > 0.9)
        // Strange values, a kind nobody knows and too many of them.
        let json = #"{"layers": [{"kind": "symbol", "size": 99, "x": -8, "ink": "red", "turn": 900}, {"kind": "film"}, 7"# + String(repeating: #", {"kind": "text", "text": "0123456789abcdefgh"}"#, count: 20) + "]}"
        let read = try JSONDecoder().decode(Design.self, from: Data(json.utf8)).layers
        #expect(read.count == Layer.most && read[0].size == 1.5 && read[0].x == -0.5 && read[0].ink == "#FFFFFF" && read[0].turn == 180 && read[1].text.count == 12)
    }

    /// A photo over the whole folder: the shape of the folder stays, there is never a bare edge, and it can be dragged from edge to edge.
    @Test func photoOverTheWholeFolder() throws {
        let subject = Library.subject(try folder("Photo"))
        func drawn(_ design: Design) -> CGImage? { Renderer.image(design, for: subject, pixels: 256) }
        for (width, height) in [(300, 900), (900, 300), (400, 400)] {
            let image = try #require(Images.add(try picture(.red, width: width, height: height)))
            var design = Design { $0.base = .folder; $0.content = .none; $0.use(image: image.name, isCutOut: false) }
            #expect(design.coversFolder && design.size == 1)
            for (x, y, turn, size) in [(0.0, 0.0, 0.0, 1.0), (0.5, 0.5, 0, 1), (-0.5, -0.5, 0, 2), (0.5, -0.5, 30, 1), (0, 0, 90, 1), (0, 0, 0, 0.1)] {
                (design.x, design.y, design.turn, design.size) = (x, y, turn, size)
                let icon = drawn(design)
                // The tab, and the four sides of the front.
                for (part, up) in [(0.12, 0.96), (0.04, 0.5), (0.96, 0.5), (0.5, 0.05), (0.5, 0.5)] {
                    let body = Renderer.folderBody, across = (body.minX + body.width * part) / 1024, down = 1 - (body.minY + body.height * up) / 1024
                    let colour = try pixel(icon, across, down)
                    #expect(colour.redComponent > 0.5 && colour.blueComponent < 0.25, "\(width)x\(height) at \(across), \(down) with \(x), \(y), \(turn)")
                }
                #expect(try pixel(icon, 0.02, 0.02).alphaComponent < 0.05 && pixel(icon, 0.9, 0.05).alphaComponent < 0.05)
            }
            #expect(try JSONDecoder().decode(Design.self, from: JSONEncoder().encode(design)).fills)
            // Small again, and the blue of the folder is back.
            design.cover(false)
            #expect(try design.size == 0.8 && pixel(drawn(design), (Renderer.folderBody.minX + 40) / 1024, 0.5).blueComponent > 0.5)
        }
        // Folders from before keep their small photo.
        #expect(try !JSONDecoder().decode(Design.self, from: Data(#"{"base": "folder", "content": "image"}"#.utf8)).coversFolder)
    }

    /// A drag of ten points moves what is dragged by ten points, also when it covers a folder and is turned.
    @Test func dragsAsFarAsTheMouse() throws {
        let image = try #require(Images.add(try picture(.red, width: 300, height: 900)))
        for turn in [0.0, 40, -120] {
            for fills in [true, false] {
                var design = Design { $0.base = .folder; $0.content = .none; $0.use(image: image.name, isCutOut: false); $0.cover(fills); $0.turn = turn; $0.size = 1.4 }
                let before = try #require(Renderer.place(design)), step = before.step(30, -50)
                (design.x, design.y) = (design.x + step.x, design.y + step.y)
                let after = try #require(Renderer.place(design))
                #expect(abs(after.middle.x - before.middle.x - 30) < 0.01 && abs(after.middle.y - before.middle.y + 50) < 0.01)
            }
        }
    }

    /// The last letter must not fall off, however small the icon is.
    @Test func wholeWords() throws {
        for font in ["", "system", "serif", "mono"] {
            for pixels in [48, 96, 300, 700] {
                let glyph = try #require(Renderer.glyph(text: "School", "#FF0000", pixels, font: font)), context = try #require(Bitmap.context(pixels, pixels))
                context.draw(glyph, in: CGRect(x: 0, y: 0, width: pixels, height: pixels))
                let data = try #require(context.data?.bindMemory(to: UInt8.self, capacity: pixels * pixels * 4))
                let columns = (0..<pixels).filter { x in (0..<pixels).contains { data[($0 * pixels + x) * 4 + 3] > 60 } }
                let left = try #require(columns.first), right = pixels - 1 - (try #require(columns.last))
                #expect(abs(left - right) <= max(2, pixels / 50), "\(font) at \(pixels): \(left) and \(right)")
                // The l at the end is a thin column of its own, not a cut o.
                #expect(right >= pixels / 200, "\(font) at \(pixels)")
            }
        }
    }

    /// The list from the back to the front, with the picture of the icon as one of them.
    @Test func orderOfLayers() throws {
        var design = Design { $0.content = .symbol; $0.layers = [Layer { $0.text = "A" }, Layer { $0.text = "B" }] }
        #expect(design.order == [nil, 0, 1])
        #expect(design.move(0, -1) == 0 && design.order == [0, nil, 1] && design.layers.map(\.text) == ["A", "B"] && design.layers[0].isBehind)
        #expect(design.move(nil, 1) == nil && design.order == [0, 1, nil])
        #expect(design.move(1, 1) == 1 && design.move(1, 1) == 1 && design.order == [0, nil, 1])
        #expect(design.move(0, -1) == 0 && design.move(7, 1) == 7)
        design.content = .none
        #expect(design.move(0, 1) == 1 && design.layers.map(\.text) == ["B", "A"] && design.order == [0, 1])
        // A click finds what is on top.
        design = Design { $0.shape = .squircle; $0.content = .symbol; $0.size = 1; $0.layers = [Layer { $0.x = 0.3; $0.y = 0.3 }] }
        #expect(design.item(at: CGPoint(x: 760, y: 760)) == .some(.some(0)) && design.item(at: CGPoint(x: 400, y: 400)) == .some(nil) && design.item(at: CGPoint(x: 5, y: 5)) == nil)
    }

    /// The image of a layer over the whole folder; the sign that was there stays on top.
    @Test func coversWithALayer() throws {
        let image = try #require(Images.add(try picture(.green, width: 300, height: 400)))
        var design = Design { $0.base = .folder; $0.content = .symbol; $0.symbol = "moon.fill"; $0.size = 0.5; $0.layers = [Layer { $0.kind = .image; $0.image = image.name }] }
        design.cover(with: 0)
        #expect(design.coversFolder && design.image == image.name && design.layers.count == 1 && design.layers[0].symbol == "moon.fill" && design.layers[0].size == 0.5)
        // The same photo twice becomes one.
        design = Design { $0.base = .folder; $0.content = .image; $0.image = image.name; $0.layers = [Layer { $0.kind = .image; $0.image = image.name }] }
        design.cover(with: 0)
        #expect(design.coversFolder && design.layers.isEmpty)
    }

    /// Pictures in layers go along in a theme, are not thrown away, and a wrong path does not get out.
    @Test @MainActor func layersTravel() throws {
        let image = try #require(Images.add(try picture(.brown, inset: 20))), file = work.appendingPathComponent("Layers.iko")
        let design = Design { $0.layers = [Layer { $0.kind = .image; $0.image = image.name }, Layer()] }
        #expect(design.images == [image.name])
        try PackFile.write(Pack(name: "Layers", apps: design), to: file)
        try FileManager.default.removeItem(at: try #require(Images.url(image.name)))
        Images.forget()
        #expect(try PackFile.read(file).apps == design && Images.load(image.name) != nil)
        try picture(.red).write(to: work.appendingPathComponent("outside.png"))
        try PackFile.zip(to: file) { try Data(#"{"format": 1, "name": "x", "apps": {"filter": "grey", "layers": [{"kind": "image", "image": "../outside.png"}, {"kind": "text"}]}}"#.utf8).write(to: $0.appendingPathComponent("pack.json")) }
        #expect(try PackFile.read(file).apps?.layers.map(\.kind) == [.text])
        let id = Library.shared.addStyle("Layers", design)
        #expect(Library.shared.usedImages.contains(image.name))
        Library.shared.removeStyle(id)
    }

    @Test @MainActor func layersInTheStudio() throws {
        let studio = Studio.shared
        studio.create()
        studio.add(layer: Layer { $0.symbol = "moon.fill" }); studio.add(layer: Layer { $0.kind = .text })
        #expect(studio.current.layers.count == 2 && studio.layer == 1)
        studio.moveLayer(1, -1)
        #expect(studio.current.layers[0].kind == .text && studio.layer == 0)
        studio.moveLayer(0, -1)
        #expect(studio.current.layers[0].kind == .text)
        studio.bind(layer: 0, \.size).wrappedValue = 0.7
        #expect(studio.current.layers[0].size == 0.7)
        studio.copyLayer(0)
        #expect(studio.current.layers.count == 3 && studio.current.layers[2].size == 0.7)
        for _ in 0..<20 { studio.add(layer: Layer()) }
        #expect(studio.current.layers.count == Layer.most)
        studio.removeLayer(0); studio.removeLayer(99)
        #expect(studio.current.layers.count == Layer.most - 1 && studio.layer == nil)
        // An old control may still write to a layer that is gone.
        studio.bind(layer: 50, \.size).wrappedValue = 1
        studio.undo()
        #expect(studio.current.layers.count == Layer.most)
        studio.create()
    }

    @Test @MainActor func signsOnFolders() throws {
        for (name, symbol) in ["Muziek": "music.note", "Foto's 2026": "photo.fill", "School": "graduationcap.fill", "Mijn facturen": "doc.text.fill", "Vakantie Spanje": "airplane", "work": "briefcase.fill", "Fotoalbum": "photo.fill", "Photoshop": "paintbrush.fill", "Zomervakantie": "airplane", "Screenshots": "camera.viewfinder", "Code": "chevron.left.forwardslash.chevron.right"] { #expect(FolderNames.symbol(for: name) == symbol, "\(name)") }
        // Not inside another word.
        for name in ["Networking", "Transport", "Facebook", "Beschrijvingen", "Receptie", "Decode", "Catalogus", "Partij", "Xyz", "", "123"] { #expect(FolderNames.symbol(for: name) == nil, "\(name) got \(FolderNames.symbol(for: name) ?? "")") }
        for sign in FolderNames.signs { #expect(NSImage(systemSymbolName: sign.symbol, accessibilityDescription: nil) != nil, "\(sign.symbol)") }
        let studio = Studio.shared, music = try folder("Muziek"), other = try folder("Xyz")
        studio.add(folder: music.url); studio.add(folder: other.url)
        #expect(studio.addSigns(to: [music, other]) == 1 && studio.design(for: music).symbol == "music.note" && studio.drafts[other.path] == nil)
        #expect(studio.addSigns(to: [other]) == 0 && Library.shared.message != nil)
        Library.shared.message = nil
        studio.forgetDrafts(); studio.remove(music); studio.remove(other)
    }

    @Test @MainActor func coloursOverASelection() throws {
        #expect(Spread.colour(.between("#000000", "#FFFFFF"), 0, of: 3) == "#000000" && Spread.colour(.between("#000000", "#FFFFFF"), 2, of: 3) == "#FFFFFF" && Spread.colour(.between("#112233", "#FFFFFF"), 0, of: 1) == "#112233")
        #expect(Set((0..<12).map { Spread.colour(.rainbow, $0, of: 12) }).count == 12)
        // An icon keeps the way it has its colour.
        #expect(Spread.tint(Design { $0.filter = .duotone }, "#FF0000").fill == .none && Spread.tint(Design(), "#FF0000").fill == .gradient && Spread.tint(.standard(isFolder: true), "#FF0000").colour == "#FF0000")
        let studio = Studio.shared, targets = try ["A", "B", "C"].map(folder)
        targets.forEach { studio.add(folder: $0.url) }
        studio.put(.standard(isFolder: true), on: targets)
        studio.spread(.rainbow)
        #expect(Set(targets.map { studio.design(for: $0).colour }).count == 3)
        // The style of one on another.
        studio.copyStyle(targets[0])
        studio.pasteStyle([targets[2]])
        #expect(studio.design(for: targets[2]) == studio.design(for: targets[0]))
        studio.forgetDrafts(); targets.forEach(studio.remove)
        studio.copied = nil
    }

    // MARK: By themselves

    /// Only icons with the theme of the other half of the day change; what someone made stays.
    @Test func followsLightAndDark() {
        let light = Looks.packs[9], dark = Looks.packs[10], own = Design { $0.shape = .star }
        let items = ["/x/A.app": Applied(design: Looks.all[9].app), "/x/B.app": Applied(design: own), "/x/C": Applied(design: Looks.all[9].folder, isFolder: true), "/x/D.app": Applied(design: Looks.all[10].app)]
        let night = Follow.switched(items, light: light, dark: dark, isDark: true)
        #expect(night == ["/x/A.app": Looks.all[10].app, "/x/C": Looks.all[10].folder])
        let after = night.reduce(into: items) { $0[$1.key]?.design = $1.value }
        // Again does nothing, and in the morning they come back.
        #expect(Follow.switched(after, light: light, dark: dark, isDark: true).isEmpty)
        #expect(Follow.switched(after, light: light, dark: dark, isDark: false)["/x/A.app"] == Looks.all[9].app)
        #expect(Follow.switched(items, light: light, dark: light, isDark: true).isEmpty)
    }

    @Test @MainActor func followsTheWallpaper() async throws {
        let target = try folder("Follows"), other = try folder("Stays"), library = Library.shared
        func wallpaper(_ colour: NSColor) throws -> CGImage { try #require(Bitmap.draw(96, 60) { colour.setFill(); $0.fill() }) }
        Backdrop.shared.pretend(try wallpaper(.orange))
        let idea = try #require(Backdrop.shared.ideas(for: target).first)
        await library.apply([(target, idea), (other, red)])
        #expect(Follow.rematched(library.applied).isEmpty)
        Backdrop.shared.pretend(try wallpaper(.blue))
        let new = Follow.rematched(library.applied)
        #expect(Array(new.keys) == [target.path])
        #expect(await library.apply([(target, new[target.path])], quietly: true, isFollowing: true) == [target.path])
        #expect(Follow.rematched(library.applied).isEmpty && IconFile.isSet(target.path))
        // One that cannot be changed gives no message and does not wait for a password.
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: target.path)
        #expect(await library.apply([(target, idea)], quietly: true, isFollowing: true).isEmpty && library.waiting.isEmpty && library.message == nil)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: target.path)
        await library.apply([(target, nil), (other, nil)])
        #expect(!IconFile.isSet(target.path))
    }

    /// The rules of Velieko's own settings.
    @Test func wallpaperOfVelieko() throws {
        func source(_ json: String) throws -> Backdrop.Source? { try JSONDecoder().decode(Velieko.self, from: Data(json.utf8)).source(for: "A", resources: URL(fileURLWithPath: "/r")) }
        let list = #""playlist": [{"id": "1", "path": "/v.mp4", "trimStart": 2}, {"id": "2", "path": "/p.jpg"}]"#
        #expect(try source(#"{"target": "both", "mode": "video", "selectedVideoID": "1", \#(list)}"#) == .video(URL(fileURLWithPath: "/v.mp4"), 2))
        #expect(try source(#"{"target": "desktop", "perDisplay": true, "screenAssignments": {"A": "2"}, "mode": "video", "selectedVideoID": "1", \#(list)}"#) == .picture(URL(fileURLWithPath: "/p.jpg")))
        #expect(try source(#"{"target": "desktop", "perDisplay": true, "screenAssignments": {"A": "off"}}"#) == nil)
        #expect(try source(#"{"target": "lockscreen", "templateID": "space"}"#) == nil)
        #expect(try source(#"{"target": "both", "templateID": "waves"}"#) == .video(URL(fileURLWithPath: "/r/LiveVideos/waves.mp4"), 0))
    }

    // MARK: On disk

    @Test @MainActor func applyAndRestoreFolder() async throws {
        let target = try folder("It's a \"test\" 📁"), before = try pixel(icon(target)), library = Library.shared
        #expect(await library.apply([(target, red)]) == [target.path])
        #expect(IconFile.isSet(target.path) && library.applied[target.path]?.design == red)
        #expect(try pixel(icon(target)).redComponent > 0.9)
        // The original stays known, also for another design on top.
        #expect(try pixel(Originals.image(target, 256)).blueComponent > 0.5)
        await library.apply([(target, nil)])
        #expect(!IconFile.isSet(target.path) && library.applied[target.path] == nil)
        #expect(try FileManager.default.contentsOfDirectory(atPath: target.path).isEmpty)
        #expect(abs(try pixel(icon(target)).blueComponent - before.blueComponent) < 0.05)
    }

    @Test @MainActor func anOlderIconComesBack() async throws {
        let target = try folder("Older"), library = Library.shared
        try IconFile.set(Library.icon(green, for: target), target.path)
        await library.apply([(target, red)])
        await library.apply([(target, Design { $0.shape = .square; $0.fill = .solid; $0.colour = "#0000FF"; $0.content = .none })])
        #expect(try pixel(icon(target)).blueComponent > 0.9)
        await library.apply([(target, nil)])
        #expect(IconFile.isSet(target.path) && IconFile.backup(target.path) == nil)
        #expect(try pixel(icon(target)).greenComponent > 0.9)
    }

    @Test @MainActor func comesBackAfterAnUpdate() async throws {
        let target = try folder("Update"), library = Library.shared
        await library.apply([(target, red)])
        // What an update does: something new in the same place.
        try FileManager.default.removeItem(at: target.url)
        _ = try folder("Update")
        #expect(library.lost.contains { $0.path == target.path })
        await library.reapply()
        #expect(IconFile.isSet(target.path) && !library.lost.contains { $0.path == target.path })
        await library.apply([(target, nil)])
    }

    /// B-12: the icon someone had before Ikooniko stays safe when an update takes the icon of Ikooniko away.
    @Test @MainActor func anOlderIconSurvivesAnUpdate() async throws {
        let target = try folder("Older after update"), library = Library.shared
        try IconFile.set(Library.icon(green, for: target), target.path)
        await library.apply([(target, red)])
        try FileManager.default.removeItem(at: target.url)
        _ = try folder("Older after update")
        await library.reapply()
        #expect(try pixel(icon(target)).redComponent > 0.9)
        await library.apply([(target, nil)])
        #expect(IconFile.isSet(target.path) && IconFile.backup(target.path) == nil)
        #expect(try pixel(icon(target)).greenComponent > 0.9)
    }

    /// B-11: an app that only Finder may change gets the icon back that it had before Ikooniko, not only the standard one.
    @Test @MainActor func anOlderIconIsPastedInFinder() async throws {
        let target = try folder("Older by hand"), library = Library.shared
        try IconFile.set(Library.icon(green, for: target), target.path)
        await library.apply([(target, red)])
        let work = HandWork(target: target, design: nil), before = IconFile.date(target.path)
        let older = try #require(work.icon)
        #expect(try pixel(Bitmap.draw(256, 256) { older.draw(in: $0) }).greenComponent > 0.9)
        #expect(!Library.isPasted(work, since: before))
        // Someone removes the icon, as for other apps: that is not done yet, and the older one is still safe.
        #expect(NSWorkspace.shared.setIcon(nil, forFile: target.path, options: []))
        #expect(!Library.isPasted(work, since: before) && IconFile.backup(target.path) != nil)
        try IconFile.set(older, target.path)
        #expect(Library.isPasted(work, since: before))
        library.byHand = [work]
        library.finish(work)
        #expect(library.applied[target.path] == nil && IconFile.backup(target.path) == nil)
        #expect(try pixel(icon(target)).greenComponent > 0.9)
        library.byHand = []
        // Without an icon of its own there is nothing to paste.
        #expect(HandWork(target: try folder("Plain by hand"), design: nil).icon == nil)
    }

    /// A folder with another name or in another place keeps its icon, its way back and the changes that wait for Apply.
    @Test @MainActor func followsAMovedFolder() async throws {
        let library = Library.shared, studio = Studio.shared, target = try folder("School"), inside = try folder("School/Maths")
        try IconFile.set(Library.icon(green, for: target), target.path)
        studio.add(folder: target.url)
        library.addFolders([inside.url])
        await library.apply([(target, red), (inside, red)])
        library.follow()
        studio.put(Design { $0.base = .folder; $0.colour = "#123456"; $0.fill = .solid }, on: [target])
        let new = work.appendingPathComponent("Old school"), other = work.appendingPathComponent("Archive", isDirectory: true)
        try FileManager.default.moveItem(at: target.url, to: new)
        studio.follow()
        #expect(library.applied[target.path] == nil && library.applied[new.path]?.design == red && !library.folders.contains(target.path))
        #expect(library.applied[new.path + "/Maths"]?.design == red && library.folders.contains(new.path + "/Maths"))
        #expect(studio.drafts[new.path]?.colour == "#123456" && studio.drafts[target.path] == nil)
        // Again, now to another folder; dropping it on the window does not make it a new one.
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
        let last = other.appendingPathComponent("School")
        try FileManager.default.moveItem(at: new, to: last)
        studio.drop([last])
        #expect(library.applied[last.path]?.design == red && library.folders.filter { $0 == last.path }.count == 1)
        #expect(Library(in: AppInfo.support).applied[last.path]?.design == red)
        studio.forgetDrafts()
        await library.apply([(.folder(last), nil), (.folder(last.appendingPathComponent("Maths")), nil)])
        #expect(try pixel(icon(.folder(last))).greenComponent > 0.9 && !IconFile.isSet(last.path + "/Maths"))
        // Thrown away: nothing to find, and nothing breaks.
        try FileManager.default.removeItem(at: last)
        #expect(library.follow().isEmpty)
        library.removeFolder(last.path); library.removeFolder(last.path + "/Maths")
        #expect(library.follow().isEmpty && library.notes[last.path] == nil)
    }

    /// Renamed, and a new folder made with the old name: the icon belongs to the first one. Also when names shift: A to B, and B to C.
    @Test @MainActor func aNewFolderWithTheOldName() async throws {
        let library = Library.shared, studio = Studio.shared, files = FileManager.default
        let a = try folder("Projects"), b = try folder("Projects 1"), c = work.appendingPathComponent("Projects 2")
        try IconFile.set(Library.icon(green, for: a), a.path)
        studio.add(folder: a.url); studio.add(folder: b.url)
        await library.apply([(a, red), (b, green)])
        library.follow()
        try files.moveItem(at: b.url, to: c)
        try files.moveItem(at: a.url, to: b.url)
        try files.createDirectory(at: a.url, withIntermediateDirectories: true)
        studio.follow()
        #expect(library.applied[a.path] == nil && library.applied[b.path]?.design == red && library.applied[c.path]?.design == green)
        #expect(library.lost.isEmpty && library.follow().isEmpty)
        // The icon from before Ikooniko went along with the right one.
        await library.apply([(.folder(b.url), nil), (.folder(c), nil)])
        #expect(try pixel(icon(.folder(b.url))).greenComponent > 0.9 && !IconFile.isSet(c.path))
        for path in [a.path, b.path, c.path] { library.removeFolder(path) }
    }

    /// Only capitals changed: for macOS that is the same place, for a list of names it is another one.
    @Test @MainActor func otherCapitals() async throws {
        let library = Library.shared, studio = Studio.shared, target = try folder("holiday")
        studio.add(folder: target.url)
        await library.apply([(target, red)])
        library.follow()
        let new = work.appendingPathComponent("Holiday")
        try FileManager.default.moveItem(at: target.url, to: new)
        studio.drop([new])
        #expect(library.folders.filter { $0.lowercased() == new.path.lowercased() } == [new.path])
        #expect(library.applied[new.path]?.design == red && library.applied[target.path] == nil)
        await library.apply([(.folder(new), nil)])
        #expect(!IconFile.isSet(new.path))
        library.removeFolder(new.path)
    }

    /// A picture that is dropped right after a folder was renamed still goes on that folder.
    @Test @MainActor func changesAfterRenaming() async throws {
        let library = Library.shared, studio = Studio.shared, target = try folder("Before"), new = work.appendingPathComponent("After")
        studio.add(folder: target.url)
        await library.apply([(target, red)])
        library.follow()
        try FileManager.default.moveItem(at: target.url, to: new)
        studio.follow(isSure: true)
        #expect(studio.selected.map(\.path) == [new.path] && studio.target(target.path) == nil)
        studio.change { $0.colour = "#123456" }
        #expect(studio.drafts[new.path]?.colour == "#123456")
        studio.forgetDrafts()
        await library.apply([(.folder(new), nil)])
        library.removeFolder(new.path)
    }

    /// An icon that was kept for something that was never changed must not end up on what comes in its place.
    @Test @MainActor func noIconOfAnother() async throws {
        let library = Library.shared, target = try folder("Plain"), other = try folder("Taken"), files = FileManager.default
        try IconFile.set(Library.icon(green, for: other), other.path)
        try IconFile.keepBackup(other.path)
        library.addFolders([target.url])
        await library.apply([(target, red)])
        library.follow()
        try files.removeItem(at: other.url)
        try files.moveItem(at: target.url, to: other.url)
        #expect(library.follow() == [target.path: other.path])
        await library.apply([(other, nil)])
        #expect(!IconFile.isSet(other.path))
        library.removeFolder(other.path)
    }

    /// An app that was put aside and then thrown away: looking for it stops, or Ikooniko would read all apps again every half minute.
    @Test @MainActor func stopsLookingForWhatIsGone() async throws {
        let library = Library.shared, app = work.appendingPathComponent("Gone.app"), aside = work.appendingPathComponent("Aside 2.app")
        try FileManager.default.createDirectory(at: app.appendingPathComponent("Contents"), withIntermediateDirectories: true)
        await library.apply([(.app(app), red)])
        library.follow()
        try FileManager.default.moveItem(at: app, to: aside)
        #expect(library.follow().isEmpty && library.isWaitingForMoved)
        try FileManager.default.removeItem(at: aside)
        #expect(library.follow().isEmpty && !library.isWaitingForMoved)
        library.removeApp(app.path)
    }

    /// An update takes an app away for a moment: that is not the same as moving it.
    @Test @MainActor func followsAnAppOnlyAfterAWhile() async throws {
        let library = Library.shared, app = work.appendingPathComponent("Moving.app"), aside = work.appendingPathComponent("Aside.app")
        try FileManager.default.createDirectory(at: app.appendingPathComponent("Contents"), withIntermediateDirectories: true)
        await library.apply([(.app(app), red)])
        library.follow()
        try FileManager.default.moveItem(at: app, to: aside)
        #expect(library.follow().isEmpty && library.isWaitingForMoved && library.applied[app.path] != nil)
        library.missing[app.path] = Date(timeIntervalSinceNow: -Library.patience - 1)
        #expect(library.follow() == [app.path: aside.path] && library.apps.contains(aside.path) && !library.isWaitingForMoved)
        for path in ["/Applications/.App.app", "/private/var/x/App.app", "/Users/a/Library/Caches/App.app", "/Applications/App.app.old"] { #expect(!Moved.isHome(ofApp: path)) }
        #expect(Moved.isHome(ofApp: "/Applications/Games/App.app"))
        await library.apply([(.app(aside), nil)])
        library.removeApp(aside.path)
    }

    /// Removed by accident: undo brings it back in the same place, the last one first.
    @Test @MainActor func removedComesBack() throws {
        let library = Library.shared, studio = Studio.shared
        // Other tests share this library: what they removed is not what this one brings back.
        let found = (Set(library.styles.map(\.id)), Set(library.packs.map(\.id)))
        while let old = library.removed.last { library.bringBack(old) }
        let ids = ["C", "B", "A"].map { library.addStyle($0, red) }, before = library.styles, packs = library.packs
        library.addPack(Pack(id: "test.undo", name: "Undo", apps: red))
        studio.tab = .library
        studio.libraryChoice = ids[1]
        for id in [ids[1], ids[0]] { studio.remove(style: try #require(library.styles.first { $0.id == id })) }
        #expect(library.styles.count == before.count - 2 && library.showsRemoved && studio.libraryChoice != ids[1])
        library.removePack("test.undo")
        // On this page undo is about the library.
        studio.bringBack()
        #expect(studio.libraryChoice == ids[0] && !library.packs.contains { $0.id == "test.undo" })
        studio.bringBack()
        #expect(library.styles == before && Library(in: AppInfo.support).styles.map(\.id) == before.map(\.id))
        studio.bringBack()
        #expect(library.styles == before)
        studio.tab = .themes
        studio.bringBack()
        #expect(library.packs.first?.id == "test.undo" && studio.packID == "test.undo")
        library.removePack("test.undo")
        for id in ids { library.removeStyle(id) }
        #expect(library.packs == packs)
        for style in library.styles where !found.0.contains(style.id) { library.removeStyle(style.id) }
        for pack in library.packs where !found.1.contains(pack.id) { library.removePack(pack.id) }
        library.showsRemoved = false
        studio.tab = .apps
    }

    /// Dockiko asks for an app: only a real bundle ID, in a normal place, and it only chooses.
    @Test @MainActor func opensTheAppDockikoAsksFor() async throws {
        for id in ["com.apple.Safari", "io.github.catelixs.ikooniko", "com.some_one.App-2"] { #expect(OpenLink.isID(id)) }
        for id in ["", "Safari", "/Applications/App.app", "com.x/../y", "com.x y", "com.x\n", "com.é.app", "https://a.b", "a." + String(repeating: "b", count: 200)] { #expect(!OpenLink.isID(id)) }

        let app = work.appendingPathComponent("Asked.app"), library = Library.shared
        try FileManager.default.createDirectory(at: app.appendingPathComponent("Contents"), withIntermediateDirectories: true)
        // A temporary folder, something that is gone, and an app inside another one.
        #expect(OpenLink.app("a.b.c") { _ in app } == nil)
        #expect(OpenLink.app("a.b.c") { _ in URL(fileURLWithPath: "/Applications/Not here.app") } == nil && OpenLink.app("a.b.c") { _ in nil } == nil)
        #expect(OpenLink.app("a b") { _ in URL(fileURLWithPath: "/System/Applications/Calculator.app") } == nil)
        #expect(OpenLink.app("com.apple.calculator") { _ in URL(fileURLWithPath: "/System/Applications/Calculator.app") }?.lastPathComponent == "Calculator.app")

        // Many at once: the first counts, wrong ones do nothing.
        let name = Notification.Name("io.github.catelixs.ikooniko.test-\(UUID().uuidString)")
        var heard: [String] = []
        let link = OpenLink(name) { heard.append($0) }
        func post(_ id: String) { DistributedNotificationCenter.default().postNotificationName(name, object: id, userInfo: nil, deliverImmediately: true) }
        post("/etc/passwd"); post("not an id")
        for index in 0..<50 { post("com.test.app\(index)") }
        for _ in 0..<100 where heard.isEmpty { try await Task.sleep(for: .milliseconds(50)) }
        try await Task.sleep(for: .milliseconds(300))
        #expect(heard == ["com.test.app0"])
        withExtendedLifetime(link) {}

        // Before the list of apps is there it waits, and the app is not remembered as one from elsewhere.
        let fresh = Studio(), calculator = URL(fileURLWithPath: "/System/Applications/Calculator.app"), (added, drafts, applied) = (library.apps, fresh.drafts, library.applied)
        fresh.tab = .themes
        fresh.show(app: calculator)
        #expect(fresh.whenListed != nil && fresh.tab == .themes)
        fresh.refresh()
        for _ in 0..<200 where fresh.whenListed != nil { try await Task.sleep(for: .milliseconds(50)) }
        #expect(fresh.tab == .apps && fresh.selection == [calculator.path] && fresh.selected.first?.isProtected == true)
        #expect(library.apps == added && fresh.drafts == drafts && library.applied == applied)
    }

    /// The same theme with the icons of now: no second card, and icons for other Macs stay.
    @Test @MainActor func ownThemeIsUpdated() throws {
        let library = Library.shared, studio = Studio.shared, target = try folder("Theme folder"), new = try folder("New folder")
        for one in [target, new] { studio.add(folder: one.url) }
        let old = Pack(id: "test.own", name: "Mine", about: "Nice", icons: [.init(folder: "Theme folder", design: red), .init(bundleID: "far.away", appName: "Far", design: red)])
        library.addPack(old)
        studio.put(green, on: [target, new])
        var pack = studio.updated(old)
        #expect(pack.id == old.id && pack.icons.count == 3 && pack.design(for: target) == green && pack.design(for: new) == green && pack.icons[1] == old.icons[1])
        #expect(studio.updated(pack) == pack)
        pack.name = "Better"
        library.changePack(pack)
        #expect(library.packs.filter { $0.id == "test.own" }.map(\.name) == ["Better"])
        studio.tab = .themes
        studio.bringBack()
        #expect(library.packs.first { $0.id == "test.own" } == old)
        // Two folders with one name also say where they are.
        let twin = try folder("Else/Theme folder")
        #expect(studio.placeLabel(target) == nil)
        studio.add(folder: twin.url)
        #expect(studio.placeLabel(target) != nil && studio.placeLabel(twin) != nil && studio.placeLabel(new) == nil && twin.place != target.place)
        #expect(studio.placeLabel(twin) == "Else" && studio.placeLabel(new) == nil)
        studio.forgetDrafts()
        library.removePack("test.own")
        for one in [target, new, twin] { studio.remove(one) }
        studio.tab = .apps
    }

    /// I-01: white pictures without see-through corners are white too.
    @Test func whitePicturesAreWhite() throws {
        func theme(_ colour: NSColor) throws -> Pack {
            let image = try #require(Images.add(try picture(colour, width: 256, height: 256)))
            #expect(!image.isCutOut)
            return Pack(name: "Flat", icons: [.init(appName: "A", design: Design { $0.use(image: image.name, isCutOut: image.isCutOut) })])
        }
        let white = try theme(.white), blue = try theme(.blue)
        #expect(Fitting.of(white).isWhite && !Fitting.of(blue).isWhite)
    }

    /// ⌘F on the settings: in both languages, also with other words, and every setting is in the list.
    @Test @MainActor func settingsAreFound() throws {
        func first(_ query: String) -> String? { Setting.find(query).first?.title }
        #expect(first("doorzichtig") == "Panels" && first("transparency") == "Panels" && first("LANGUAGE") == "Language" && first("taal") == "Language")
        #expect(first("koffie") == "Ikooniko is free and stays free" && first("dock restart") == "You still see an old icon" && first("lettertype") == "Letters")
        #expect(Setting.find("").isEmpty && Setting.find("   ").isEmpty && Setting.find("qqqxyz").isEmpty)
        #expect(Set(Setting.all.map(\.id)).count == Setting.all.count)
        // Every row in the code of these pages.
        let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Sources/Ikooniko")
        func code(_ name: String, from start: String) throws -> Substring {
            let text = try String(contentsOf: sources.appendingPathComponent(name), encoding: .utf8)
            return text[try #require(text.range(of: start)).lowerBound...]
        }
        let known = Set(Setting.all.map(\.title) + Setting.all.map(\.group)), pages = [try code("MainView.swift", from: "struct SettingsPage"), try code("LookPage.swift", from: "struct LookPage"), try code("Updater.swift", from: "struct UpdateSettings")]
        // Only there while something is wrong.
        let hidden = ["macOS does not allow notifications of Ikooniko"]
        var rows = Set<String>()
        for page in pages { for match in page.matches(of: #/\b(?:SettingsGroup|SwitchRow|MenuRow|Row|Amount)\((?:title: )?L\("([^"]+)"/#) { rows.insert(String(match.1)) } }
        #expect(rows.count > 25)
        for row in rows where !hidden.contains(row) { #expect(known.contains(row), "\(row)") }
        // And what lights up is really on a page.
        let all = pages.joined()
        for setting in Setting.all { #expect(all.contains("L(\"\(setting.spot)\""), "\(setting.spot)") }
        let studio = Studio.shared
        studio.tab = .settings; studio.search = "corners"
        studio.show(try #require(Setting.find("corners").first))
        #expect(studio.tab == .look && studio.search.isEmpty && studio.spot == L("Corners"))
        studio.tab = .apps
        #expect(studio.spot == nil)
    }

    @Test func themesAreFound() {
        let pack = Pack(name: "Été", author: "Emma", about: "For the beach", icons: [])
        #expect(pack.fits(Wanted("ete emma")) && pack.fits(Wanted("BEACH")) && !pack.fits(Wanted("ete noah")))
        for pack in Looks.packs { for name in Wanted.both(pack.name) { #expect(pack.fits(Wanted(name))) } }
    }

    /// B-13: icons that did change are not called unchanged.
    @Test func skippedIsNotNothing() {
        #expect(Library.cancelled(done: 0) == L("Nothing was changed: the password was not given."))
        #expect(Library.cancelled(done: 2) != Library.cancelled(done: 0))
    }

    @Test @MainActor func signatureOfAppStaysValid() async throws {
        let app = work.appendingPathComponent("Test.app")
        try FileManager.default.createDirectory(at: app.appendingPathComponent("Contents/MacOS"), withIntermediateDirectories: true)
        try FileManager.default.copyItem(atPath: "/usr/bin/true", toPath: app.path + "/Contents/MacOS/Test")
        try (["CFBundleExecutable": "Test", "CFBundleIdentifier": "test.ikooniko", "CFBundlePackageType": "APPL"] as NSDictionary).write(to: app.appendingPathComponent("Contents/Info.plist"))
        #expect(run("/usr/bin/codesign", ["--force", "--sign", "-", app.path]) == 0)
        let target = Target.app(app)
        #expect(await Library.shared.apply([(target, red)]) == [target.path])
        #expect(run("/usr/bin/codesign", ["--verify", app.path]) == 0)
        await Library.shared.apply([(target, nil)])
        #expect(run("/usr/bin/codesign", ["--verify", "--strict", app.path]) == 0)
    }

    /// The same commands as with a password, but on folders that need none.
    @Test func administratorCommands() throws {
        let first = try folder("Bob's $HOME `apps`"), second = try folder("Second"), jobs = work.appendingPathComponent("jobs", isDirectory: true)
        let icon = Library.icon(red, for: first)
        func shell(_ jobList: [IconFile.Job]) throws -> String {
            let process = Process(), pipe = Pipe()
            process.executableURL = URL(fileURLWithPath: "/bin/sh")
            process.arguments = ["-c", try IconFile.script(jobList, in: jobs)]
            process.standardOutput = pipe
            try process.run()
            process.waitUntilExit()
            return String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        }
        let output = try shell([.init(path: first.path, icon: icon), .init(path: "/nowhere/at all", icon: icon), .init(path: second.path, icon: icon)])
        #expect(IconFile.failures(output) == [1])
        #expect(IconFile.isSet(first.path) && IconFile.isSet(second.path))
        #expect(try pixel(self.icon(first)).redComponent > 0.9)
        #expect(IconFile.failures(try shell([.init(path: first.path, icon: nil)])).isEmpty)
        #expect(!IconFile.isSet(first.path) && IconFile.isSet(second.path))
        #expect(try FileManager.default.contentsOfDirectory(atPath: first.path).isEmpty)
    }

    /// Without permission macOS calls your own apps not writable; a password must not be asked then.
    @Test func passwordOnlyForAppsOfOthers() throws {
        let mine = try folder("Mine")
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: mine.path)
        #expect(access(mine.path, W_OK) != 0 && !IconFile.needsPassword(mine.path) && IconFile.isBlocked(mine.path))
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: mine.path)
        #expect(!IconFile.isBlocked(mine.path))
        #expect(IconFile.needsPassword("/usr/bin") && !IconFile.isBlocked("/usr/bin"))
    }

    /// What macOS stops is remembered, to try again after the permission.
    @Test @MainActor func refusedCanBeTriedAgain() async throws {
        let app = work.appendingPathComponent("Closed.app"), library = Library.shared
        try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: app.path)
        #expect(await library.apply([(Target.app(app), red)]).isEmpty)
        #expect(library.needsPermission && library.refused.map(\.target.path) == [app.path] && library.applied[app.path] == nil)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: app.path)
        #expect(await library.apply(library.refused) == [app.path])
        #expect(!library.needsPermission && library.refused.isEmpty && IconFile.isSet(app.path))
        await library.apply([(Target.app(app), nil)])
    }

    // MARK: Found while bug hunting

    /// What iCloud does with Desktop and Documents.
    @Test @MainActor func foldersLockedByICloud() async throws {
        let target = try folder("Synced")
        #expect(!target.isProtected && run("/bin/chmod", ["+a", "everyone deny writeextattr", target.path]) == 0)
        let locked = Target.folder(target.url)
        #expect(locked.isProtected && locked.lockedReason != Target(path: "/x.app", name: "x").lockedReason)
        // Also when it goes wrong anyway, no half icon stays behind.
        #expect(throws: IconFile.Problem.self) { try IconFile.set(Library.icon(red, for: target), target.path) }
        #expect(try FileManager.default.contentsOfDirectory(atPath: target.path).isEmpty)
        #expect(await Library.shared.apply([(locked, red)]).isEmpty)
        run("/bin/chmod", ["-N", target.path])
        #expect(!Target.folder(target.url).isProtected)
    }

    /// A folder that fails may not hide the explanation about the permission for apps.
    @Test @MainActor func failedFolderDoesNotHidePermission() async throws {
        let library = Library.shared, closed = try folder("Closed folder")
        var apps: [Target] = []
        for name in ["One.app", "Two.app"] {
            let app = work.appendingPathComponent(name)
            try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
            apps.append(.app(app))
        }
        let all = apps + [closed]
        for item in all { try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: item.path) }
        Log.shared.clear()
        await library.apply(all.map { ($0, red) })
        #expect(library.needsPermission && library.refused.map(\.target) == apps && library.message != nil)
        // Only the first app was really tried.
        #expect(Log.shared.entries.filter { $0.kind == .error }.count == 2)
        // Something in the background leaves the explanation alone.
        let other = try folder("Quiet")
        await library.apply([(other, red)], quietly: true)
        #expect(library.needsPermission && !library.refused.isEmpty)
        // And what is closed waits, without a new error every time.
        let errors = Log.shared.entries.count
        await library.apply([(apps[0], red)], quietly: true)
        await library.apply([(apps[0], red)], quietly: true)
        #expect(library.waiting == [apps[0]] && Log.shared.entries.count == errors)
        for item in all { try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: item.path) }
        await library.apply([(apps[0], red)])
        #expect(library.waiting.isEmpty && !library.needsPermission)
        await library.apply([(apps[0], nil), (other, nil)])
    }

    /// The guide is the same in both languages, and every place that opens it exists.
    @Test func guide() {
        let english = Guide.read(dutch: false), dutch = Guide.read(dutch: true)
        #expect(english.count > 8 && english.map(\.id) == dutch.map(\.id) && Set(english.map(\.id)).count == english.count)
        #expect(zip(english, dutch).allSatisfy { $0.blocks.count == $1.blocks.count && !$0.blocks.isEmpty })
        #expect(["start", "paste", "permission"].allSatisfy { id in english.contains { $0.id == id } })
    }

    /// The folders inside get the look of the folder around them, but not files, hidden things or a folder with its own look.
    @Test @MainActor func subfolders() throws {
        let studio = Studio.shared, library = Library.shared, parent = try folder("Parent")
        let one = try folder("Parent/One"), two = try folder("Parent/Two"), own = try folder("Parent/Zown")
        _ = try folder("Parent/.hidden")
        try Data().write(to: parent.url.appendingPathComponent("file.txt"))
        studio.add(folder: own.url)
        let other = Design { $0.base = .folder; $0.fill = .solid; $0.colour = "#123456" }
        studio.put(other, on: [own])
        studio.add(folder: parent.url)
        studio.put(red, on: [parent])
        studio.addSubfolders(of: parent)
        #expect(studio.selection == [parent, one, two, own].map(\.path))
        #expect(studio.drafts[one.path] == studio.drafts[parent.path] && studio.drafts[two.path] == studio.drafts[parent.path] && studio.drafts[own.path] == other)
        studio.addSubfolders(of: parent)
        #expect(library.folders.filter { $0 == one.path }.count == 1)
        studio.addSubfolders(of: one)
        #expect(library.message != nil)
        library.message = nil
        for target in [parent, one, two, own] { studio.remove(target) }
    }

    /// Apps that only Finder may change: Ikooniko notices the pasted icon and remembers it as its own.
    @Test @MainActor func pastedInFinder() async throws {
        let library = Library.shared, studio = Studio.shared, target = try folder("Pasted")
        studio.add(folder: target.url)
        studio.put(red, on: [target])
        let icon = Library.icon(red, for: target), work = HandWork(target: target, design: red, icon: icon)
        library.byHand = [work]
        #expect(!Library.isPasted(work, since: nil))
        try IconFile.set(icon, target.path)
        #expect(Library.isPasted(work, since: nil) && !Library.isPasted(work, since: IconFile.date(target.path)))
        studio.finished(work)
        #expect(library.applied[target.path]?.design == red && studio.pending.isEmpty && library.byHand.allSatisfy(\.isDone))
        let back = HandWork(target: target, design: nil)
        #expect(!Library.isPasted(back, since: nil))
        library.byHand = []
        // "Leave as they are" only forgets the changes.
        studio.change { $0.colour = "#00FF00" }
        studio.leave([target])
        #expect(studio.pending.isEmpty && IconFile.isSet(target.path))
        await library.apply([(target, nil)])
        #expect(Library.isPasted(back, since: nil))
        studio.remove(target)
    }

    /// Changing something again while Ikooniko is still busy with it.
    @Test @MainActor func changeDuringApply() async throws {
        let studio = Studio.shared, target = try folder("Busy"), blue = Design { $0.base = .folder; $0.content = .none; $0.fill = .solid; $0.colour = "#0000FF" }
        studio.add(folder: target.url)
        studio.put(red, on: [target])
        studio.apply([target])
        while Library.shared.progress == nil { await Task.yield() }
        studio.put(blue, on: [target])
        while Library.shared.progress != nil { try await Task.sleep(nanoseconds: 5_000_000) }
        try await Task.sleep(nanoseconds: 50_000_000)
        #expect(Library.shared.applied[target.path]?.design == red && studio.drafts[target.path] == blue)
        studio.forgetDrafts()
        await Library.shared.apply([(target, nil)])
        studio.remove(target)
    }

    // MARK: Packs

    @Test func packsTravel() throws {
        let image = try #require(Images.add(try picture(.orange)))
        let pack = Pack(name: "Test", author: "Someone", apps: Looks.all[1].app, icons: [
            .init(bundleID: "com.example.one", design: Design { $0.use(image: image.name, isCutOut: false) }), .init(folder: "Documents", design: Looks.all[1].folder)
        ])
        let file = work.appendingPathComponent("Test.iko")
        try PackFile.write(pack, to: file)
        try PackFile.write(pack, to: file)
        let back = try PackFile.read(file)
        #expect(back == pack)
        #expect(back.design(for: Target(path: "/x/One.app", name: "One", bundleID: "com.example.one"))?.content == .image)
        #expect(back.design(for: Target(path: "/x/Two.app", name: "Two", bundleID: "com.example.two")) == pack.apps)
        #expect(back.design(for: Target(path: "/x/Documents", name: "Documenten", isFolder: true)) == Looks.all[1].folder)
        #expect(back.design(for: Target(path: "/x/Other", name: "Other", isFolder: true)) == nil)
    }

    @Test func handMadePack() throws {
        let root = work.appendingPathComponent("hand", isDirectory: true)
        try FileManager.default.createDirectory(at: root.appendingPathComponent("icons"), withIntermediateDirectories: true)
        try picture(.purple).write(to: root.appendingPathComponent("icons/a.png"))
        try Data(#"{"format": 1, "name": "Hand", "icons": [{"bundleID": "com.a", "icon": "icons/a.png"}, {"appName": "B", "icon": "icons/none.png"}, 7]}"#.utf8).write(to: root.appendingPathComponent("pack.json"))
        let pack = try PackFile.read(folder: root)
        #expect(pack.icons.count == 1 && Images.load(pack.icons[0].design.image) != nil)
    }

    /// The example people copy from the documentation has to work.
    @Test func exampleInTheDocumentation() throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("docs/pack-spec.md")
        let parts = try String(contentsOf: file, encoding: .utf8).components(separatedBy: "```json\n")
        let json = try #require(parts.last?.components(separatedBy: "```").first)
        let pack = try JSONDecoder().decode(Pack.self, from: Data(json.utf8))
        #expect(pack.icons.count == 2 && pack.icons[0].design.content == .image && pack.icons[1].design.symbol == "arrow.down")
        #expect(pack.apps?.filter == .duotone && pack.folders?.base == .folder && pack.folders?.colour == "#34488F")
    }

    @Test func untrustedPacksStayInside() throws {
        let root = work.appendingPathComponent("bad", isDirectory: true), secret = work.appendingPathComponent("secret.png")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try picture(.red).write(to: secret)
        try FileManager.default.createSymbolicLink(at: root.appendingPathComponent("link.png"), withDestinationURL: secret)
        for name in ["../secret.png", secret.path, "link.png", "", "."] { #expect(PackFile.inside(name, root) == nil, "\(name)") }
        try Data(#"{"format": 1, "name": "Bad", "icons": [{"bundleID": "a", "icon": "../secret.png"}]}"#.utf8).write(to: root.appendingPathComponent("pack.json"))
        #expect(throws: PackFile.Problem.self) { try PackFile.read(folder: root) }
        try Data(#"{"format": 2, "name": "Newer"}"#.utf8).write(to: root.appendingPathComponent("pack.json"))
        #expect(throws: PackFile.Problem.self) { try PackFile.read(folder: root) }
        #expect(throws: PackFile.Problem.self) { try PackFile.read(secret) }
    }

    // MARK: Icon Creator and library

    @Test func fontsAndOpacity() throws {
        let target = Target.creator
        func icon(_ change: (inout Design) -> Void) -> CGImage? {
            Renderer.image(Design { $0.shape = .square; $0.fill = .solid; $0.colour = "#000000"; $0.content = .text; $0.text = "■"; $0.size = 1; change(&$0) }, for: Library.subject(target), pixels: 128)
        }
        let solid = try pixel(icon { _ in }).redComponent, half = try pixel(icon { $0.opacity = 0.5 }).redComponent
        #expect(solid > 0.95 && (0.4...0.6).contains(half))
        // A font that someone else has becomes the usual one.
        #expect(Renderer.font("No Such Font", 20).fontName == Renderer.font("", 20).fontName)
        #expect(Renderer.font("Courier New", 20).familyName == "Courier New" && Renderer.font("serif", 20).fontName != Renderer.font("", 20).fontName)
        let odd = try JSONDecoder().decode(Design.self, from: Data(#"{"opacity": -3, "font": 7}"#.utf8))
        #expect(odd.opacity == Design.opacityRange.lowerBound && odd.font.isEmpty)
    }

    /// Restyling an own icon leaves the picture alone.
    @Test func creatorKeepsThePicture() {
        for look in Looks.all {
            let new = Looks.restyle(Design { $0.content = .text; $0.text = "Iko"; $0.font = "serif"; $0.x = 0.1 }, as: look)
            #expect(new.content == .text && new.text == "Iko" && new.font == "serif" && new.x == 0.1 && new.fill != .none && new.shape != .free && new.ink != new.colour, "\(look.id)")
        }
    }

    @Test @MainActor func creatorAndLibrary() throws {
        let studio = Studio.shared, library = Library.shared, target = try folder("Placed")
        studio.create()
        #expect(!studio.isUnsaved && studio.selection == [Target.creator.path] && studio.pending.isEmpty)
        studio.change { $0.symbol = "leaf.fill" }
        #expect(studio.isUnsaved && studio.pending.isEmpty)
        studio.save(as: "Leaf", isNew: false)
        let id = try #require(studio.editing)
        #expect(!studio.isUnsaved && library.styles.first?.name == "Leaf")
        // Later: open it again, change it, and keep it in the same place.
        studio.create()
        studio.edit(try #require(library.styles.first { $0.id == id }))
        studio.change { $0.symbol = "star.fill" }
        studio.save(as: "Star", isNew: false)
        let saved = try #require(library.styles.first { $0.id == id })
        #expect(saved.name == "Star" && saved.design.symbol == "star.fill" && library.styles.filter { $0.id == id }.count == 1)
        library.changeStyle(id) { $0.category = "Work"; $0.isFavourite = true }
        #expect(library.categories == ["Work"] && library.favouritesFirst.first?.id == id)
        // On a folder, and back with undo; that does not touch the icon in the Icon Creator.
        studio.add(folder: target.url)
        studio.put(saved.design, on: [target])
        #expect(studio.tab == .folders && studio.pending == [target.path: saved.design])
        studio.forgetDrafts()
        #expect(studio.pending.isEmpty && studio.design(for: .creator) == saved.design)
        studio.undo()
        #expect(studio.pending.count == 1)
        studio.forgetDrafts()
        studio.remove(target)
        library.removeStyle(id)
    }

    @Test @MainActor func droppedImagesBecomeLibraryIcons() throws {
        let file = work.appendingPathComponent("Beach.png"), library = Library.shared
        try picture(.brown).write(to: file)
        Studio.shared.tab = .library
        Studio.shared.drop([file])
        let new = try #require(library.styles.first)
        #expect(new.name == "Beach" && new.design.content == .image && Studio.shared.libraryChoice == new.id)
        library.removeStyle(new.id)
        library.removeImage(new.design.image)
    }

    /// Styles of an earlier version have no category or date.
    @Test func olderStylesStillOpen() throws {
        let old = try JSONDecoder().decode(SavedStyle.self, from: Data(#"{"id": "9B2C5C0E-6C7B-4D2F-8C38-111111111111", "name": "Old", "design": {"symbol": "star"}}"#.utf8))
        #expect(old.name == "Old" && !old.isFavourite && old.category.isEmpty && old.id.uuidString.hasSuffix("111111111111"))
    }

    @Test func exportsIconFiles() throws {
        let data = try #require(Bitmap.file(.icns) { Renderer.image(Looks.start, for: Library.subject(.creator), pixels: $0) }), file = work.appendingPathComponent("a.icns")
        try data.write(to: file)
        #expect(Inspector.sizes(file) == [16, 32, 64, 128, 256, 512, 1024])
        #expect(NSImage(contentsOf: file) != nil && Images.add(file)?.isCutOut == true)
    }

    // MARK: Backup

    @Test @MainActor func backupTravels() async throws {
        let library = Library.shared, studio = Studio.shared, target = try folder("Kept"), file = work.appendingPathComponent("All.ikobackup")
        let image = try #require(Images.add(try picture(.magenta))), design = Design { $0.use(image: image.name, isCutOut: false) }
        studio.add(folder: target.url)
        library.addColour("#ABCDEF"); library.addImage(image.name)
        let id = library.addStyle("Magenta", design, category: "Trip")
        library.addPack(Pack(id: "test.backup", name: "B", icons: [.init(folder: "Kept", design: design)]))
        await library.apply([(target, design)])
        try Backup.write(to: file)
        // Another Mac: nothing is there yet.
        await library.apply([(target, nil)])
        library.removeStyle(id); library.removePack("test.backup"); library.removeColour("#ABCDEF"); library.removeImage(image.name); library.removeFolder(target.path)
        try FileManager.default.removeItem(at: try #require(Images.url(image.name)))
        Images.forget()
        let count = studio.read(try Backup.read(file))
        #expect(count == 1 && studio.pending[target.path] == design && !IconFile.isSet(target.path))
        #expect(library.styles.contains { $0.id == id && $0.category == "Trip" && $0.design == design } && library.packs.contains { $0.id == "test.backup" })
        #expect(library.colours.contains("#ABCDEF") && library.images.contains(image.name) && library.folders.contains(target.path) && Images.load(image.name) != nil)
        // Twice gives nothing double.
        studio.read(try Backup.read(file))
        #expect(library.styles.filter { $0.id == id }.count == 1 && library.folders.filter { $0 == target.path }.count == 1)
        studio.forgetDrafts(); studio.remove(target)
        library.removeStyle(id); library.removePack("test.backup"); library.removeColour("#ABCDEF"); library.removeImage(image.name)
    }

    @Test func untrustedBackup() throws {
        let file = work.appendingPathComponent("bad.ikobackup")
        try picture(.red).write(to: work.appendingPathComponent("outside.png"))
        try PackFile.zip(to: file) {
            try Data(#"{"format": 1, "folders": ["/System/Library", "/nowhere"], "apps": ["/etc"], "images": ["../outside.png"], "styles": [{"name": "x", "design": {"content": "image", "image": "../outside.png"}}, 3], "icons": [{"path": 4}]}"#.utf8).write(to: $0.appendingPathComponent(Backup.manifest))
        }
        let backup = try Backup.read(file)
        #expect(backup.folders.isEmpty && backup.apps.isEmpty && backup.images.isEmpty && backup.styles.isEmpty && backup.icons.isEmpty)
        try PackFile.zip(to: file) { try Data(#"{"format": 9}"#.utf8).write(to: $0.appendingPathComponent(Backup.manifest)) }
        #expect(throws: PackFile.Problem.self) { try Backup.read(file) }
        #expect(throws: (any Error).self) { try Backup.read(work.appendingPathComponent("outside.png")) }
    }

    // MARK: Developer Mode

    @Test @MainActor func historyAndDetails() async throws {
        let target = try folder("Seen"), log = Log.shared
        log.clear()
        await Library.shared.apply([(target, red)])
        #expect(log.entries.first?.kind == .change && log.entries.first?.detail == target.path)
        let facts = Inspector.facts(target), plain = Inspector.facts(.app(URL(fileURLWithPath: "/System/Applications/Calculator.app"), isProtected: true))
        #expect(facts.contains { $0.name == L("Changed by Ikooniko") } && facts.contains { $0.name == L("Size of that icon") })
        #expect(plain.contains { $0.value == "com.apple.calculator" } && plain.contains { $0.value == L("No, it belongs to macOS") })
        await Library.shared.apply([(target, nil)])
        Log.add(.error, "x", FileManager.default.homeDirectoryForCurrentUser.path + "/secret")
        #expect(log.entries.first?.detail == "~/secret")
        #expect(!Inspector.report().contains(NSUserName()) && !Inspector.report().contains("Seen"))
        log.clear()
    }

    @Test func doublesInTheDock() {
        func item(_ url: String?) -> [String: Any] { ["GUID": 1, "tile-data": url.map { ["file-data": ["_CFURLString": $0]] } ?? [:]] }
        let kept = [item("file:///Applications/Opera%20GX.app/"), item("file:///Applications/Discord.app/")]
        let recent = [item("file:///Applications/T3%20Code.app/"), item("file:///Applications/Opera%20GX.app"), item(nil)]
        #expect(Target.withoutDoubles(recent: recent, kept: kept).count == 2)
        #expect(Target.withoutDoubles(recent: recent, kept: []).count == 3)
        #expect(Target.withoutDoubles(recent: [], kept: kept).isEmpty)
    }

    @Test func themeTester() throws {
        let good = work.appendingPathComponent("good.iko"), bad = work.appendingPathComponent("bad.iko"), documents = Target(path: "/x/Documents", name: "Documents", isFolder: true)
        try PackFile.write(Pack(name: "Good", license: "CC0", folders: Looks.all[1].folder), to: good)
        let checks = Inspector.check(good, on: [documents])
        #expect(checks.count > 2 && checks.allSatisfy(\.isGood))
        try PackFile.zip(to: bad) { try Data(#"{"format": 1, "name": "Bad", "folders": {"base": "folder"}, "icons": [{"bundleID": "a", "icon": "icons/none.png"}]}"#.utf8).write(to: $0.appendingPathComponent("pack.json")) }
        #expect(Inspector.check(bad, on: [documents]).filter { !$0.isGood }.count == 2)
        #expect(Inspector.check(work.appendingPathComponent("none.iko"), on: []).map(\.isGood) == [false])
    }

    // MARK: Texts

    @Test func everythingIsTranslated() throws {
        let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Sources/Ikooniko")
        var texts = Set(Looks.all.map(\.name) + Backdrop.names + Symbols.groups.map(\.title) + OnlinePacks.all.map(\.about))
        for file in try FileManager.default.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil) where file.pathExtension == "swift" && file.lastPathComponent != "Localization.swift" {
            for match in try String(contentsOf: file, encoding: .utf8).matches(of: #/\bL\("((?:[^"\\]|\\.)*)"/#) { texts.insert(String(match.1)) }
        }
        #expect(texts.count > 200)
        for text in texts { #expect(Translations.dutch[text] != nil, "\(text)") }
        for (english, dutch) in Translations.dutch {
            #expect(texts.contains(english), "not used: \(english)")
            #expect(english.matches(of: #/%[@d]/#).map { String($0.0) } == dutch.matches(of: #/%[@d]/#).map { String($0.0) }, "\(english)")
        }
    }

    @discardableResult private func run(_ tool: String, _ arguments: [String]) -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.standardError = FileHandle.nullDevice
        try? process.run()
        process.waitUntilExit()
        return process.terminationStatus
    }

    /// Something that only works in the background and has no icon is not between the apps that people know.
    @Test func helpersComeLast() throws {
        let place = FileManager.default.temporaryDirectory.appendingPathComponent("ikooniko-test-helpers-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: place) }
        func app(_ name: String, _ info: [String: Any]) throws -> Target {
            let contents = place.appendingPathComponent("\(name).app/Contents", isDirectory: true)
            try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
            try PropertyListSerialization.data(fromPropertyList: info.merging(["CFBundleIdentifier": "x.\(name)"]) { $1 }, format: .xml, options: 0).write(to: contents.appendingPathComponent("Info.plist"))
            return .app(contents.deletingLastPathComponent())
        }
        let helper = try app("A", ["LSBackgroundOnly": true]), text = try app("B", ["LSBackgroundOnly": "1"])
        // In the menu bar, and one like OneDrive: real apps.
        let menu = try app("C", ["LSUIElement": true]), drive = try app("D", ["LSBackgroundOnly": true, "CFBundleIconFile": "x"]), plain = try app("E", [:])
        #expect(Target.sorted([helper, text, plain, drive, menu]).map(\.name) == ["C", "D", "E", "A", "B"])
    }
}
