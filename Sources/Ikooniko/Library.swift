import AppKit
import Combine

/// An icon that Ikooniko put on something.
struct Applied: Codable, Equatable {
    var design: Design
    var bundleID: String?
    var isFolder = false
    var date = Date()
}

/// A design to use again: an icon in someone's own library.
struct SavedStyle: Codable, Equatable, Identifiable {
    var id = UUID()
    var name: String
    var design: Design
    var isFavourite = false
    /// Empty: in none.
    var category = ""
    var date = Date()

    init(name: String, design: Design, category: String = "") { (self.name, self.design, self.category) = (name, design, category) }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        design = try c.decode(Design.self, forKey: .design)
        name = c.value(.name, "Icon").cut(80); category = c.value(.category, "").cut(40)
        id = c.value(.id, id); isFavourite = c.value(.isFavourite, false); date = c.value(.date, date)
    }
}

/// Everything that is saved: what was changed, the folders in the list, own styles and packs.
final class Library: ObservableObject {
    static let shared = Library()

    private struct Document: Codable {
        var schema = 1
        var applied: [String: Applied] = [:]
        var folders: [String] = []
        var apps: [String] = []
        var colours: [String] = []
        var images: [String] = []
        var styles: [SavedStyle] = []
        var packs: [Pack] = []
        var closed: [String] = []
        var seen: [String] = []

