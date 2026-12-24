import AppKit

/// A complete look for a Mac: icons for certain apps and folders, and a style for all the others.
struct Pack: Codable, Equatable, Identifiable {
    static let format = 1

    struct Entry: Codable, Equatable {
        var bundleID: String?
        var appName: String?
        /// One of `Target.known`, or the name of any other folder.
        var folder: String?
        var design: Design

        init(bundleID: String? = nil, appName: String? = nil, folder: String? = nil, design: Design) {
            (self.bundleID, self.appName, self.folder, self.design) = (bundleID, appName, folder, design)
        }

        private enum CodingKeys: String, CodingKey { case bundleID, appName, folder, design, icon }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            bundleID = c.value(.bundleID, String?.none); appName = c.value(.appName, String?.none); folder = c.value(.folder, String?.none)
            (bundleID, appName, folder) = (bundleID.map { $0.cut(255) }, appName.map { $0.cut(255) }, folder.map { $0.cut(255) })
            design = c.value(.design, Design.standard(isFolder: false))
            // The short way for packs made by hand: just a picture.
            if let icon = c.value(.icon, String?.none) { design.content = .image; design.image = icon }
        }

        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encodeIfPresent(bundleID, forKey: .bundleID); try c.encodeIfPresent(appName, forKey: .appName); try c.encodeIfPresent(folder, forKey: .folder)
            try c.encode(design, forKey: .design)
        }

        func fits(_ target: Target) -> Bool {
            if let folder { return target.isFolder && (target.url.lastPathComponent == folder || target.name == folder) }
            guard !target.isFolder else { return false }
            if let bundleID { return target.bundleID?.lowercased() == bundleID.lowercased() }
            return appName.map { target.name.localizedCaseInsensitiveCompare($0) == .orderedSame } ?? false
        }
    }

    var format = Pack.format
    var id: String
    var name: String
    var author = ""
    var license = ""
    var about = ""
    /// For every app and folder without an icon of its own in this pack.
    var apps: Design?
    var folders: Design?
    var icons: [Entry] = []

    init(id: String = UUID().uuidString, name: String, author: String = "", license: String = "", about: String = "", apps: Design? = nil, folders: Design? = nil, icons: [Entry] = []) {
        (self.id, self.name, self.author, self.license, self.about, self.apps, self.folders, self.icons) = (id, name, author, license, about, apps, folders, icons)
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        format = try c.decode(Int.self, forKey: .format)
        id = c.value(.id, UUID().uuidString).cut(100)
        name = try c.decode(String.self, forKey: .name).cut(80)
        author = c.value(.author, "").cut(80); license = c.value(.license, "").cut(80); about = c.value(.about, "").cut(400)
        apps = c.value(.apps, Design?.none); folders = c.value(.folders, Design?.none)
        icons = c.list(.icons, Entry.self, most: 3000)
    }

    var designs: [Design] { [apps, folders].compactMap { $0 } + icons.map(\.design) }

    func design(for target: Target) -> Design? {
        if target.isProtected { return nil }
        return icons.first { $0.fits(target) }?.design ?? (target.isFolder ? folders : apps)
    }
}

/// Reads and writes `.iko` files: a zip with `pack.json` and the pictures it uses. See docs/pack-spec.md.
enum PackFile {
    static let type = "iko", manifest = "pack.json"
    static let largest = 300_000_000
    /// Of the text file in it, without the pictures.
    static let largestText = 50_000_000

    enum Problem: LocalizedError {
        case unreadable, newer, tooLarge, tool
        var errorDescription: String? {
            switch self {
            case .unreadable: return L("This is not a theme that Ikooniko can read.")
            case .newer: return L("This theme needs a newer version of Ikooniko.")
            case .tooLarge: return L("This theme is too large.")
            case .tool: return L("The theme could not be packed or unpacked.")
            }
        }
    }

