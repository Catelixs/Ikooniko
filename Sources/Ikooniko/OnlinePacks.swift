import AppKit

/// Whole icon packs that others made and give away, fetched only when someone asks for one. It comes in one piece, so
/// nobody can see which apps are on this Mac; looking for the right icons happens here.
final class OnlinePacks: ObservableObject {
    struct Source: Identifiable {
        let id, name, author, repository, commit, about: String
        let megabytes: Int
        /// Where the icons are: apps first, then folders.
        let apps, folders: [String]
        var license: String { "GPL-3.0" }
        var page: URL { URL(string: "https://github.com/\(repository)")! }
        /// One exact version, so what was looked at is what arrives.
        var download: URL { URL(string: "https://codeload.github.com/\(repository)/tar.gz/\(commit)")! }
    }

    static let prefix = "online."
    static let all: [Source] = [
        Source(id: "online.whitesur", name: "WhiteSur", author: "vinceliuice", repository: "vinceliuice/WhiteSur-icon-theme", commit: "73d8040da51a9ed74e47c7366e7e9ff437601a5c", about: "Rounded tiles with depth, close to macOS itself.", megabytes: 8,
               apps: ["src/apps/scalable", "links/apps/scalable"], folders: ["src/places/scalable", "links/places/scalable"]),
        Source(id: "online.colloid", name: "Colloid", author: "vinceliuice", repository: "vinceliuice/Colloid-icon-theme", commit: "ceac6608ecd0e40025cbc2ebbd32bf0e0f4ebc6a", about: "Rounded tiles in flat, clear colours.", megabytes: 6,
               apps: ["src/apps/scalable", "links/apps/scalable"], folders: ["src/places/scalable", "links/places/scalable"]),
        Source(id: "online.numix", name: "Numix Circle", author: "Numix Project", repository: "numixproject/numix-icon-theme-circle", commit: "6d4a4aad60994e688ab9dc8f021cb4ec86e9e532", about: "Everything round. Also has the apps of Adobe.", megabytes: 3,
               apps: ["Numix-Circle/48/apps"], folders: []),
        Source(id: "online.papirus", name: "Papirus", author: "Papirus Development Team", repository: "PapirusDevelopmentTeam/papirus-icon-theme", commit: "e37bfc3183379430e26bf46769c7e8cd715a8c10", about: "Flat and colourful, each in its own shape. Has the most apps.", megabytes: 33,
               apps: ["Papirus/64x64/apps"], folders: ["Papirus/64x64/places"])
    ]

    static let shared = OnlinePacks()
    @Published private(set) var busy: String?
    /// How much of it is here, 0 to 1. Nil: unpacking.
    @Published private(set) var part: Double?
    private var work: Task<Void, Never>?

    enum Problem: Error { case contents }

    // MARK: Getting one

    @MainActor func get(_ source: Source) {
        guard busy == nil, NuvikoOnline.shared.isOnline else { return }
        (busy, part) = (source.id, 0)
        work = Task { @MainActor in
            defer { (busy, part, work) = (nil, nil, nil) }
            do {
                let file = try await fetch(source)
                defer { try? FileManager.default.removeItem(at: file) }
                part = nil
                try await install(source, from: file)
            } catch {
                // Stopped after unpacking: nothing is left behind that nobody sees.
                // Except for one that was removed just now: undo can still bring that back.
                let library = Library.shared, isRemoved = library.removed.contains { if case .pack(let pack) = $0.item { return pack.id == source.id } else { return false } }
                if !library.packs.contains(where: { $0.id == source.id }), !isRemoved { Self.remove(source.id) }
                guard !Task.isCancelled else { return }
                Log.add(.error, L("%@ could not be fetched", source.name), String(describing: error))
                Library.shared.message = L("%@ could not be fetched. Try again later.", source.name)
            }
        }
    }

    func cancel() { work?.cancel() }

