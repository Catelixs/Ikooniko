import AppKit
import UniformTypeIdentifiers

/// The technical side of an app or folder. Only looks, never changes anything.
enum Inspector {
    struct Fact: Identifiable, Equatable {
        let name: String, value: String
        var id: String { name }
    }

    static func facts(_ target: Target) -> [Fact] {
        var facts: [Fact] = []
        func add(_ name: String, _ value: String?) { if let value, !value.isEmpty { facts.append(Fact(name: name, value: value)) } }
        let bundle = target.isFolder ? nil : Bundle(url: target.url), yes = L("Yes"), no = L("No")
        add(L("Bundle identifier"), bundle?.bundleIdentifier)
        add(L("Version"), bundle.flatMap { bundle in
            let short = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String, build = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String
            return short.map { $0 + (build.map { " (\($0))" } ?? "") } ?? build
        })
        add(L("Location"), Backup.short(target.path))
        let attributes = try? FileManager.default.attributesOfItem(atPath: target.path)
        add(L("Owner"), attributes.flatMap { info in
            guard let owner = info[.ownerAccountName] as? String, let mode = info[.posixPermissions] as? Int else { return nil }
            return (owner == NSUserName() ? L("you") : owner) + String(format: " (%03o)", mode & 0o777)
        })
        add(L("Can be changed"), target.isProtected ? (target.isFolder ? L("No, iCloud locked it") : L("No, it belongs to macOS")) : IconFile.needsPassword(target.path) ? L("Yes, with a password") : IconFile.isBlocked(target.path) ? L("Not yet, macOS wants permission first") : yes)
        if let bundle {
            let icon = file(bundle)
            add(L("Icon of the app"), icon?.lastPathComponent)
            add(L("Icon in the asset catalog"), bundle.object(forInfoDictionaryKey: "CFBundleIconName") as? String)
            if let icon {
                add(L("Format"), icon.pathExtension.uppercased() + ((try? icon.resourceValues(forKeys: [.fileSizeKey]))?.fileSize.map { ", " + size($0) } ?? ""))
                add(L("Sizes"), sizes(icon).map { "\($0)" }.joined(separator: ", "))
            }
        }
        let own = target.url.appendingPathComponent(IconFile.name), isSet = IconFile.isSet(target.path)
        add(L("Has an icon of its own"), isSet ? yes : no)
        // The picture is in the resource fork, that a normal look at the size does not see.
        let bytes = getxattr(own.path, "com.apple.ResourceFork", nil, 0, 0, XATTR_NOFOLLOW)
        if isSet, bytes > 0 { add(L("Size of that icon"), size(bytes)) }
        if let applied = Library.shared.applied[target.path] {
            add(L("Changed by Ikooniko"), Log.stamp.string(from: applied.date))
            add(L("Older icon kept"), IconFile.backup(target.path) != nil ? yes : no)
        }
        return facts
    }