    static func write(_ pack: Pack, to file: URL) throws {
        try zip(to: file) { content in try JSONEncoder.tidy.encode(try mapped(pack) { try place($0, content) }).write(to: content.appendingPathComponent(manifest)) }
    }

    /// Someone else may have made it, so nothing in it is trusted: only known values and real pictures come through.
    static func read(_ file: URL) throws -> Pack { try unzip(file, with: manifest) { try read(folder: $0) } }

    /// A copy of the picture of a design goes along, in `icons`.
    static func place(_ design: Design, _ content: URL) throws -> Design {
        // The original icon stays out of it: everyone uses the one on their own Mac.
        var moved = design
        moved.image = design.content == .image ? try place(image: design.image, content) : ""
        for index in moved.layers.indices { moved.layers[index].image = moved.layers[index].kind == .image ? try place(image: moved.layers[index].image, content) : "" }
        return moved
    }

    static func place(image name: String, _ content: URL) throws -> String {
        guard let source = Images.url(name) else { throw Problem.unreadable }
        let pictures = content.appendingPathComponent("icons", isDirectory: true), target = pictures.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: pictures, withIntermediateDirectories: true)
        if !FileManager.default.fileExists(atPath: target.path) { try FileManager.default.copyItem(at: source, to: target) }
        return "icons/" + name
    }

    /// The pictures of someone else's file: each is read once, and all together may not take longer than this.
    final class Pictures {
        let root: URL
        private var known: [String: String?] = [:], end = Date().addingTimeInterval(60)
        var isLate: Bool { Date() > end }
        init(_ root: URL) { self.root = root }

        func mine(_ name: String) -> String? {
            if let done = known[name] { return done }
            guard !isLate else { return nil }
            let new = autoreleasepool { inside(name, root).flatMap(Images.add)?.name }
            known[name] = .some(new)
            return new
        }
    }

    /// The other way around: nil when its picture is missing or wrong.
    static func bring(_ design: Design, _ pictures: Pictures) -> Design? {
        let mine = pictures.mine
        var new = design
        new.image = ""
        if design.content == .image { guard let name = mine(design.image) else { return nil }; new.image = name }
        // Without one extra picture there is still an icon.
        new.layers = design.layers.compactMap { layer in
            var layer = layer
            if layer.kind == .image { guard let name = mine(layer.image) else { return nil }; layer.image = name } else { layer.image = "" }
            return layer
        }
        return new
    }

    static func zip(to file: URL, _ fill: (URL) throws -> Void) throws {
        let work = try temporary()
        defer { try? FileManager.default.removeItem(at: work) }
        let content = work.appendingPathComponent("pack", isDirectory: true)
        try FileManager.default.createDirectory(at: content, withIntermediateDirectories: true)
        try fill(content)
        let zip = work.appendingPathComponent("pack.zip")
        try run("/usr/bin/ditto", ["-c", "-k", "--norsrc", "--noextattr", content.path, zip.path])
        if FileManager.default.fileExists(atPath: file.path) { _ = try FileManager.default.replaceItemAt(file, withItemAt: zip) } else { try FileManager.default.moveItem(at: zip, to: file) }
    }

    static func unzip<Result>(_ file: URL, with manifest: String, _ body: (URL) throws -> Result) throws -> Result {
        guard let size = (try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize else { throw Problem.unreadable }
        guard size < largest else { throw Problem.tooLarge }
        let work = try temporary()
        defer { try? FileManager.default.removeItem(at: work) }
        // "3 files, 1234 bytes uncompressed, …": looks before it unpacks.
        let summary = try run("/usr/bin/zipinfo", ["-t", file.path])
        guard let match = summary.firstMatch(of: #/(\d+) files?, (\d+) bytes uncompressed/#), let count = Int(match.1), let bytes = Int(match.2) else { throw Problem.unreadable }
        guard count < 5000, bytes < largest else { throw Problem.tooLarge }
        // What the zip says about itself can be a lie, so it is also watched while it unpacks.
        try run("/usr/bin/ditto", ["-x", "-k", "--norsrc", "--noextattr", file.path, work.path], watching: work)
        guard weigh(work) < largest else { throw Problem.tooLarge }
        // Zipped in Finder, everything is one folder deeper.
        var root = work
        if !FileManager.default.fileExists(atPath: root.appendingPathComponent(manifest).path) {
            let inside = try FileManager.default.contentsOfDirectory(at: work, includingPropertiesForKeys: nil).filter { $0.lastPathComponent != "__MACOSX" }
            guard inside.count == 1 else { throw Problem.unreadable }
            root = inside[0]
        }
        return try body(root)
    }

    static func read(folder root: URL) throws -> Pack {
        guard let json = inside("pack.json", root), weigh(json) < largestText, let data = try? Data(contentsOf: json) else { throw Problem.unreadable }
        struct Version: Decodable { let format: Int }
        guard let version = try? JSONDecoder().decode(Version.self, from: data) else { throw Problem.unreadable }
        guard version.format <= Pack.format else { throw Problem.newer }
        let budget = Budget()
        guard var pack = try? budget.decoder.decode(Pack.self, from: data) else { throw Problem.unreadable }
        guard !budget.isOver else { throw Problem.tooLarge }
        let pictures = Pictures(root)
        pack.apps = pack.apps.flatMap { bring($0, pictures) }
        pack.folders = pack.folders.flatMap { bring($0, pictures) }
        pack.icons = pack.icons.compactMap { entry in bring(entry.design, pictures).map { var new = entry; new.design = $0; return new } }
        guard !pictures.isLate else { throw Problem.tooLarge }
        guard !pack.designs.isEmpty else { throw Problem.unreadable }
        if isOurs(pack.id) { pack.id = UUID().uuidString }
        return pack
    }

    /// The ready-made ones cannot be replaced.
    static func isOurs(_ id: String) -> Bool { id.hasPrefix("ikooniko.") || id.hasPrefix(OnlinePacks.prefix) }

    /// A normal file that is really in the pack, also after following links.
    static func inside(_ name: String, _ root: URL) -> URL? {
        guard !name.isEmpty, !name.hasPrefix("/") else { return nil }
        let base = root.resolvingSymlinksInPath().path + "/", file = root.appendingPathComponent(name).resolvingSymlinksInPath()
        guard file.path.hasPrefix(base), !file.path.contains("/../"), (try? file.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true else { return nil }
        return file
    }

    static func mapped(_ pack: Pack, _ change: (Design) throws -> Design) rethrows -> Pack {
        var new = pack
        new.apps = try pack.apps.map(change)
        new.folders = try pack.folders.map(change)
        new.icons = try pack.icons.map { var entry = $0; entry.design = try change($0.design); return entry }
        return new
    }

    private static func temporary() throws -> URL {
        let work = FileManager.default.temporaryDirectory.appendingPathComponent("Ikooniko-Pack-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        return work
    }

    /// Of a file, or everything in a folder.
    static func weigh(_ place: URL) -> Int {
        let keys: Set<URLResourceKey> = [.fileSizeKey]
        func one(_ url: URL) -> Int { var url = url; url.removeAllCachedResourceValues(); return (try? url.resourceValues(forKeys: keys))?.fileSize ?? 0 }
        guard let all = FileManager.default.enumerator(at: place, includingPropertiesForKeys: Array(keys)) else { return one(place) }
        return all.reduce(one(place)) { $0 + (($1 as? URL).map(one) ?? 0) }
    }

    @discardableResult private static func run(_ tool: String, _ arguments: [String], watching folder: URL? = nil) throws -> String {
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        try process.run()
        if let folder {
            while process.isRunning {
                if weigh(folder) > largest { process.terminate(); process.waitUntilExit(); throw Problem.tooLarge }
                usleep(20_000)
            }
        }
        let output = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw Problem.tool }
        return String(decoding: output, as: UTF8.self)
    }
}

extension JSONEncoder {
    static var tidy: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return encoder
    }
}