    @MainActor private func fetch(_ source: Source) async throws -> URL {
        let total = Double(source.megabytes) * 1_000_000
        var request = URLRequest(url: source.download, timeoutInterval: 60)
        request.setValue("Ikooniko", forHTTPHeaderField: "User-Agent")
        // GitHub does not say how large it is, so the size of when it was added here is the measure.
        let file = try await Download.file(request, most: 150_000_000) { OnlinePacks.shared.part = min(0.98, Double($0) / total) }
        let mine = FileManager.default.temporaryDirectory.appendingPathComponent("Ikooniko-Download-\(UUID().uuidString).tgz")
        try FileManager.default.moveItem(at: file, to: mine)
        return mine
    }

    /// Unpacks it and makes a theme of it for this Mac.
    @MainActor func install(_ source: Source, from file: URL) async throws {
        try await Task.detached(priority: .userInitiated) { try Self.unpack(file, source) }.value
        try Task.checkCancellation()
        let pack = try await Self.pack(source, for: Studio.shared.targets)
        try Task.checkCancellation()
        Library.shared.addPack(pack)
        Studio.shared.packID = pack.id
    }

    /// Only names from the list above: one out of a file of someone else could point to another folder.
    static func isKnown(_ id: String) -> Bool { all.contains { $0.id == id } }
    static func remove(_ id: String) { if isKnown(id) { try? FileManager.default.removeItem(at: folder(id)) } }

    /// At the start: the files of packs that were removed. Until then undo could bring them back.
    static func clean(keeping used: Set<String>) { for source in all where !used.contains(source.id) { remove(source.id) } }

    // MARK: On this Mac

    struct Index: Codable { var apps: [String: String] = [:], folders: [String: String] = [:] }

    static func folder(_ id: String) -> URL { AppInfo.support.appendingPathComponent("Online", isDirectory: true).appendingPathComponent(id, isDirectory: true) }
    static func index(_ id: String) -> Index? { !isKnown(id) ? nil : (try? Data(contentsOf: folder(id).appendingPathComponent("index.json"))).flatMap { try? JSONDecoder().decode(Index.self, from: $0) } }

    /// Lower case, only letters and digits.
    static func plain(_ name: String) -> String { String(name.lowercased().unicodeScalars.filter { ("a"..."z").contains($0) || ("0"..."9").contains($0) }) }

    /// Pictures that stand for a kind of app. As the icon of one certain app they would be the wrong logo; a matching version is better.
    private static let general: Set<String> = ["java", "electron", "applicationdefaulticon", "applicationxexecutable", "documentviewer", "evince", "okular", "webbrowser", "internetwebbrowser", "internetmail",
                                               "texteditor", "accessoriestexteditor", "terminal", "utilitiesterminal", "softwarestore", "systemsoftwareinstall", "wine", "applicationsgames"]

    /// Only the pictures of apps and folders come out of it, with names of our own. Links in it are read as a second name, never followed.
    static func unpack(_ file: URL, _ source: Source) throws {
        let files = FileManager.default, new = files.temporaryDirectory.appendingPathComponent("Ikooniko-Online-\(UUID().uuidString)", isDirectory: true)
        try files.createDirectory(at: new, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: new) }
        // For apps and for folders: name → our file, and name → other name.
        var places: [[String: String]] = [[:], [:]], links: [[String: String]] = [[:], [:]], count = 0
        func title(_ name: Substring) -> String? { name.hasSuffix(".svg") && !name.hasPrefix(".") && name.utf8.count < 200 ? String(name.dropLast(4)) : nil }
        try Tar.read(file) { path, link in
            // pack-version/place/name.svg
            guard let first = path.firstIndex(of: "/"), let last = path.lastIndex(of: "/"), first < last else { return nil }
            let place = path[path.index(after: first)..<last]
            guard let kind = [source.apps, source.folders].firstIndex(where: { $0.contains { $0 == place } }), let name = title(path[path.index(after: last)...]) else { return nil }
            if let link {
                if let other = link.split(separator: "/").last.flatMap(title), links[kind][name] == nil { links[kind][name] = other }
                return nil
            }
            guard count < 40_000, places[kind][name] == nil else { return nil }
            count += 1
            places[kind][name] = "\(count).svg"
            return new.appendingPathComponent("\(count).svg")
        }
        func names(_ kind: Int) -> [String: String] {
            var names: [String: String] = [:]
            // The real ones first: a second name never takes the place of a first one.
            for name in places[kind].keys.sorted() where names[plain(name)] == nil { names[plain(name)] = places[kind][name] }
            for name in links[kind].keys.sorted() where names[plain(name)] == nil {
                var end = name
                for _ in 0..<8 { if places[kind][end] == nil, let next = links[kind][end] { end = next } }
                if !general.contains(plain(end)) { names[plain(name)] = places[kind][end] }
            }
            return names
        }
        let index = Index(apps: names(0), folders: names(1))
        guard index.apps.count > 50 else { throw Problem.contents }
        try JSONEncoder().encode(index).write(to: new.appendingPathComponent("index.json"))
        let place = folder(source.id)
        try files.createDirectory(at: place.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? files.removeItem(at: place)
        try files.moveItem(at: new, to: place)
    }