    private static func size(_ bytes: Int) -> String { ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file) }

    static func file(_ bundle: Bundle) -> URL? {
        guard let name = bundle.object(forInfoDictionaryKey: "CFBundleIconFile") as? String, !name.isEmpty else { return nil }
        let parts = name as NSString
        return bundle.url(forResource: parts.pathExtension.isEmpty ? name : parts.deletingPathExtension, withExtension: parts.pathExtension.isEmpty ? "icns" : parts.pathExtension)
    }

    /// In pixels, from small to large.
    static func sizes(_ file: URL) -> [Int] {
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil) else { return [] }
        return Set((0..<CGImageSourceGetCount(source)).compactMap { (CGImageSourceCopyPropertiesAtIndex(source, $0, nil) as? [CFString: Any])?[kCGImagePropertyPixelWidth] as? Int }).sorted()
    }

    /// Asks macOS whether the signature is right. Can take a while for a large app, so not on the main thread.
    static func signature(_ path: String) -> String {
        func isRight(_ options: [String]) -> Bool {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
            process.arguments = ["--verify"] + options + [path]
            (process.standardOutput, process.standardError) = (FileHandle.nullDevice, FileHandle.nullDevice)
            guard (try? process.run()) != nil else { return false }
            process.waitUntilExit()
            return process.terminationStatus == 0
        }
        guard isRight([]) else { return L("Not valid, or not signed") }
        return isRight(["--strict"]) ? L("Valid, also by the strictest check") : L("Valid; the strictest check notices the extra icon")
    }

    // MARK: Report

    /// To send along with a question. In English, for the makers, and without names of apps, folders or the account.
    static func report() -> String {
        let library = Library.shared, settings = AppSettings.shared.values, files = FileManager.default
        func weight(_ folder: URL) -> String {
            let list = files.enumerator(at: folder, includingPropertiesForKeys: [.fileSizeKey])?.compactMap { ($0 as? URL).flatMap { try? $0.resourceValues(forKeys: [.fileSizeKey]).fileSize } } ?? []
            return "\(list.count) files, \(size(list.reduce(0, +)))"
        }
        let errors = Log.shared.entries.filter { $0.kind == .error }.count
        return """
        Ikooniko \(AppInfo.version)
        macOS \(ProcessInfo.processInfo.operatingSystemVersionString)
        Language: \(settings.language), theme: \(settings.uiTheme.rawValue), appearance: \(settings.uiAppearance.rawValue)
        Runs from a download: \(AppInfo.isRunningFromDownload), was replaced while running: \(AppInfo.wasReplaced)
        App Management permission missing: \(IconFile.lacksPermission)
        Icons changed: \(library.applied.count), lost: \(library.lost.count), waiting: \(library.waiting.count), not applied yet: \(Studio.shared.pending.count)
        Library: \(library.styles.count) icons, \(library.packs.count) themes, \(library.images.count) images
        Apps: \(Studio.shared.apps.count), of macOS: \(Studio.shared.apps.filter(\.isProtected).count), folders: \(Studio.shared.folders.count)
        Images: \(weight(Images.folder))
        Originals: \(weight(Originals.folder))
        Older icons: \(weight(IconFile.backups))
        Put back after updates: \(settings.reapplies), open at login: \(LoginItem.isOn)
        Errors in the history: \(errors)
        """
    }

    // MARK: Testing a theme

    struct Check: Identifiable {
        let id = UUID()
        let isGood: Bool
        let text: String
    }

    /// Reads a theme like someone who receives it, and says what is right and wrong. It is not added to anything.
    static func check(_ file: URL, on targets: [Target]) -> [Check] {
        var checks: [Check] = []
        func add(_ isGood: Bool, _ text: String) { checks.append(Check(isGood: isGood, text: text)) }
        do {
            // What is written in it, before anything wrong is left out.
            struct Nothing: Decodable {}
            struct Written: Decodable { let icons: [Lenient<Nothing>]? }
            let (pack, written) = try PackFile.unzip(file, with: PackFile.manifest) { root in
                (try PackFile.read(folder: root), try? JSONDecoder().decode(Written.self, from: Data(contentsOf: root.appendingPathComponent(PackFile.manifest))))
            }
            add(true, L("The file can be read: %@", pack.name))
            let count = written?.icons?.count ?? 0
            if count > pack.icons.count { add(false, L("Icons that are damaged or miss their picture: %d", count - pack.icons.count)) } else if count > 0 { add(true, L("Icons in it: %d", count)) }
            let loose = pack.icons.filter { $0.bundleID == nil && $0.folder == nil }.count
            if loose > 0 { add(false, L("Apps without a bundle identifier, so only found by their name: %d", loose)) }
            add(!pack.license.isEmpty, pack.license.isEmpty ? L("There is no licence in it") : L("Licence: %@", pack.license))
            let small = pack.designs.filter { $0.content == .image }.compactMap { Images.load($0.image) }.filter { max($0.width, $0.height) < 512 }.count
            if small > 0 { add(false, L("Pictures smaller than 512 pixels, these look blurry: %d", small)) }
            let symbols = pack.designs.filter { $0.content == .symbol && NSImage(systemSymbolName: $0.symbol, accessibilityDescription: nil) == nil }.count
            if symbols > 0 { add(false, L("Symbols that this version of macOS does not know: %d", symbols)) }
            let fits = targets.compactMap { target in pack.design(for: target).map { (target, $0) } }
            add(!fits.isEmpty, L("Fits %d apps and folders on your Mac.", fits.count))
            let failed = fits.filter { Renderer.image($0.1, for: Library.subject($0.0), pixels: 64) == nil }.count
            add(failed == 0, failed == 0 ? L("Everything can be drawn") : L("Could not be drawn: %d", failed))
        } catch { add(false, error.localizedDescription) }
        return checks
    }
}
