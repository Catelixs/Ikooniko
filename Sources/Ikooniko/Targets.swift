import AppKit

/// An app or folder that can get another icon.
struct Target: Identifiable, Hashable {
    let path: String
    let name: String
    var bundleID: String?
    var isFolder = false
    /// Nobody can change it: an app on the sealed disk of macOS, or a folder that iCloud locked.
    var isProtected = false
    /// Part of something else and never opened by anyone: it only works in the background, and has no icon of its own.
    var isHelper = false
    var id: String { path }
    var url: URL { URL(fileURLWithPath: path) }

    /// Not on the disk: the icon someone is making in the Icon Creator. It is a target, so every control works for it too.
    static let creator = Target(path: "creator:", name: "Icon")
    var isCreator: Bool { path == Self.creator.path }

    static func app(_ url: URL, isProtected: Bool = false) -> Target {
        let bundle = Bundle(url: url)
        func has(_ key: String) -> Bool { bundle?.object(forInfoDictionaryKey: key) != nil }
        // Written as true, 1 or "1".
        let isHidden = (bundle?.object(forInfoDictionaryKey: "LSBackgroundOnly") as? NSObject).map { ($0 as? NSNumber)?.boolValue ?? ($0 as? NSString)?.boolValue ?? false } ?? false
        return Target(path: url.path, name: title(url), bundleID: bundle?.bundleIdentifier, isProtected: isProtected, isHelper: isHidden && !has("CFBundleIconFile") && !has("CFBundleIconName"))
    }

    static func folder(_ url: URL) -> Target { Target(path: url.path, name: title(url), isFolder: true, isProtected: IconFile.isLocked(url.path)) }

    /// Why it cannot be changed.
    var lockedReason: String {
        isFolder ? L("iCloud keeps %@ in sync and locks its icon. That is why nobody can change it.", name) : L("%@ belongs to macOS. Apple does not let anyone change its icon.", name)
    }

    private static func title(_ url: URL) -> String {
        let name = FileManager.default.displayName(atPath: url.path)
        return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
    }

    /// The names of the folders everyone has, for packs. They are the same in every language.
    static let known = ["Desktop", "Documents", "Downloads", "Movies", "Music", "Pictures"]
    static var knownFolders: [Target] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return known.map { home.appendingPathComponent($0, isDirectory: true) }.filter { FileManager.default.fileExists(atPath: $0.path) }.map(folder)
    }

    #if DEBUG
    /// For pictures of the window: only these apps (paths with a colon between them), instead of someone's own.
    private static let demo = (ProcessInfo.processInfo.environment["IKOONIKO_DEMO"] ?? "").split(separator: ":").map(String.init)
    static var isDemo: Bool { !demo.isEmpty }
    #endif

    /// `more`: apps from other places, added by hand.
    static func apps(_ more: [String] = []) -> [Target] {
        #if DEBUG
        if isDemo { return demo.map { app(URL(fileURLWithPath: $0)) } }
        #endif
        let files = FileManager.default, home = files.homeDirectoryForCurrentUser
        var found: [Target] = [], seen = Set<String>()
        func look(in folder: URL, isProtected: Bool, deeper: Bool) {
            for url in (try? files.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey], options: .skipsHiddenFiles)) ?? [] {
                if url.pathExtension == "app" {
                    let real = url.resolvingSymlinksInPath()
                    let sealed = isProtected || real.path.hasPrefix("/System/")
                    guard seen.insert(real.path).inserted else { continue }
                    found.append(app(sealed ? url : real, isProtected: sealed))
                } else if deeper, (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
                    look(in: url, isProtected: isProtected, deeper: false)
                }
            }
        }
        look(in: URL(fileURLWithPath: "/Applications"), isProtected: false, deeper: true)
        look(in: home.appendingPathComponent("Applications"), isProtected: false, deeper: true)
        look(in: URL(fileURLWithPath: "/System/Applications"), isProtected: true, deeper: true)
        for path in more where files.fileExists(atPath: path) && seen.insert(path).inserted { found.append(app(URL(fileURLWithPath: path))) }
        return sorted(found)
    }

    /// By name, with the helpers of other apps at the end.
    static func sorted(_ apps: [Target]) -> [Target] {
        apps.sorted { $0.isHelper == $1.isHelper ? $0.name.localizedStandardCompare($1.name) == .orderedAscending : $1.isHelper }
    }

    /// The paths of the apps in the Dock, from left to right.
    static func dock() -> [String] {
        #if DEBUG
        if isDemo { return demo }
        #endif
        let items = CFPreferencesCopyAppValue("persistent-apps" as CFString, "com.apple.dock" as CFString) as? [[String: Any]] ?? []
        return items.compactMap(path)
    }

    /// Where an item in the Dock points to.
    private static func path(_ item: [String: Any]) -> String? {
        let file = (item["tile-data"] as? [String: Any])?["file-data"] as? [String: Any]
        guard let text = file?["_CFURLString"] as? String else { return nil }
        return (URL(string: text)?.isFileURL == true ? URL(string: text)! : URL(fileURLWithPath: text)).standardizedFileURL.path
    }

    /// The recent apps in the Dock, without those that you already keep there yourself.
    static func withoutDoubles(recent: [[String: Any]], kept: [[String: Any]]) -> [[String: Any]] {
        let kept = Set(kept.compactMap(path))
        return recent.filter { item in path(item).map { !kept.contains($0) } ?? true }
    }
}