    /// Reads a .tgz in one go. The files in it never choose where they go: whoever reads says so for each one.
    enum Tar {
        static func read(_ file: URL, _ wants: (_ path: String, _ link: String?) -> URL?) throws {
            let process = Process(), pipe = Pipe()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/gunzip")
            process.arguments = ["-c"]
            process.standardInput = try FileHandle(forReadingFrom: file)
            process.standardOutput = pipe
            process.standardError = FileHandle.nullDevice
            try process.run()
            defer { if process.isRunning { process.terminate() }; process.waitUntilExit() }
            let output = pipe.fileHandleForReading
            var buffer = Data(), total = 0
            /// Nil at the end.
            func take(_ size: Int) throws -> Data? {
                while buffer.count < size {
                    guard let more = try output.read(upToCount: 1 << 20), !more.isEmpty else { return nil }
                    total += more.count
                    guard total < 1_500_000_000 else { throw Problem.contents }
                    buffer.append(more)
                }
                let part = Data(buffer.prefix(size))
                buffer = buffer.dropFirst(size)
                return part
            }
            func skip(_ size: Int) throws {
                var left = size
                while left > 0 { let step = min(left, 1 << 20); guard try take(step) != nil else { throw Problem.contents }; left -= step }
            }
            func text(_ data: Data) -> String { String(decoding: data.prefix { $0 != 0 }, as: UTF8.self) }
            var long: [String: String] = [:]
            while let head = try autoreleasepool(invoking: { try take(512) }) {
                if head.allSatisfy({ $0 == 0 }) { return }
                func field(_ from: Int, _ length: Int) -> Data { head.subdata(in: from..<(from + length)) }
                guard text(field(257, 5)) == "ustar", let size = Int(text(field(124, 12)).trimmingCharacters(in: .whitespaces), radix: 8), (0..<500_000_000).contains(size) else { throw Problem.contents }
                let rest = (512 - size % 512) % 512, kind = head[156], prefix = text(field(345, 155)), short = text(field(0, 100))
                // Longer names come in a block of their own, right before.
                if kind == UInt8(ascii: "x"), size < 100_000 {
                    guard let data = try take(size) else { throw Problem.contents }
                    try skip(rest)
                    for line in String(decoding: data, as: UTF8.self).split(separator: "\n") {
                        guard let space = line.firstIndex(of: " "), let equals = line[space...].firstIndex(of: "=") else { continue }
                        long[String(line[line.index(after: space)..<equals])] = String(line[line.index(after: equals)...])
                    }
                    continue
                }
                let path = long["path"] ?? (prefix.isEmpty ? short : prefix + "/" + short), link = long["linkpath"] ?? text(field(157, 100))
                long = [:]
                if kind == UInt8(ascii: "2") { _ = wants(path, link); try skip(size + rest); continue }
                // A small drawing; anything else does not belong here.
                guard kind == UInt8(ascii: "0") || kind == 0, (1..<2_000_000).contains(size), let place = wants(path, nil) else { try skip(size + rest); continue }
                guard let data = try take(size) else { throw Problem.contents }
                try data.write(to: place)
                try skip(rest)
            }
            throw Problem.contents
        }
    }

