import Foundation

/// Groups in the Dock of Dockiko. Each one has a real folder that Dockiko makes: `Groups/<id of the group>/<its name>/`.
/// Ikooniko only gives that folder an icon, and forgets it when Dockiko takes the group away.
enum DockGroups {
    static let feature = "open-group"
    static let message = Notification.Name("io.github.catelixs.ikooniko.open-group")
    static var root: URL {
        #if DEBUG
        if AppInfo.isTest { return AppInfo.support.appendingPathComponent("Dockiko/Groups", isDirectory: true) }
        #endif
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Dockiko/Groups", isDirectory: true)
    }

    /// Exactly how Dockiko writes it.
    static func isID(_ id: String) -> Bool { UUID(uuidString: id)?.uuidString == id }

    /// The folder itself, not a link to one.
    private static func isRealFolder(_ url: URL) -> Bool {
        var info = stat()
        return lstat(url.path, &info) == 0 && info.st_mode & S_IFMT == S_IFDIR
    }

    /// The folder of a group. When someone made a second one, the one with an icon counts, as in Dockiko.
    static func folder(_ id: String, in root: URL = root) -> URL? {
        let home = root.appendingPathComponent(id, isDirectory: true)
        guard isID(id), isRealFolder(root.deletingLastPathComponent()), isRealFolder(root), isRealFolder(home) else { return nil }
        let names = ((try? FileManager.default.contentsOfDirectory(atPath: home.path)) ?? []).filter { !$0.hasPrefix(".") }.sorted()
        let folders = names.map { home.appendingPathComponent($0, isDirectory: true) }.filter(isRealFolder)
        return folders.first { IconFile.isSet($0.path) } ?? folders.first
    }

    /// Whether this is the folder of a group. Its real place says nothing to anybody.
    static func has(_ path: String, in root: URL = root) -> Bool { path.contains("/Dockiko/Groups/") && path.hasPrefix(root.standardizedFileURL.path + "/") }

    /// Whether this was the folder of a group that is not there any more.
    static func isGone(_ path: String, in root: URL = root) -> Bool {
        // Asked about every folder in the list, so quickly.
        guard path.contains("/Groups/") else { return false }
        let start = root.standardizedFileURL.path + "/"
        guard path.hasPrefix(start) else { return false }
        let parts = path.dropFirst(start.count).split(separator: "/")
        return parts.count == 2 && isID(String(parts[0])) && Moved.number(start + parts[0]) == nil
    }
}

extension Library {
    /// Someone removed these groups in Dockiko, so there is nothing to say about it. Returns their old places.
    @discardableResult func forgetGroups() -> Set<String> {
        guard progress == nil else { return [] }
        let gone = Set(folders).union(applied.keys).filter { DockGroups.isGone($0) }
        if !gone.isEmpty { forget(gone) }
        return gone
    }
}
