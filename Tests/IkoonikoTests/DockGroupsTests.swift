import AppKit
import Testing
@testable import Ikooniko

/// Groups of Dockiko: the message, the folder, a new name, and a group that is removed.
extension IkoonikoTests {
    private func group(_ name: String, _ id: String = UUID().uuidString) throws -> (id: String, home: URL, folder: URL) {
        let home = DockGroups.root.appendingPathComponent(id, isDirectory: true), folder = home.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return (id, home, folder)
    }
    private func plain(_ hex: String) -> Design { Design { $0.base = .folder; $0.content = .none; $0.fill = .solid; $0.colour = hex } }

    @Test func findsTheFolderOfAGroup() throws {
        let files = FileManager.default, one = try group("Work"), other = try group("Other")
        defer { for home in [one.home, other.home] { try? files.removeItem(at: home) } }
        #expect(DockGroups.folder(one.id)?.path == one.folder.path)
        // Not how Dockiko writes it, a way out, and something unknown.
        for id in [one.id.lowercased(), "", "..", "../" + one.id, one.id + "/", one.id + "/Work", "{\(one.id)}", one.id + "\n", UUID().uuidString] { #expect(DockGroups.folder(id) == nil, "\(id)") }
        // Hidden things and files do not count.
        try Data().write(to: one.home.appendingPathComponent(".DS_Store"))
        try Data().write(to: one.home.appendingPathComponent("A file"))
        #expect(DockGroups.folder(one.id)?.path == one.folder.path)
        // Never through a link, wherever it is.
        let links = try group("Real"), linked = UUID().uuidString
        defer { try? files.removeItem(at: links.home); try? files.removeItem(at: DockGroups.root.appendingPathComponent(linked)) }
        try files.removeItem(at: links.folder)
        try files.createSymbolicLink(at: links.folder, withDestinationURL: one.folder)
        try files.createSymbolicLink(at: DockGroups.root.appendingPathComponent(linked), withDestinationURL: one.home)
        #expect(DockGroups.folder(links.id) == nil && DockGroups.folder(linked) == nil)
        let root = AppInfo.support.appendingPathComponent("Linked/Groups")
        try files.createDirectory(at: root.deletingLastPathComponent(), withIntermediateDirectories: true)
        defer { try? files.removeItem(at: root.deletingLastPathComponent()) }
        try files.createSymbolicLink(at: root, withDestinationURL: DockGroups.root)
        #expect(DockGroups.folder(one.id, in: root) == nil)
        // A second one: the one with an icon.
        let second = one.home.appendingPathComponent("Zed")
        try files.createDirectory(at: second, withIntermediateDirectories: true)
        #expect(DockGroups.folder(one.id)?.path == one.folder.path)
        try IconFile.set(NSImage(size: NSSize(width: 32, height: 32), flipped: false) { NSColor.red.setFill(); $0.fill(); return true }, second.path)
        #expect(DockGroups.folder(one.id)?.path == second.path)
    }

    /// Many messages at once: the first counts, and the two kinds do not mix.
    @Test @MainActor func hearsAGroup() async throws {
        let name = Notification.Name("io.github.catelixs.ikooniko.test-\(UUID().uuidString)"), id = UUID().uuidString
        var heard: [String] = []
        let link = OpenLink(name, isValid: DockGroups.isID) { heard.append($0) }
        func post(_ id: String) { DistributedNotificationCenter.default().postNotificationName(name, object: id, userInfo: nil, deliverImmediately: true) }
        for wrong in ["com.apple.Safari", id.lowercased(), "/" + id] { post(wrong) }
        post(id)
        for _ in 0..<50 { post(UUID().uuidString) }
        for _ in 0..<100 where heard.isEmpty { try await Task.sleep(for: .milliseconds(50)) }
        try await Task.sleep(for: .milliseconds(300))
        #expect(heard == [id])
        withExtendedLifetime(link) {}
    }

    @Test @MainActor func aGroupThatIsRemoved() async throws {
        let files = FileManager.default, library = Library.shared, studio = Studio.shared
        // A name like an app is still a folder.
        let one = try group("Tools.app"), stays = try group("Stays")
        defer { for home in [one.home, stays.home] { try? files.removeItem(at: home) } }
        studio.forgetDrafts()
        studio.add(folder: try #require(DockGroups.folder(one.id)))
        #expect(studio.tab == .folders && studio.selection == [one.folder.standardizedFileURL.path] && studio.drafts.isEmpty && !IconFile.isSet(one.folder.path))
        studio.add(folder: stays.folder)
        await library.apply([(.folder(one.folder), plain("#FF0000")), (.folder(stays.folder), plain("#FF0000"))])
        await library.apply([(.folder(one.folder), plain("#00FF00"))])

        // Another name in Dockiko: the same folder.
        let new = one.home.appendingPathComponent("Games")
        try files.moveItem(at: one.folder, to: new)
        studio.follow()
        let path = new.standardizedFileURL.path
        #expect(library.applied[path] != nil && library.folders.contains(path) && !library.earlier.places[path, default: []].isEmpty)
        let original = Originals.file(path)
        try Data([1]).write(to: original)

        // Only the folder is gone, not the group: Dockiko makes it again.
        studio.replace([(.folder(new), plain("#0000FF"))])
        try files.removeItem(at: new)
        studio.follow()
        #expect(library.applied[path] != nil && studio.drafts[path] != nil)

        // The group is gone.
        library.message = nil
        try files.removeItem(at: one.home)
        studio.follow()
        #expect(library.applied[path] == nil && !library.folders.contains(path) && library.earlier.places[path] == nil && library.notes[path] == nil)
        #expect(!files.fileExists(atPath: original.path) && studio.target(path) == nil && !studio.selection.contains(path))
        #expect(studio.drafts[path] == nil && library.message == nil)
        studio.undo()
        #expect(studio.drafts[path] == nil)
        #expect(library.applied[stays.folder.standardizedFileURL.path] != nil)
        let saved = Library()
        #expect(saved.applied[path] == nil && !saved.folders.contains(path))
        // An ordinary folder that is gone is not forgotten: it can be on a disk that comes back.
        #expect(!DockGroups.isGone("/Volumes/Away/Folder") && !DockGroups.isGone(DockGroups.root.path + "/x/y"))
        await library.apply([(.folder(stays.folder), nil)])
        library.removeFolder(stays.folder.standardizedFileURL.path)
        studio.forgetDrafts()
    }

    /// The code of a group is never shown, and something stays chosen.
    @Test @MainActor func groupsWithTheSameName() throws {
        let files = FileManager.default, library = Library.shared, studio = Studio.shared, one = try group("Games"), two = try group("Games"), own = AppInfo.support.appendingPathComponent("Mine/Games")
        try files.createDirectory(at: own, withIntermediateDirectories: true)
        defer { for place in [one.home, two.home, own.deletingLastPathComponent()] { try? files.removeItem(at: place) } }
        studio.forgetDrafts()
        for folder in [own, two.folder, one.folder] { studio.add(folder: folder) }
        let first = try #require(studio.target(one.folder.standardizedFileURL.path)), other = try #require(studio.target(own.standardizedFileURL.path))
        #expect(first.place == "Dockiko" && studio.placeLabel(first) == "Dockiko" && studio.placeLabel(other) == "Mine")
        studio.change { $0 = plain("#FF0000") }
        #expect(studio.selection == [first.path] && studio.drafts[first.path] != nil && studio.canUndo)
        try files.removeItem(at: one.home)
        studio.follow()
        #expect(studio.selection.count == 1 && studio.selection != [first.path] && studio.selected.count == 1 && !studio.canUndo)
        for folder in [own, two.folder] { library.removeFolder(folder.standardizedFileURL.path) }
        studio.refresh()
    }

    @Test @MainActor func aThousandGroupsGone() throws {
        let library = Library.shared, studio = Studio.shared, groups = try (0..<1000).map { try group("Group \($0)") }
        defer { for one in groups { try? FileManager.default.removeItem(at: one.home) } }
        let before = library.folders
        library.addFolders(groups.map(\.folder))
        for one in groups { try FileManager.default.removeItem(at: one.home) }
        let start = Date()
        studio.follow()
        print("STRESS 1000 groups gone:", Int(Date().timeIntervalSince(start) * 1000), "ms")
        #expect(Date().timeIntervalSince(start) < 3 && library.folders == before)
    }
}