    // MARK: Which icon is for which app

    /// Names these packs use for apps that are called something else on a Mac.
    private static let others: [String: [String]] = [
        "com.operasoftware.operagx": ["operagx", "opera"], "com.obsproject.obs-studio": ["obs", "obsstudio"], "com.github.githubclient": ["githubdesktop"],
        "com.microsoft.vscode": ["visualstudiocode", "vscode"], "com.microsoft.onedrive": ["msonedrive", "onedrive"], "com.microsoft.teams2": ["teams", "teamsforlinux"],
        "com.adobe.acrobat.pro": ["adobereader", "acroread"], "com.adobe.reader": ["adobereader", "acroread"], "com.adobe.lightroomcc": ["adobelightroom"],
        "com.google.chrome": ["googlechrome"], "com.brave.browser": ["bravebrowser", "brave"], "com.tinyspeck.slackmacgap": ["slack"], "us.zoom.xos": ["zoom"],
        "com.blackmagic-design.davinciresolve": ["davinciresolve"], "com.epicgames.epicgameslauncher": ["epicgames", "epicgameslauncher"], "org.libreoffice.script": ["libreofficestartcenter", "libreofficemain"],
        "org.whispersystems.signal-desktop": ["signaldesktop", "signal"], "ru.keepcoder.telegram": ["telegram"], "net.whatsapp.whatsapp": ["whatsapp"], "com.jetbrains.intellij": ["intellijidea", "intellij"],
        "com.sublimetext.4": ["sublimetext"], "org.virtualbox.app.virtualbox": ["virtualbox"], "com.valvesoftware.steam": ["steam"], "com.1password.1password": ["1password"]
    ]

    /// What an app may be called in a pack, the surest first.
    static func names(_ name: String, _ bundleID: String?) -> [String] {
        let id = bundleID?.lowercased() ?? "", clean = name.lowercased().replacing(#/\s*\(.*\)|\s+(20\d\d|cc|dc)\b/#, with: "")
        var all = (others[id] ?? []) + [plain(id), plain(clean)]
        if clean.hasPrefix("microsoft ") { all.append("ms" + plain(String(clean.dropFirst(10)))) }
        if clean.hasPrefix("adobe "), clean.hasSuffix("s") { all.append(String(plain(clean).dropLast())) }
        return all.filter { $0.count > 2 }
    }

    private static let folderNames = ["Desktop": "userdesktop", "Documents": "folderdocuments", "Downloads": "folderdownload", "Movies": "foldervideos", "Music": "foldermusic", "Pictures": "folderpictures"]

    /// The icons in a pack for these apps and folders. `known`: those that are there already.
    static func entries(_ id: String, _ index: Index, for targets: [Target]) async -> [Pack.Entry] {
        let root = folder(id)
        let jobs = targets.compactMap { target -> (Target, URL)? in
            let file = target.isFolder ? folderNames[target.url.lastPathComponent].flatMap { index.folders[$0] } : names(target.name, target.bundleID).lazy.compactMap { index.apps[$0] }.first
            return target.isProtected ? nil : file.map { (target, root.appendingPathComponent($0)) }
        }
        return await withTaskGroup(of: [(Int, Pack.Entry)].self) { group in
            for worker in 0..<4 {
                group.addTask(priority: .userInitiated) {
                    stride(from: worker, to: jobs.count, by: 4).compactMap { place in
                        let (target, file) = jobs[place]
                        guard let image = autoreleasepool(invoking: { Images.add(file) }) else { return nil }
                        let design = Design { $0.use(image: image.name, isCutOut: image.isCutOut) }
                        return (place, target.isFolder ? .init(folder: target.url.lastPathComponent, design: design) : .init(bundleID: target.bundleID, appName: target.name, design: design))
                    }
                }
            }
            var all: [(Int, Pack.Entry)] = []
            for await some in group { all += some }
            return all.sorted { $0.0 < $1.0 }.map(\.1)
        }
    }

    static func pack(_ source: Source, for targets: [Target]) async throws -> Pack {
        guard let index = index(source.id) else { throw Problem.contents }
        let icons = await entries(source.id, index, for: targets)
        var folders: Design?
        if let file = index.folders["folder"], let image = Images.add(folder(source.id).appendingPathComponent(file)) {
            var design = Design()
            design.use(image: image.name, isCutOut: image.isCutOut)
            folders = design
        }
        return Pack(id: source.id, name: source.name, author: source.author, license: source.license, about: L(source.about), folders: folders, icons: icons)
    }

    /// Apps that came later may be in it too.
    static func completed(_ pack: Pack, for targets: [Target]) async -> Pack {
        let new = targets.filter { target in !target.isFolder && !pack.icons.contains { $0.fits(target) } }
        guard pack.id.hasPrefix(prefix), !new.isEmpty, let index = index(pack.id) else { return pack }
        let more = await entries(pack.id, index, for: new)
        guard !more.isEmpty else { return pack }
        var pack = pack
        pack.icons += more
        return pack
    }
}

/// What a pack looks like, to make icons that go with it for the apps it does not know.
struct Fitting: Equatable {
    var shape = Design.Shape.squircle
    var corner = Design().corner
    /// Most pictures are on white.
    var isWhite = false

