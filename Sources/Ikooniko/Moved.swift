import AppKit

/// Follows apps and folders that were renamed or moved.
enum Moved {
    /// What is remembered about a place.
    struct Note: Codable, Equatable {
        /// A bookmark of macOS: it still finds the same folder later, also on another disk.
        let bookmark: Data
        /// The number of the folder on its disk. A new folder with the old name has another one.
        let number: UInt64
        let disk: String
    }

    static func note(_ path: String) -> Note? {
        let url = URL(fileURLWithPath: path)
        guard let number = number(path), let bookmark = try? url.bookmarkData(options: .minimalBookmark) else { return nil }
        return Note(bookmark: bookmark, number: number, disk: disk(url))
    }

    /// Nil when nothing is there. For a link it is the number of the link itself.
    static func number(_ path: String) -> UInt64? {
        var info = stat()
        guard stat(path, &info) == 0, lstat(path, &info) == 0 else { return nil }
        return UInt64(info.st_ino)
    }

    private static func disk(_ url: URL) -> String { (try? url.resourceValues(forKeys: [.volumeUUIDStringKey]))?.volumeUUIDString ?? "" }

    /// Where it is now. Nil when it is gone, in the Trash, or on a disk that is not connected.
    static func find(_ note: Note) -> String? {
        var isOld = false
        return (try? URL(resolvingBookmarkData: note.bookmark, options: [.withoutUI, .withoutMounting], relativeTo: nil, bookmarkDataIsStale: &isOld)).flatMap(home)
    }

    /// The same, when something else has its old place now: a bookmark would be happy with that one.
    static func find(_ note: Note, insteadOf path: String) -> String? {
        var info = statfs()
        // Only disks of a Mac keep their numbers.
        guard statfs(path, &info) == 0, ["apfs", "hfs"].contains(withUnsafeBytes(of: info.f_fstypename) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }),
              !note.disk.isEmpty, note.disk == disk(URL(fileURLWithPath: path)) else { return nil }
        var name = [CChar](repeating: 0, count: Int(PATH_MAX))
        guard fsgetpath(&name, name.count, &info.f_fsid, note.number) > 0 else { return nil }
        return home(URL(fileURLWithPath: String(cString: name)))
    }

    /// How the name is really written, when only the capitals are different now.
    static func written(_ path: String) -> String? {
        guard let real = realpath(path, nil) else { return nil }
        defer { free(real) }
        let name = String(cString: real)
        // Usually nothing changed; /tmp and /var are really in /private.
        guard !name.hasSuffix(path) else { return nil }
        let new = URL(fileURLWithPath: name).standardizedFileURL.path
        return new != path && new.lowercased() == path.lowercased() ? new : nil
    }

    private static func home(_ url: URL) -> String? {
        let path = url.standardizedFileURL.path
        return FileManager.default.fileExists(atPath: path) && !path.contains("/.Trash/") && !path.contains("/.Trashes/") ? path : nil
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
        let own = Set(folders), mine = Set(applied.keys).union(own).union(apps), usual = Set(Target.knownFolders.map(\.path))
        var notes = notes.filter { mine.contains($0.key) }, moved: [String: String] = [:], away: [String: Date] = [:]
        for path in mine {
            let isFolder = applied[path]?.isFolder ?? own.contains(path)
            if let number = Moved.number(path) {
                if let note = notes[path], note.number != number, isFolder { moved[path] = Moved.find(note, insteadOf: path) } else if !usual.contains(path) { moved[path] = Moved.written(path) }
                // New here, or an update of an app.
                if moved[path] == nil, notes[path]?.number != number { notes[path] = Moved.note(path) }
                continue
            }
            guard let note = notes[path], let new = Moved.find(note), new != path else { continue }
            if !isFolder {
                guard Moved.isHome(ofApp: new) || AppInfo.isTest && new.hasSuffix(".app") else { continue }
                let since = missing[path] ?? Date()
                guard isSure || Date().timeIntervalSince(since) >= Self.patience else { away[path] = since; continue }
            }
            moved[path] = new
        }
        missing = away
        // One place has one icon. What is there already stays, unless that one moved on too.
        while let clash = moved.first(where: { old, new in
            applied[old] != nil && (applied[new] != nil && moved[new] == nil || moved.contains { $0.key != old && $0.value == new && applied[$0.key] != nil })
        }) { moved[clash.key] = nil }
        for old in moved.keys { notes[old] = nil }
        for new in moved.values { notes[new] = Moved.note(new) }
        relocate(moved, notes)
        for (_, new) in moved { Log.add(.change, L("Found again in its new place: %@", FileManager.default.displayName(atPath: new)), new) }
        return moved
    }

    /// Something is gone, but maybe only for a moment.
    var isWaitingForMoved: Bool { !missing.isEmpty }
}

extension IconFile {
    /// The icon from before Ikooniko and the picture of the original belong to a path, so they go along.
    /// The old ones stay until `leave`, when the new places are saved: a crash in between loses nothing.
    static func carry(_ moved: [String: String]) {
        let files = FileManager.default, aside = files.temporaryDirectory.appendingPathComponent("Ikooniko-\(UUID().uuidString)", isDirectory: true)
        defer { try? files.removeItem(at: aside) }
        var first: [(from: URL, to: URL)] = [], last = first
        for (old, new) in moved {
            for (from, to) in zip(kept(old), kept(new)) {
                guard moved[new] != nil else { first.append((from, to)); continue }
                // Its new place still has something of another one, that goes somewhere else itself.
                let copy = aside.appendingPathComponent(to.lastPathComponent)
                try? files.createDirectory(at: aside, withIntermediateDirectories: true)
                try? files.copyItem(at: from, to: copy)
                last.append((copy, to))
            }
        }
        // Without anything to bring along, what is there belongs to nothing any more.
        for (from, to) in first + last {
            try? files.removeItem(at: to)
            try? files.copyItem(at: from, to: to)
        }
    }

    static func leave(_ moved: [String: String]) {
        let used = Set(moved.values)
        for old in moved.keys where !used.contains(old) { for file in kept(old) { try? FileManager.default.removeItem(at: file) } }
    }

    private static func kept(_ path: String) -> [URL] { [backups.appendingPathComponent(key(path), isDirectory: true), Originals.file(path)] }
}

extension Target {
    /// The folder it is in, short: "~/Documents".
    var place: String { DockGroups.has(path) ? "Dockiko" : (url.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath }
}

extension Studio {
    /// Changes that wait for Apply, and what is chosen, go along with a folder that has another name now.
    func follow(isSure: Bool = false) {
        let moved = library.follow(isSure: isSure)
        if !moved.isEmpty { carry(moved) }
        let gone = library.forgetGroups()
        if !gone.isEmpty { leave(gone) }
    }

    static func carried(_ drafts: [String: Design], _ moved: [String: String]) -> [String: Design] {
        Dictionary(drafts.map { (moved[$0.key] ?? $0.key, $0.value) }) { first, _ in first }
    }
}