        init() {}
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            schema = c.value(.schema, schema)
            applied = c.value(.applied, [String: Lenient<Applied>]()).compactMapValues(\.value)
            folders = c.value(.folders, folders); apps = c.value(.apps, apps)
            colours = c.value(.colours, colours).filter { $0.range(of: "^#[0-9A-F]{6}$", options: .regularExpression) != nil }
            images = c.value(.images, images).filter(Images.isName)
            styles = c.value(.styles, [Lenient<SavedStyle>]()).compactMap(\.value)
            packs = c.value(.packs, [Lenient<Pack>]()).compactMap(\.value); closed = c.value(.closed, closed)
            seen = c.value(.seen, seen)
        }
    }

    @Published private(set) var applied: [String: Applied] = [:]
    @Published private(set) var folders: [String] = []
    /// Apps outside the Applications folder.
    @Published private(set) var apps: [String] = []
    /// Someone's own colours and images, to use again.
    @Published private(set) var colours: [String] = []
    @Published private(set) var images: [String] = []
    @Published private(set) var styles: [SavedStyle] = []
    @Published private(set) var packs: [Pack] = []
    /// To bring back with undo, until Ikooniko stops.
    @Published private(set) var removed: [Removed] = []
    /// The line at the bottom about it.
    @Published var showsRemoved = false
    /// How many were removed before this line came. Someone saw those already.
    private var seenRemoved = 0
    @Published var message: String?
    /// macOS stopped a change; the message gets a button to the right place in System Settings.
    @Published var needsPermission = false
    /// What someone has to paste in Finder. While there is something in it, the explanation is open.
    @Published var byHand: [HandWork] = []
    /// Apps that macOS did not even let the administrator change; asking for a password again does not help.
    private(set) var closed: Set<String> = []
    /// What things looked like before, to choose again. See Earlier.swift.
    @Published private(set) var earlier = EarlierIcons()
    private let earlierFile: URL
    /// Apps that were there already, so a new one stands out. See Joining.swift.
    private(set) var seen: Set<String> = []
    /// See Moved.swift.
    private(set) var notes: [String: Moved.Note] = [:]
    /// In a file of their own: they are large, and only change when something is added or moved.
    private let notesFile: URL
    /// Apps that were not there, and since when.
    var missing: [String: Date] = [:]
    /// What macOS stopped, to try again.
    private(set) var refused: [(target: Target, design: Design?)] = []
    /// Something in the Dock got another icon. The Dock often shows the old one until it starts again.
    @Published var suggestsDock = false
    /// How far it is: done and total.
    @Published private(set) var progress: (done: Int, total: Int)?
    /// Icons that an update removed, but that need a password to put back.
    @Published private(set) var waiting: [Target] = []
    private(set) var isFirstStart = false
    private let file: URL
    /// What Ikooniko is about to change. Only there while it is busy.
    private let journal: URL
    private var lastSave = Date.distantPast
    /// The last time did not work.
    private var isUnsaved = false

    struct Plan: Codable { var icons: [String: Applied] = [:], back: [String] = [] }

    /// Another folder is only for the tests.
    init(in folder: URL = AppInfo.support) {
        file = folder.appendingPathComponent("library.json")
        journal = folder.appendingPathComponent("busy.json")
        notesFile = folder.appendingPathComponent("places.plist")
        earlierFile = folder.appendingPathComponent("earlier.json")
        earlier = EarlierIcons.read(earlierFile)
        // Without it, or with a damaged one, new notes are made of everything that is still in its place.
        // Five thousand places take a few megabytes; anything much larger is not ours.
        let size = (try? notesFile.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        notes = size > 50_000_000 ? [:] : (try? Data(contentsOf: notesFile)).flatMap { try? PropertyListDecoder().decode([String: Moved.Note].self, from: $0) } ?? [:]
        let (document, wasDamaged) = Kept.read(Document.self, file)
        if let document {
            (applied, folders, styles, packs) = (document.applied, document.folders, document.styles, document.packs)
            (apps, colours, images, closed) = (document.apps, document.colours, document.images, Set(document.closed))
            seen = Set(document.seen)
        }
        isFirstStart = document == nil && !wasDamaged
        if wasDamaged {
            // Without it nobody knows any more what was changed, and what has to be put back.
            if document != nil { save() }
            message = document != nil ? L("A file was damaged. Ikooniko uses the copy of the start before this one; look whether everything is there.") : L("Your icons could not be read. A copy of the file was kept.")
        }
        pickUp()
    }

    /// Ikooniko stopped in the middle of changing icons, by a crash or a power cut. What already has its new icon is known again;
    /// otherwise that icon would count as the original one later.
    private func pickUp() {
        guard let began = (try? FileManager.default.attributesOfItem(atPath: journal.path))?[.modificationDate] as? Date else { return }
        guard let plan = try? JSONDecoder().decode(Plan.self, from: Data(contentsOf: journal)) else { try? FileManager.default.removeItem(at: journal); return }
        // Already back to its original: otherwise that would look like an update that took the icon away.
        for path in plan.back where applied[path] != nil && (!IconFile.isSet(path) || IconFile.isBack(path)) {
            // Stopped right before the icon from before Ikooniko was put back. When that does not work now, it stays known.
            if IconFile.backup(path) != nil {
                guard IconFile.isBack(path) || (try? IconFile.restore(path)) != nil else { continue }
                IconFile.dropBackup(path)
            }
            applied[path] = nil
            try? FileManager.default.removeItem(at: Originals.file(path))
        }
        for (path, item) in plan.icons where applied[path]?.design != item.design {
            if let date = IconFile.date(path), date >= began.addingTimeInterval(-1) { applied[path] = item }
        }
        // On a full disk it stays for the next time.
        if save() { try? FileManager.default.removeItem(at: journal) }
    }

    /// A copy of a damaged file still knows which pictures it needs, so none of those may be thrown away.
    static var hasDamagedCopy: Bool { ((try? FileManager.default.contentsOfDirectory(atPath: AppInfo.support.path)) ?? []).contains { $0.hasPrefix("library-damaged-") } }

    /// False when it is not on the disk.
    @discardableResult func save() -> Bool {
        lastSave = Date()
        var document = Document()
        (document.applied, document.folders, document.styles, document.packs) = (applied, folders, styles, packs)
        (document.apps, document.colours, document.images, document.closed) = (apps, colours, images, closed.sorted())
        document.seen = seen.sorted()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            try FileManager.default.createDirectory(at: AppInfo.support, withIntermediateDirectories: true)
            try encoder.encode(document).write(to: file, options: .atomic)
            if isUnsaved { isUnsaved = false; writeNotes() }
            return true
        } catch {
            isUnsaved = true
            message = L("Your icons could not be saved: %@", error.localizedDescription)
            return false
        }
    }

    /// Pictures that something still needs.
    var usedImages: Set<String> { Set(images + (applied.values.map(\.design) + styles.map(\.design) + packs.flatMap(\.designs)).flatMap(\.images)).union(earlier.images) }

    // MARK: Lists

    /// Everything that is known about a place goes to the new one.
    func relocate(_ moved: [String: String], _ new: [String: Moved.Note]) {
        guard !moved.isEmpty || new != notes else { return }
        notes = new
        // After the list itself, which can fail on a full disk.
        defer { writeNotes() }
        if !moved.isEmpty {
            var changed = applied
            let known = moved.filter { applied[$0.key] != nil }
            for old in known.keys { changed[old] = nil }
            IconFile.carry(known)
            for (old, new) in known {
                guard let item = applied[old] else { continue }
                changed[new] = item
                // An app that is not in the usual place any more is only in the list when it is known here.
                if !item.isFolder, !apps.contains(old), !apps.contains(new), old.lowercased() != new.lowercased() { apps.append(new) }
            }
            func places(_ list: [String]) -> [String] { var seen = Set<String>(); return list.map { moved[$0] ?? $0 }.filter { seen.insert($0).inserted } }
            (folders, apps) = (places(folders), places(apps))
            closed = Set(closed.map { moved[$0] ?? $0 })
            waiting.removeAll { moved[$0.path] != nil }
            if moved.keys.contains(where: { earlier.places[$0] != nil }) { earlier.move(moved); writeEarlier() }
            applied = changed
            if save() { IconFile.leave(known) }
        }
    }

    /// Never newer than the list on the disk: after a new start the old places in it could not be found any more.
    private func writeNotes() {
        guard !isUnsaved else { return }
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        try? FileManager.default.createDirectory(at: AppInfo.support, withIntermediateDirectories: true)
        try? encoder.encode(notes).write(to: notesFile, options: .atomic)
    }

    func addFolders(_ urls: [URL]) {
        let known = Set(folders + Target.knownFolders.map(\.path)), new = urls.map(\.standardizedFileURL.path).filter { !known.contains($0) }
        guard !new.isEmpty else { return }
        folders += new
        save()
        note(new)
    }

    /// Where these are now, right when they come in the list: they can be renamed before Ikooniko looks at everything again.
    private func note(_ paths: [String]) {
        for path in paths { notes[path] = Moved.note(path) }
        writeNotes()
    }

    private func writeEarlier() { earlier.trim(); earlier.write(earlierFile) }
    func forgetEarlier(_ design: Design, for path: String) { earlier.remove(design, for: path); writeEarlier() }
    /// These apps are not new any more.
    func see(_ names: some Sequence<String>) {
        let all = seen.union(names)
        if all != seen { seen = all; save() }
    }

    func removeFolder(_ path: String) { folders.removeAll { $0 == path }; dropEarlier(path); save() }
    /// Everything about these folders, also what was kept of them.
    func forget(_ paths: Set<String>) {
        folders.removeAll(where: paths.contains)
        applied = applied.filter { !paths.contains($0.key) }
        notes = notes.filter { !paths.contains($0.key) }
        waiting.removeAll { paths.contains($0.path) }
        if paths.contains(where: { earlier.places[$0] != nil }) { paths.forEach { earlier.forget($0) }; writeEarlier() }
        // Not saved: the next start does it again, so what was kept stays until then.
        guard save() else { return }
        writeNotes()
        for path in paths {
            IconFile.dropBackup(path)
            try? FileManager.default.removeItem(at: Originals.file(path))
            Originals.forget(Target(path: path, name: ""))
        }
    }
    private func dropEarlier(_ path: String) { if earlier.places[path] != nil { earlier.forget(path); writeEarlier() } }
    func addApp(_ path: String) { if !apps.contains(path) { apps.append(path); save(); note([path]) } }
    func removeApp(_ path: String) { apps.removeAll { $0 == path }; dropEarlier(path); save() }
    func addColour(_ hex: String) { if !colours.contains(hex) { colours = Array((colours + [hex]).suffix(27)); save() } }
    func removeColour(_ hex: String) { colours.removeAll { $0 == hex }; save() }
    /// The last one used comes first.
    func addImage(_ name: String) { addImages([name]) }
    func addImages(_ names: [String]) {
        let new = Array((names + images.filter { !names.contains($0) }).prefix(60))
        if new != images { images = new; save() }
    }
    func removeImage(_ name: String) { images.removeAll { $0 == name }; save() }
    @discardableResult func addStyle(_ name: String, _ design: Design, category: String = "") -> UUID {
        let new = SavedStyle(name: name, design: design, category: category)
        styles.insert(new, at: 0)
        save()
        return new.id
    }
    func addStyles(_ new: [SavedStyle]) { if !new.isEmpty { styles.insert(contentsOf: new, at: 0); save() } }
    func changeStyle(_ id: UUID, _ body: (inout SavedStyle) -> Void) {
        guard let index = styles.firstIndex(where: { $0.id == id }) else { return }
        var new = styles[index]
        body(&new)
        if new != styles[index] { styles[index] = new; save() }
    }
    func removeStyle(_ id: UUID) {
        guard let index = styles.firstIndex(where: { $0.id == id }) else { return }
        remember(Removed(item: .style(styles.remove(at: index)), index: index))
    }
    var categories: [String] { Set(styles.map(\.category)).subtracting([""]).sorted { $0.localizedStandardCompare($1) == .orderedAscending } }
    /// The favourites first.
    var favouritesFirst: [SavedStyle] { styles.filter(\.isFavourite) + styles.filter { !$0.isFavourite } }

    /// Things from a backup, next to what is there already.
    func merge(folders: [String], apps: [String], colours: [String], images: [String], styles: [SavedStyle], packs: [Pack]) {
        // Added in one go: with thousands of them, one by one would make the window stand still.
        func new<Item, Key: Hashable>(_ items: [Item], next to: [Item], _ key: (Item) -> Key) -> [Item] {
            var known = Set(to.map(key))
            return items.filter { known.insert(key($0)).inserted }
        }
        let places = (folders: new(folders, next: self.folders) { $0 }, apps: new(apps, next: self.apps) { $0 })
        self.folders += places.folders
        self.apps += places.apps
        self.colours = Array((self.colours + colours.filter { !self.colours.contains($0) }).suffix(27))
        self.images = Array((self.images + images.filter { !self.images.contains($0) }).prefix(60))
        self.styles += new(styles, next: self.styles, \.id)
        self.packs += new(packs, next: self.packs, \.id)
        save()
        note(places.folders + places.apps)
    }
    func addPack(_ pack: Pack) { packs.removeAll { $0.id == pack.id }; packs.insert(pack, at: 0); save() }
    func replacePack(_ pack: Pack) { if let place = packs.firstIndex(where: { $0.id == pack.id }) { packs[place] = pack; save() } }
    /// The files of a downloaded pack stay until the next start, so it can come back whole.
    func removePack(_ id: String) {
        guard let index = packs.firstIndex(where: { $0.id == id }) else { return }
        remember(Removed(item: .pack(packs.remove(at: index)), index: index))
    }
    func changePack(_ pack: Pack) {
        guard let index = packs.firstIndex(where: { $0.id == pack.id }), packs[index] != pack else { return }
        let old = packs[index]
        packs[index] = pack
        remember(Removed(item: .changed(old), index: index))
    }

    private func remember(_ gone: Removed) {
        if !showsRemoved { seenRemoved = removed.count }
        let all = removed + [gone]
        removed = all.suffix(50)
        seenRemoved = max(0, seenRemoved - (all.count - removed.count))
        showsRemoved = true
        save()
    }

    func bringBack(_ gone: Removed) {
        guard let place = removed.lastIndex(of: gone) else { return }
        removed.remove(at: place)
        if place < seenRemoved { seenRemoved -= 1 }
        switch gone.item {
        case .style(let style): if !styles.contains(where: { $0.id == style.id }) { styles.insert(style, at: min(gone.index, styles.count)) }
        // Downloaded again meanwhile: then it is there already.
        case .pack(let pack): if !packs.contains(where: { $0.id == pack.id }) { packs.insert(pack, at: min(gone.index, packs.count)) }
        case .changed(let pack): replacePack(pack)
        }
        // Another one of this page that was removed just now: the button stays for that one.
        if showsRemoved { showsRemoved = removed.dropFirst(seenRemoved).contains { $0.tab == gone.tab } }
        save()
    }

    // MARK: Changing icons

    static func subject(_ target: Target) -> Renderer.Subject { .init(isFolder: target.isFolder) { Originals.image(target, $0) } }

    static func icon(_ design: Design, for target: Target) -> NSImage { icon(design, isFolder: target.isFolder) { Originals.image(target, $0) } }
    private static func icon(_ design: Design, isFolder: Bool, _ original: @escaping (Int) -> CGImage?) -> NSImage {
        IconFile.image([16, 32, 64, 128, 256, 512, 1024].compactMap { pixels in autoreleasepool { Renderer.image(design, for: .init(isFolder: isFolder, original), pixels: pixels) } })
    }

    /// Drawing all sizes takes a while; in the background the window keeps working.
    private static func drawn(_ design: Design, for target: Target) async -> NSImage {
        let file = Originals.saved(target)
        return await Task.detached(priority: .userInitiated) { icon(design, isFolder: target.isFolder) { Originals.image(target, $0, from: file) } }.value
    }

    /// Something has its new icon, or its original back.
    private func record(_ target: Target, _ design: Design?, quietly: Bool = false, isFollowing: Bool = false) {
        // With the wallpaper it can change every day; those are not icons that someone chose.
        earlier.add(isFollowing ? nil : applied[target.path]?.design, for: target.path, now: design)
        // Its first icon, and in no list yet. An older note is about something else that was here.
        if design != nil, applied[target.path] == nil, notes[target.path] == nil || !folders.contains(target.path) && !apps.contains(target.path) { notes[target.path] = Moved.note(target.path) }
        if let design { applied[target.path] = Applied(design: design, bundleID: target.bundleID, isFolder: target.isFolder) } else {
            applied[target.path] = nil
            IconFile.dropBackup(target.path)
            try? FileManager.default.removeItem(at: Originals.file(target.path))
            Originals.forget(target)
        }
        waiting.removeAll { $0 == target }
        Log.add(.change, design == nil ? L("Original icon is back: %@", target.name) : isFollowing ? L("Icon changed by itself: %@", target.name) : quietly ? L("Icon put back after an update: %@", target.name) : L("New icon: %@", target.name), target.path)
    }

    /// Whether someone did in Finder what was asked. `since`: the icon that was there before.
    static func isPasted(_ work: HandWork, since: Date?) -> Bool {
        let now = IconFile.date(work.id)
        // The original can also be an icon that someone gave it before Ikooniko: that one is pasted too.
        return work.design == nil && work.icon == nil ? !IconFile.isSet(work.id) : now != nil && now != since
    }

    func finish(_ work: HandWork) {
        guard let index = byHand.firstIndex(where: { $0.id == work.id }) else { return }
        byHand[index].isDone = true
        if Target.dock().contains(work.id) { suggestsDock = true }
        record(work.target, work.design)
        writeEarlier()
        if save() { writeNotes() }
        IconFile.announce()
    }

    /// Puts designs on their targets; nil brings the original back. Returns what worked.
    @MainActor @discardableResult
    func apply(_ changes: [(target: Target, design: Design?)], quietly: Bool = false, isFollowing: Bool = false) async -> Set<String> {
        // Something else is busy with the same files.
        guard progress == nil else { return [] }
        let changes = changes.filter { !$0.target.isProtected }
            .map { ($0.target, $0.design == .standard(isFolder: $0.target.isFolder) ? nil : $0.design) }
            .filter { $0.1 != nil || applied[$0.0.path] != nil }
        guard !changes.isEmpty else { return [] }
        // First on paper: what cannot be remembered, for example on a full disk, must not be changed.
        do {
            // What was changed before is not on the disk yet, and the new list would take its place.
            if FileManager.default.fileExists(atPath: journal.path), !save() { throw CocoaError(.fileWriteOutOfSpace) }
            let plan = changes.reduce(into: Plan()) { plan, change in if let design = change.1 { plan.icons[change.0.path] = Applied(design: design, bundleID: change.0.bundleID, isFolder: change.0.isFolder) } else { plan.back.append(change.0.path) } }
            try FileManager.default.createDirectory(at: AppInfo.support, withIntermediateDirectories: true)
            try JSONEncoder().encode(plan).write(to: journal, options: .atomic)
        } catch {
            Log.add(.error, "busy.json", error.localizedDescription)
            if !quietly { message = L("Nothing was changed, because Ikooniko cannot save anything now. Is your disk full?") }
            return []
        }
        var done = Set<String>(), failed: [String] = [], stopped: [(target: Target, design: Design?)] = [], cancelled = false
        var jobs: [(job: IconFile.Job, target: Target, design: Design?)] = []
        // In the background nothing may disappear that someone is just reading.
        if !quietly { (message, needsPermission, refused, suggestsDock) = (nil, false, [], false) }
        let wasWaiting = Set(waiting)
        var isStopped = false, hasNewOriginal = false, hand: [HandWork] = []
        progress = (0, changes.count)

        func finish(_ target: Target, _ design: Design?) { record(target, design, quietly: quietly, isFollowing: isFollowing); done.insert(target.path) }

        for (index, change) in changes.enumerated() {
            let (target, design) = change
            // Nobody is there to give a password or permission: it waits until the window is open.
            if quietly, IconFile.needsPassword(target.path) || IconFile.isBlocked(target.path) {
                if !isFollowing, !waiting.contains(target) { waiting.append(target) }
                progress = (index + 1, changes.count)
                continue
            }
            // macOS already said no to one app, so it says no to the others too. Drawing them would only take time.
            if isStopped, !target.isFolder, IconFile.isBlocked(target.path) {
                stopped.append((target, design))
                progress = (index + 1, changes.count)
                continue
            }
            do {
                // The first time, or when an update took the icon away: this is what it looks like by itself.
                if design != nil, applied[target.path] == nil || !IconFile.isSet(target.path) {
                    hasNewOriginal = hasNewOriginal || applied[target.path] != nil
                    // After an update there is no older icon to see any more, but the one that was kept is still the right one.
                    if applied[target.path] == nil { try IconFile.keepBackup(target.path) }
                    Originals.remember(target)
                }
                var icon: NSImage?
                if let design { icon = await Self.drawn(design, for: target) }
                if IconFile.needsPassword(target.path) {
                    if closed.contains(target.path) { hand.append(HandWork(target: target, design: design, icon: icon)) } else { jobs.append((.init(path: target.path, icon: icon), target, design)) }
                } else {
                    if let icon { try IconFile.set(icon, target.path) } else { try IconFile.restore(target.path) }
                    finish(target, design)
                }
            } catch {
                Log.add(.error, L("Could not change the icon of %@", target.name), "\(target.path): \(error.localizedDescription)")
                if target.isFolder { failed.append(target.name) } else { stopped.append((target, design)); isStopped = true }
            }
            progress = (index + 1, changes.count)
            // When Ikooniko stops halfway, it must still know which icons are its own.
            if Date().timeIntervalSince(lastSave) > 1 { save() }
            // Gives the window a moment to show how far it is.
            try? await Task.sleep(nanoseconds: 1_000_000)
        }
        if !jobs.isEmpty {
            if !stopped.isEmpty || IconFile.lacksPermission {
                // Without permission a password does not help, so do not ask for it yet.
                stopped += jobs.map { ($0.target, $0.design) }
            } else if !Self.explainPassword(jobs.map(\.target.name)) { cancelled = true } else {
                do {
                    let wrong = try IconFile.runAsAdministrator(jobs.map(\.job))
                    for (index, job) in jobs.enumerated() {
                        if !wrong.contains(index) { finish(job.target, job.design); continue }
                        closed.insert(job.target.path)
                        hand.append(HandWork(target: job.target, design: job.design, icon: job.job.icon))
                        Log.add(.error, L("macOS only lets Finder change %@", job.target.name), job.target.path)
                    }
                } catch IconFile.Problem.cancelled { cancelled = true } catch {
                    failed += jobs.map(\.target.name)
                    Log.add(.error, L("Changing with a password did not work"), error.localizedDescription)
                }
            }
        }
        progress = nil
        // The pictures in the window are still right, unless an update brought a new original.
        if hasNewOriginal { Pictures.forget() }
        malloc_zone_pressure_relief(nil, 0)
        if !done.isEmpty { writeEarlier() }
        let isSaved = save()
        if isSaved { writeNotes(); try? FileManager.default.removeItem(at: journal) }
        if !failed.isEmpty, !isFollowing {
            message = L("This did not work for: %@", failed.prefix(4).joined(separator: ", ") + (failed.count > 4 ? "…" : ""))
        } else if cancelled { message = Self.cancelled(done: done.count) }
        // Also when a folder failed: this is what someone can do something about.
        if !stopped.isEmpty {
            // One that did not follow the wallpaper still has a good icon.
            if isFollowing {} else if quietly { waiting += stopped.map(\.target).filter { !waiting.contains($0) } } else { (refused, needsPermission) = (stopped, true) }
        }
        // After the permission, not at the same time: one window with one question.
        if stopped.isEmpty, !quietly { byHand = hand } else if !quietly { refused += hand.map { ($0.target, $0.design) } }
        if quietly, !isFollowing { Notices.show(back: done.count, waiting: Set(waiting).subtracting(wasWaiting).count) }
        let dock = Set(Target.dock())
        if !quietly, done.contains(where: dock.contains) { suggestsDock = true }
        if !done.isEmpty { IconFile.announce() }
        return done
    }

    /// What to say when no password was given. Apps that need none can be done already.
    static func cancelled(done: Int) -> String { done == 0 ? IconFile.Problem.cancelled.localizedDescription : L("Changed: %d. Apps that need your password were skipped.", done) }

    /// The window of macOS sounds alarming and does not say what it is for, so Ikooniko tells that first. False: leave these apps alone.
    @MainActor private static func explainPassword(_ names: [String]) -> Bool {
        guard !AppInfo.isTest, AppSettings.shared.values.explainsPassword else { return true }
        let alert = NSAlert()
        alert.messageText = L("macOS is going to ask for your password")
        alert.informativeText = L("It is for: %@", names.prefix(6).joined(separator: ", ") + (names.count > 6 ? "…" : "")) + "\n\n"
            + L("These apps belong to the administrator of your Mac, like most apps from the App Store. Ikooniko only puts an icon on them and never sees your password.") + "\n\n"
            + L("macOS also says that Apple could not check Ikooniko. It says that about every app without a paid Apple account.")
        alert.addButton(withTitle: L("Continue"))
        alert.addButton(withTitle: L("Skip these apps")).keyEquivalent = "\u{1b}"
        alert.showsSuppressionButton = true
        alert.suppressionButton?.title = L("Do not explain this again")
        let goesOn = alert.runModal() == .alertFirstButtonReturn
        if goesOn, alert.suppressionButton?.state == .on { AppSettings.shared.change { $0.explainsPassword = false } }
        return goesOn
    }

    // MARK: After updates

    /// Things that lost their icon, because an update put a new app in the place of the old one.
    var lost: [Target] {
        applied.compactMap { path, item in
            guard FileManager.default.fileExists(atPath: path), !IconFile.isSet(path) else { return nil }
            let url = URL(fileURLWithPath: path)
            let target = item.isFolder ? Target.folder(url) : Target.app(url)
            // Locked by iCloud since then: trying again and again does not help.
            return target.isProtected ? nil : target
        }
    }

    @MainActor func reapply(quietly: Bool = true) async {
        // A folder with the name of another one that was renamed did not lose its icon.
        if self === Library.shared { Studio.shared.follow() }
        let changes = lost.compactMap { target in applied[target.path].map { (target: target, design: Optional($0.design)) } }
        // Meanwhile put back or removed by someone.
        waiting.removeAll { target in !changes.contains { $0.target == target } }
        guard !changes.isEmpty else { return }
        // Something else is busy with icons; after that it is their turn.
        guard progress == nil else { return Watcher.shared.check(after: 5) }
        await apply(changes, quietly: quietly)
    }

    /// Starting again is not enough: the Dock keeps its own pictures of the apps you keep there, also after a restart
    /// of the Mac. Without that file it makes new ones. An app that is there twice goes back to once.
    static func restartDock() {
        // Clicking again while it is still coming back would only make it blink longer.
        guard Date().timeIntervalSince(lastDock) > 4 else { return }
        lastDock = Date()
        guard !AppInfo.isTest else { return }
        let dock = "com.apple.dock" as CFString, recentKey = "recent-apps" as CFString
        if let recent = CFPreferencesCopyAppValue(recentKey, dock) as? [[String: Any]],
           let kept = CFPreferencesCopyAppValue("persistent-apps" as CFString, dock) as? [[String: Any]] {
            let single = Target.withoutDoubles(recent: recent, kept: kept)
            if single.count < recent.count {
                CFPreferencesSetAppValue(recentKey, single as CFArray, dock)
                CFPreferencesAppSynchronize(dock)
            }
        }
        if let caches = userCaches { try? FileManager.default.removeItem(at: caches.appendingPathComponent("com.apple.dock.iconcache")) }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
        process.arguments = ["Dock"]
        shared.suggestsDock = false
        try? process.run()
    }

    private static var lastDock = Date.distantPast

    /// The folder in /var/folders where macOS keeps what it can make again.
    private static var userCaches: URL? {
        var name = [CChar](repeating: 0, count: Int(PATH_MAX))
        guard confstr(_CS_DARWIN_USER_CACHE_DIR, &name, name.count) > 0 else { return nil }
        return URL(fileURLWithPath: String(cString: name), isDirectory: true)
    }
}