    /// Measured from the icons in it, so it works for every pack, also one that someone made.
    static func of(_ pack: Pack) -> Fitting {
        var fitting = Fitting(), shapes: [Design.Shape: Int] = [:], white = 0, tiles = 0
        for design in pack.icons.filter({ $0.folder == nil }).prefix(60).map(\.design) where design.base == .tile {
            let isFree = design.shape == .free
            if !isFree {
                shapes[design.shape, default: 0] += 1
                fitting.corner = design.corner
                if design.fill != .none {
                    tiles += 1
                    if NSColor(hex: design.colour).isWhitish { white += 1 }
                    continue
                }
            }
            // Without a background of its own the picture is the background, also when Ikooniko gives it its shape.
            guard design.content == .image, let url = Images.url(design.image), let image = Images.small(url, 100), let sample = Sample(image), sample.isTile else { continue }
            if isFree { shapes[sample.isRound ? .circle : .squircle, default: 0] += 1 }
            tiles += 1
            if sample.edge.isWhitish { white += 1 }
        }
        // Ties always go the same way.
        if let most = shapes.max(by: { ($0.value, $1.key.rawValue) < ($1.value, $0.key.rawValue) }) { fitting.shape = most.key }
        fitting.isWhite = tiles > 0 && Double(white) / Double(tiles) > 0.4
        return fitting
    }

    /// The icon of the app itself, dressed like the others.
    func design(for target: Target) -> Design {
        let sample = Originals.image(target, 256).flatMap { $0.cropping(to: CGRect(x: 25, y: 25, width: 206, height: 206)) }.flatMap(Sample.init)
        var design = Design()
        (design.shape, design.corner, design.fill) = (shape, corner, .solid)
        if let sample, sample.isTile, shape == .circle || !sample.isRound {
            // It has a background already: that one gets the new shape.
            design.colour = sample.edge.hex
            return design
        }
        design.size = shape == .circle ? 0.64 : 0.74
        design.shadow = 0.2
        if isWhite { design.fill = .gradient; (design.colour, design.colour2) = ("#FFFFFF", "#E9E9EC") } else {
            design.colour = Backdrop.hue(of: target).map { NSColor(colorSpace: .sRGB, hue: $0, saturation: 0.5, brightness: 0.42, alpha: 1).hex } ?? "#4A505C"
        }
        return design
    }

