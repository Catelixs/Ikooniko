import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

/// What Ikooniko reads from the settings of Velieko, the wallpaper app of the family. It never writes there.
struct Velieko: Decodable {
    static let bundleID = "io.github.catelixs.velieko"

    struct Item: Decodable { let id: String, path: String; let trimStart: Double? }

    var mode, selectedVideoID, templateID, target: String?
    var perDisplay: Bool?
    var screenAssignments: [String: String]?
    var playlist: [Item]?

    /// Its settings while it is running.
    static func current() -> (settings: Velieko, resources: URL)? {
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first, let bundle = app.bundleURL else { return nil }
        let file = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Velieko/settings.json")
        guard let data = try? Data(contentsOf: file), let settings = try? JSONDecoder().decode(Velieko.self, from: data) else { return nil }
        return (settings, bundle.appendingPathComponent("Contents/Resources"))
    }

    /// What it shows on a screen, by the same rules as in Velieko. Nil when it shows nothing there.
    func source(for key: String, resources: URL) -> Backdrop.Source? {
        guard target == "desktop" || target == "both" else { return nil }
        var own = perDisplay == true ? screenAssignments?[key] : nil
        if own == "off" { return nil }
        if own == "animated" { own = "template:\(templateID ?? "")" }
        if let given = own, !given.hasPrefix("template:"), playlist?.contains(where: { $0.id == given }) != true { own = nil }
        let choice = own ?? (mode == "video" ? selectedVideoID : nil) ?? "template:\(templateID ?? "")"
        if let item = playlist?.first(where: { $0.id == choice }) {
            let url = URL(fileURLWithPath: item.path), type = UTType(filenameExtension: url.pathExtension)
            return type?.conforms(to: .image) == true ? .picture(url) : .video(url, item.trimStart ?? 0)
        }
        switch choice.replacingOccurrences(of: "template:", with: "") {
        case "foto-forest": return .picture(resources.appendingPathComponent("FreeImages/photo-forest.jpg"))
        case "mountain-day": return .colours(["#3B5B9A", "#C79FA8", "#F2B989", "#2A2F4A"])
        case "space": return .colours(["#04030F", "#140A34", "#3A1050"])
        case let id: return .video(resources.appendingPathComponent("LiveVideos/\(id).mp4"), 0)
        }
    }
}

/// The wallpaper that is on the desktop now, also when it comes from Velieko: for the look of the window, and for
/// styles that go with it.
final class Backdrop: ObservableObject {
    static let shared = Backdrop()

    enum Source: Equatable { case picture(URL), video(URL, Double), colours([String]) }

    @Published private(set) var mood: WallpaperMood?
    /// Styles in the colours of the wallpaper; empty until they are known.
    @Published private(set) var looks: [Look] = []
    @Published private(set) var packs: [Pack] = []
    private(set) var palette: Palette?
    /// To choose from when there is more than one.
    @Published private(set) var screens: [Screen] = []
    struct Screen: Equatable { let id, name: String }
    /// The wallpaper is in a folder that macOS asks about first.
    @Published private(set) var needsQuestion = false
    /// Someone does not want to hear about this wallpaper again.
    @Published var isQuiet = false { didSet { if isQuiet { UserDefaults.standard.set(palette?.key, forKey: Self.quietKey) } } }
    private static let quietKey = "quietWallpaper"
    /// Someone wants a match, so then that question is fine.
    private var mayAsk = false
    private var known: Source?

    #if DEBUG
    /// For tests: as if this wallpaper is on the desktop.
    func pretend(_ image: CGImage) { palette = Palette(of: image); looks = palette.map { Self.looks($0) } ?? [] }
    #endif

    func ask() { mayAsk = true; refresh() }