/// How things looked before Ikooniko: to draw with, and to go back to.
enum Originals {
    static var folder: URL { AppInfo.support.appendingPathComponent("Originals", isDirectory: true) }
    /// The small ones for the window all fit; of the large ones only the last few stay.
    private static let cache: NSCache<NSString, CGImage> = { let cache = NSCache<NSString, CGImage>(); cache.totalCostLimit = 90_000_000; return cache }()

    /// `file`: for work in the background, where the library cannot be asked.
    static func image(_ target: Target, _ pixels: Int) -> CGImage? { image(target, pixels, from: saved(target)) }
    static func image(_ target: Target, _ pixels: Int, from file: URL?) -> CGImage? {
        let size = pixels <= 256 ? 256 : 1024, key = "\(target.path)|\(size)" as NSString
        if let known = cache.object(forKey: key) { return known }
        let image = file.flatMap { NSImage(contentsOf: $0) } ?? current(target)
        guard let drawn = Bitmap.draw(size, size, { image.draw(in: $0) }) else { return nil }
        cache.setObject(drawn, forKey: key, cost: size * size * 4)
        return drawn
    }

    static func file(_ path: String) -> URL { folder.appendingPathComponent(IconFile.key(path) + ".png") }

    /// Only when the icon on disk is not the original one.
    static func saved(_ target: Target) -> URL? {
        // Asking a folder of someone else could make macOS ask for permission, so only what Ikooniko changed.
        guard !target.isCreator, Library.shared.applied[target.path] != nil, IconFile.isSet(target.path) else { return nil }
        let file = file(target.path)
        return FileManager.default.fileExists(atPath: file.path) ? file : nil
    }

    private static func current(_ target: Target) -> NSImage {
        if target.isCreator { return NSWorkspace.shared.icon(for: .applicationBundle) }
        // Changed, but the copy is gone: the app itself usually still has its icon as a file.
        if !target.isFolder, IconFile.isSet(target.path), let bundle = Bundle(url: target.url), let name = bundle.object(forInfoDictionaryKey: "CFBundleIconFile") as? String,
           let file = bundle.url(forResource: name.hasSuffix(".icns") ? String(name.dropLast(5)) : name, withExtension: "icns"), let image = NSImage(contentsOf: file) { return image }
        return NSWorkspace.shared.icon(forFile: target.path)
    }

    /// Before the first change, and again after an update of the app.
    static func remember(_ target: Target) {
        forget(target)
        guard let image = image(target, 1024), let data = Bitmap.png(image) else { return }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? data.write(to: file(target.path), options: .atomic)
    }

    /// Reads the icons for the list before it is there, on all cores, so the window does not have to wait for them.
    static func prepare(_ targets: [(target: Target, file: URL?)]) {
        DispatchQueue.concurrentPerform(iterations: targets.count) { index in autoreleasepool { _ = image(targets[index].target, 256, from: targets[index].file) } }
    }

    static func forget() { cache.removeAllObjects() }
    static func forget(_ target: Target) { for size in [256, 1024] { cache.removeObject(forKey: "\(target.path)|\(size)" as NSString) } }
}