    /// A few points of a picture say enough about its shape.
    private struct Sample {
        var isTile = false, isRound = false, edge = NSColor.gray

        init?(_ image: CGImage) {
            let side = 100
            guard abs(Double(image.width) / Double(image.height) - 1) < 0.12, let context = Bitmap.context(side, side) else { return nil }
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            guard let data = context.data?.bindMemory(to: UInt8.self, capacity: side * side * 4) else { return nil }
            func at(_ x: Int, _ y: Int) -> Int { (y * side + x) * 4 }
            func isThere(_ x: Int, _ y: Int) -> Bool { data[at(x, y) + 3] > 150 }
            func corners(_ inset: Int) -> Int { [(inset, inset), (99 - inset, inset), (inset, 99 - inset), (99 - inset, 99 - inset)].filter { isThere($0.0, $0.1) }.count }
            let sides = [(50, 5), (50, 94), (5, 50), (94, 50)].filter { isThere($0.0, $0.1) }.count
            isTile = sides == 4 && corners(18) == 4
            isRound = corners(10) < 2
            let points = [(50, 7), (50, 92), (7, 50), (92, 50)].map { at($0.0, $0.1) }
            func mean(_ part: Int) -> CGFloat { points.reduce(0) { $0 + CGFloat(data[$1 + part]) } / CGFloat(points.count) / 255 }
            edge = NSColor(srgbRed: mean(0), green: mean(1), blue: mean(2), alpha: 1)
        }
    }
}

private extension NSColor {
    var isWhitish: Bool { let c = usingColorSpace(.sRGB) ?? .black; return luminance > 0.82 && c.saturationComponent < 0.12 }
}

/// What happens to apps that a pack has no icon for.
enum Filling: String, Codable, CaseIterable {
    case ask, match, leave
    var title: String {
        switch self {
        case .ask: return L("Ask every time")
        case .match: return L("Make a matching version")
        case .leave: return L("Leave them as they are")
        }
    }
}

extension Studio {
    /// A pack that waits for the answer about the apps it does not know.
    struct Question: Identifiable { let pack: Pack; let missing: [Target]; let fitting: Fitting; let appliesNow: Bool; var id: String { pack.id } }

    /// Apps this pack says nothing about. A pack for folders only is not about apps at all.
    func missing(in pack: Pack) -> [Target] {
        guard pack.apps == nil, pack.icons.contains(where: { $0.folder == nil }) else { return [] }
        return apps.filter { !$0.isProtected && pack.design(for: $0) == nil }
    }

    /// Try it first, or Apply right away.
    func start(_ pack: Pack, appliesNow: Bool) {
        guard !isStarting, !appliesNow || !isBusy else { return }
        isStarting = true
        Task { @MainActor in
            defer { isStarting = false }
            let full = await OnlinePacks.completed(pack, for: apps)
            if full != pack { library.replacePack(full) }
            let missing = missing(in: full)
            switch AppSettings.shared.values.fills {
            case .ask where !missing.isEmpty:
                // It looks at many pictures, so once and not while the window draws.
                let fitting = await Task.detached(priority: .userInitiated) { Fitting.of(full) }.value
                // The question belongs to that page; it can also come from the menu bar, or someone went on meanwhile.
                (tab, packID) = (.themes, full.id)
                question = Question(pack: full, missing: missing, fitting: fitting, appliesNow: appliesNow)
            case .match: use(full, fills: true, appliesNow: appliesNow)
            case .ask, .leave: use(full, fills: false, appliesNow: appliesNow)
            }
        }
    }

    func use(_ pack: Pack, fills: Bool, appliesNow: Bool) {
        let missing = fills ? missing(in: pack) : [], fitting = fills ? Fitting.of(pack) : Fitting()
        tryOut(pack, more: missing.map { ($0, fitting.design(for: $0)) })
        if appliesNow { apply(matches(pack) + missing) }
    }
}