/// Notices when apps are updated, also with the window closed. Costs nothing while nothing happens.
final class Watcher {
    static let shared = Watcher()
    private var stream: FSEventStreamRef?
    private var pending: DispatchWorkItem?

    func start() {
        check(after: 3)
        let folders = ["/Applications", FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications").path].filter(FileManager.default.fileExists)
        stream = FSEventStreamCreate(nil, { _, _, _, _, _, _ in Watcher.shared.check(after: 12) }, nil, folders as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 5, FSEventStreamCreateFlags(kFSEventStreamCreateFlagNone))
        // An app from another place is checked when it opens: usually right after its update.
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { [weak self] note in
            guard let path = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleURL?.path, Library.shared.applied[path] != nil else { return }
            self?.check(after: 5)
        }
        guard let stream else { return }
        FSEventStreamSetDispatchQueue(stream, .main)
        FSEventStreamStart(stream)
    }

    /// Waits until it has been quiet for a while: an update takes some time to be copied.
    func check(after seconds: Double) {
        let values = AppSettings.shared.values
        guard values.reapplies || values.joins == .itself, !Library.shared.applied.isEmpty else { return }
        pending?.cancel()
        let work = DispatchWorkItem { Task { @MainActor in
            if AppSettings.shared.values.reapplies { await Library.shared.reapply() }
            await Joining.shared.check()
        } }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }
}
