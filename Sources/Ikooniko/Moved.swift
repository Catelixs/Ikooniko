import AppKit

/// Follows apps and folders that were renamed or moved. macOS gives a bookmark: a note that still finds the same folder later.
enum Moved {
    static func note(_ path: String) -> Data? { try? URL(fileURLWithPath: path).bookmarkData(options: .minimalBookmark) }

    /// Where it is now. Nil when it is gone, in the Trash, or on a disk that is not connected.
    static func find(_ note: Data) -> String? {
        var isOld = false
        guard let url = try? URL(resolvingBookmarkData: note, options: [.withoutUI, .withoutMounting], relativeTo: nil, bookmarkDataIsStale: &isOld) else { return nil }
        let path = url.standardizedFileURL.path
        guard FileManager.default.fileExists(atPath: path), !path.contains("/.Trash/"), !path.contains("/.Trashes/") else { return nil }
        return path
    }

    /// An updater puts the old app aside for a moment, in a hidden or temporary place or under another kind of name.
    static func isHome(ofApp path: String) -> Bool {
        path.hasSuffix(".app") && !path.contains("/.") && !path.contains("/Library/") && !["/private/", "/var/", "/tmp/"].contains(where: path.hasPrefix)
    }
}

extension Library {
    /// How long an app has to be gone before it counts as moved: an update takes it away for a moment too.
    static let patience = 30.0

    /// Looks where things went that are not in their place any more. Returns the old and new places.
    /// `isSure`: someone is doing something with it right now, so there is no time to wait.
    @discardableResult func follow(isSure: Bool = false) -> [String: String] {
        guard progress == nil else { return [:] }
        let files = FileManager.default, mine = Set(applied.keys).union(folders).union(apps)
        var notes = notes.filter { mine.contains($0.key) }, moved: [String: String] = [:]
        for path in mine {
            if files.fileExists(atPath: path) {
                missing[path] = nil
                if notes[path] == nil { notes[path] = Moved.note(path) }
                continue
            }
            guard let note = notes[path], let new = Moved.find(note), new != path, applied[new] == nil || applied[path] == nil else { continue }
            if applied[path]?.isFolder == false || apps.contains(path) {
                guard Moved.isHome(ofApp: new) || AppInfo.isTest && new.hasSuffix(".app") else { continue }
                let since = missing[path] ?? Date()
                missing[path] = since
                guard isSure || Date().timeIntervalSince(since) >= Self.patience else { continue }
            }
            moved[path] = new
        }
        for (old, new) in moved {
            missing[old] = nil
            notes[old] = nil
            notes[new] = Moved.note(new)
        }
        relocate(moved, notes)
        for (_, new) in moved { Log.add(.change, L("Found again in its new place: %@", files.displayName(atPath: new)), new) }
        return moved
    }

    /// Something is gone, but maybe only for a moment.
    var isWaitingForMoved: Bool { !missing.isEmpty }
}

extension IconFile {
    /// The icon from before Ikooniko and the picture of the original belong to a path, so they go along.
    static func carry(from old: String, to new: String) {
        let files = FileManager.default
        for (from, to) in [(backups.appendingPathComponent(key(old), isDirectory: true), backups.appendingPathComponent(key(new), isDirectory: true)), (Originals.file(old), Originals.file(new))] where files.fileExists(atPath: from.path) {
            try? files.removeItem(at: to)
            try? files.moveItem(at: from, to: to)
        }
    }
}

extension Target {
    /// The folder it is in, short: "~/Documents".
    var place: String { (url.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath }
}

extension Studio {
    /// Changes that wait for Apply, and what is chosen, go along with a folder that has another name now.
    func follow(isSure: Bool = false) {
        let moved = library.follow(isSure: isSure)
        if !moved.isEmpty { carry(moved) }
    }

    static func carried(_ drafts: [String: Design], _ moved: [String: String]) -> [String: Design] {
        Dictionary(drafts.map { (moved[$0.key] ?? $0.key, $0.value) }) { first, _ in first }
    }
}