    /// Costs nothing when the wallpaper is still the same.
    func refresh() {
        let list = Self.listed(NSScreen.screens.map { (Self.key($0), $0.localizedName) })
        if screens != list { screens = list }
        let found = Self.source(), isClosed = !mayAsk && found.map(Self.asksPermission) == true
        if needsQuestion != isClosed { needsQuestion = isClosed }
        guard let source = found, !isClosed else { (known, palette) = (nil, nil); if mood != nil || !looks.isEmpty { (mood, looks, packs) = (nil, [], []) }; return }
        guard source != known else { return }
        known = source
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let image = autoreleasepool { Self.image(source) }, mood = image.flatMap(WallpaperMood.init), palette = image.flatMap(Palette.init(of:)), looks = palette.map { Self.looks($0) } ?? []
            DispatchQueue.main.async {
                guard let self, self.known == source else { return }
                // Not readable now, maybe later.
                if image == nil { self.known = nil }
                self.palette = palette
                let isQuiet = palette != nil && !AppInfo.isTest && UserDefaults.standard.string(forKey: Self.quietKey) == palette?.key
                if self.isQuiet != isQuiet { self.isQuiet = isQuiet }
                (self.mood, self.looks, self.packs) = (mood, looks, looks.map(\.pack))
            }
        }
    }

    private static func source() -> Source? {
        // Tests and pictures for the website never use someone's own wallpaper.
        #if DEBUG
        if AppInfo.isTest { return ProcessInfo.processInfo.environment["IKOONIKO_WALLPAPER"].map { .picture(URL(fileURLWithPath: $0)) } }
        #endif
        let all = NSScreen.screens, wanted = AppSettings.shared.values.screen
        // One that is not connected now: the first one, until it is back.
        guard let screen = all.first(where: { !wanted.isEmpty && key($0) == wanted }) ?? all.first else { return nil }
        return Velieko.current().flatMap { $0.settings.source(for: key(screen), resources: $0.resources) } ?? NSWorkspace.shared.desktopImageURL(for: screen).map(Source.picture)
    }

    /// macOS asks before an app may read these folders. Only the look of the window is not worth that question.
    private static func asksPermission(_ source: Source) -> Bool {
        switch source {
        case .picture(let url), .video(let url, _): return ["Desktop", "Documents", "Downloads"].contains { url.path.hasPrefix(NSHomeDirectory() + "/\($0)/") }
        case .colours: return false
        }
    }

    /// Two screens of the same kind have the same name.
    static func listed(_ screens: [(id: String, name: String)]) -> [Screen] {
        screens.enumerated().map { index, screen in
            let same = screens.filter { $0.name == screen.name }.count
            return Screen(id: screen.id, name: same > 1 ? "\(screen.name) (\(screens[...index].filter { $0.name == screen.name }.count))" : screen.name)
        }
    }

    private static func key(_ screen: NSScreen) -> String {
        guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber, let id = CGDisplayCreateUUIDFromDisplayID(number.uint32Value)?.takeRetainedValue() else { return "" }
        return CFUUIDCreateString(nil, id) as String
    }

    static func image(_ source: Source) -> CGImage? {
        switch source {
        case .picture(let url): return Images.small(url, 480)
        case .video(let url, let start):
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 480, height: 480)
            // Many videos fade in from black, so look a little further first.
            return [start + 1, 0].lazy.compactMap { try? generator.copyCGImage(at: CMTime(seconds: $0, preferredTimescale: 600), actualTime: nil) }.first
        case .colours(let colours):
            return Bitmap.draw(96, 60) { NSGradient(colors: colours.reversed().map { NSColor(hex: $0) })?.draw(in: $0, angle: 90) }
        }
    }

    // MARK: Styles

    /// Hue and saturation, 0 to 1.
    struct Tone: Equatable { var hue: Double, strength: Double }

    /// The colours that stand out most.
    struct Palette: Equatable {
        /// At most four, the strongest first.
        private(set) var tones: [Tone] = []
        /// For when there is only one.
        private(set) var second = Tone(hue: 0.6, strength: 0.1)
        private(set) var isGrey = false
        private(set) var isDark = false
        var first: Tone { tones[0] }
        var key: String { tones.map { String(format: "%.2f", $0.hue) }.joined(separator: " ") }

        /// Around the circle, so at most a half.
        static func distance(_ a: Double, _ b: Double) -> Double { min(abs(a - b), 1 - abs(a - b)) }

        init?(of image: CGImage) {
            let width = 96, height = 60
            guard let context = Bitmap.context(width, height) else { return nil }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            guard let data = context.data?.bindMemory(to: UInt8.self, capacity: width * height * 4) else { return nil }
            var light = 0.0
            var groups = [(weight: Double, r: Double, g: Double, b: Double)](repeating: (0, 0, 0, 0), count: 12)
            for index in 0..<width * height {
                let r = Double(data[index * 4]) / 255, g = Double(data[index * 4 + 1]) / 255, b = Double(data[index * 4 + 2]) / 255
                light += 0.2126 * r + 0.7152 * g + 0.0722 * b
                let spread = max(r, g, b) - min(r, g, b)
                // Dark colours count too: a dark forest is green.
                guard spread > 0.035, spread / max(r, g, b) > 0.22 else { continue }
                let hue = NSColor(srgbRed: r, green: g, blue: b, alpha: 1).hueComponent, weight = pow(spread, 1.2), group = min(11, Int(hue * 12))
                groups[group].weight += weight; groups[group].r += r * weight; groups[group].g += g * weight; groups[group].b += b * weight
            }
            isDark = light / Double(width * height) < 0.42
            func colour(_ index: Int) -> Tone {
                let group = groups[index], mean = NSColor(srgbRed: group.r / group.weight, green: group.g / group.weight, blue: group.b / group.weight, alpha: 1)
                return Tone(hue: mean.hueComponent, strength: min(max(mean.saturationComponent, 0.45), 0.8))
            }
            guard let best = groups.indices.max(by: { groups[$0].weight < groups[$1].weight }), groups[best].weight > Double(width * height) * 0.0015 else {
                // A grey wallpaper gets grey icons.
                (tones, isGrey) = ([Tone(hue: 0.6, strength: 0.06)], true)
                return
            }
            func apart(_ a: Int, _ b: Int) -> Int { min(abs(a - b), 12 - abs(a - b)) }
            var chosen = [best]
            for index in groups.indices.sorted(by: { groups[$0].weight > groups[$1].weight }) where chosen.count < 4 && groups[index].weight > groups[best].weight * 0.08 && chosen.allSatisfy({ apart($0, index) > 1 }) { chosen.append(index) }
            tones = chosen.map(colour)
            second = tones.count > 1 ? tones[1] : Tone(hue: (first.hue + 0.08).truncatingRemainder(dividingBy: 1), strength: first.strength)
        }
    }

    static let ids = ["soft", "two", "flow", "blend", "light", "dark"].map { "wallpaper-" + $0 }
    static let names = ["Soft", "Two-tone", "Flowing", "All colours", "Light tile", "Dark tile"]

    /// `tone`: which colour of the wallpaper comes first.
    static func looks(_ palette: Palette, tone: Int = 0) -> [Look] {
        let tones = palette.tones, a = tones[tone % tones.count], b = tones.count > 1 ? tones[(tone + 1) % tones.count] : palette.second
        func hex(_ colour: Tone, _ strength: Double, _ light: Double) -> String { NSColor(colorSpace: .sRGB, hue: colour.hue, saturation: min(1, colour.strength * strength), brightness: light, alpha: 1).hex }
        // Opposite colours turn grey halfway, so those get a neighbour of the first one.
        let near = Palette.distance(a.hue, b.hue) < 0.22 ? b : Tone(hue: (a.hue + (a.hue < 0.2 ? 0.93 : 0.09)).truncatingRemainder(dividingBy: 1), strength: a.strength)
        // Bright tiles would scream on a dark wallpaper.
        let k = palette.isDark ? 0.68 : 1
        let designs: [(app: Design, folder: Design)] = [
            // Its own colours, with a layer of the wallpaper over them.
            (Looks.two(hex(a, 1.1, 0.24), hex(a, 0.16, 1)) { $0.strength = 0.5 }, Looks.folder(hex(a, 0.8, 0.9))),
            (Looks.two(hex(a, 1.1, 0.22), hex(b, 0.28, 1)), Looks.folder(hex(a, 1, 0.86))),
            (Looks.tile(hex(a, 1, 0.95 * k), hex(near, 1, 0.82 * k)), Looks.folder(hex(a, 1, 0.95 * k), hex(near, 1, 0.8 * k))),
            (Looks.tile(hex(a, 0.9, 0.98 * k), hex(b, 1, 0.8 * k)) { $0.colour3 = hex(near, 0.8, 0.98 * k); $0.angle = 35 },
             { var folder = Looks.folder(hex(a, 0.9, 0.98 * k), hex(b, 1, 0.85 * k)); folder.colour3 = hex(near, 0.8, 0.98 * k); folder.angle = 35; return folder }()),
            (Looks.tile(hex(a, 0.12, 1), hex(b, 0.4, 0.97)), Looks.folder(hex(a, 0.4, 0.98))),
            (Looks.tile(hex(a, 0.95, 0.34), hex(near, 1, 0.16)), Looks.folder(hex(a, 0.95, 0.46)))
        ]
        return designs.enumerated().map { index, design in
            var (app, folder) = design
            (app.match, folder.match) = (ids[index], ids[index])
            return Look(id: ids[index], name: names[index], app: app, folder: folder)
        }
    }

    // MARK: Match

    /// The ideas for one app or folder, the best first. An app gets the colour of the wallpaper that is nearest to its own, so you
    /// still recognise it and not everything is the same.
    static func ideas(_ palette: Palette, own hue: Double?, isFolder: Bool) -> [Design] {
        let tone = hue.flatMap { own in palette.tones.indices.min { Palette.distance(palette.tones[$0].hue, own) < Palette.distance(palette.tones[$1].hue, own) } } ?? 0
        let looks = looks(palette, tone: tone), order = palette.isDark ? ["soft", "dark", "blend", "two", "flow", "light"] : ["soft", "light", "blend", "flow", "two", "dark"]
        return order.compactMap { id in looks.first { $0.id == "wallpaper-" + id }?.design(isFolder: isFolder) }
    }

    private static var hues: [String: Double?] = [:]
    static func hue(of target: Target) -> Double? {
        guard !target.isFolder else { return nil }
        if let known = hues[target.path] { return known }
        let palette = Originals.image(target, 256).flatMap(Palette.init(of:)), hue = palette.flatMap { $0.isGrey ? nil : $0.first.hue }
        hues[target.path] = .some(hue)
        return hue
    }

    func ideas(for target: Target) -> [Design] { palette.map { Self.ideas($0, own: Self.hue(of: target), isFolder: target.isFolder) } ?? [] }

    /// Colours from a wallpaper that is not there any more.
    func isOutdated(_ design: Design, isFolder: Bool) -> Bool {
        guard let palette, let index = Self.ids.firstIndex(of: design.match) else { return false }
        return !palette.tones.indices.contains { Self.looks(palette, tone: $0)[index].design(isFolder: isFolder).hasColours(of: design) }
    }
}

/// Which screen counts for the wallpaper. Only there with more than one.
struct ScreenMenu: View {
    @ObservedObject private var backdrop = Backdrop.shared
    @ObservedObject private var settings = AppSettings.shared

    var body: some View {
        if backdrop.screens.count > 1 {
            let now = backdrop.screens.contains { $0.id == settings.values.screen } ? settings.values.screen : backdrop.screens[0].id
            Picker(L("Screen"), selection: Binding(get: { now }, set: { new in settings.change { $0.screen = new }; backdrop.refresh() })) {
                ForEach(backdrop.screens, id: \.id) { Text($0.name).tag($0.id) }
            }
            .labelsHidden().controlSize(.small).fixedSize().frame(maxWidth: 170, alignment: .trailing).clipped()
            .help(L("Each screen can have its own wallpaper. Choose which one counts."))
        }
    }
}
