import AppKit
import Testing
@testable import Ikooniko

/// Things that move right after they were added or changed, or while something goes wrong.
extension IkoonikoTests {
    private func home() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ikooniko-test-places-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
    private func folder(_ name: String, in home: URL) throws -> Target {
        let url = home.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return .folder(url)
    }
    private func app(_ name: String, in home: URL) throws -> Target {
        let url = home.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: url.appendingPathComponent("Contents"), withIntermediateDirectories: true)
        return .app(url)
    }
    private func plain(_ hex: String) -> Design { Design { $0.base = .folder; $0.content = .none; $0.fill = .solid; $0.colour = hex } }
    private func icon(_ path: String) throws -> Data { try Data(contentsOf: URL(fileURLWithPath: path).appendingPathComponent(IconFile.name + "/..namedfork/rsrc")) }

    /// Renamed before Ikooniko looked at the places again.
    @Test @MainActor func movedRightAfterAdding() async throws {
        let home = try home(), library = Library.shared, studio = Studio.shared, files = FileManager.default
        defer { try? files.removeItem(at: home) }
        // Added and changed.
        let first = try folder("First", in: home), firstNow = home.appendingPathComponent("First now")
        studio.add(folder: first.url)
        await library.apply([(first, plain("#FF0000"))])
        try files.moveItem(at: first.url, to: firstNow)
        studio.follow()
        #expect(library.applied[firstNow.path] != nil && library.applied[first.path] == nil && library.folders.contains(firstNow.path))
        // The folders inside.
        let around = try folder("Around", in: home), inside = try folder("Around/Inside", in: home), insideNow = home.appendingPathComponent("Around/Inside now")
        studio.add(folder: around.url)
        studio.addSubfolders(of: around)
        try files.moveItem(at: inside.url, to: insideNow)
        studio.follow()
        #expect(library.folders.contains(insideNow.path) && !library.folders.contains(inside.path))
        // An app that got its first icon.
        let tool = try app("Tool.app", in: home), toolNow = home.appendingPathComponent("Tool now.app")
        await library.apply([(tool, plain("#00FF00"))])
        try files.moveItem(at: tool.url, to: toolNow)
        studio.follow(isSure: true)
        #expect(library.applied[toolNow.path] != nil && library.applied[tool.path] == nil)
        // Removed from the list, and later another folder with that name: the note is about the new one.
        library.removeFolder(insideNow.path)
        let away = home.appendingPathComponent("Away")
        try files.moveItem(at: insideNow, to: away)
        try files.createDirectory(at: insideNow, withIntermediateDirectories: true)
        studio.addSubfolders(of: around)
        studio.follow()
        #expect(library.folders.contains(insideNow.path) && !library.folders.contains(away.path))
        studio.forgetDrafts()
        await library.apply([(.folder(firstNow), nil), (.app(toolNow), nil)])
        for path in library.folders where path.hasPrefix(home.path) { library.removeFolder(path) }
        for path in library.apps where path.hasPrefix(home.path) { library.removeApp(path) }
    }

    /// Only the capitals in the name of an app changed. Its own icon from before Ikooniko still comes back.
    @Test @MainActor func otherCapitalsInAnApp() async throws {
        let home = try home(), library = Library.shared, studio = Studio.shared
        defer { try? FileManager.default.removeItem(at: home) }
        let old = try app("Foo.app", in: home), new = home.appendingPathComponent("FOO.app")
        try IconFile.set(Library.icon(plain("#00FF00"), for: old), old.path)
        let own = try icon(old.path)
        await library.apply([(old, plain("#FF0000"))])
        studio.follow()
        try FileManager.default.moveItem(at: old.url, to: new)
        studio.follow()
        #expect(library.applied[new.path] != nil && library.applied[old.path] == nil && studio.earlier(.app(new)).isEmpty)
        // It was found by itself, so it is not one that someone added to the list.
        #expect(!library.apps.contains(new.path))
        await library.apply([(.app(new), plain("#0000FF"))])
        await library.apply([(.app(new), nil)])
        #expect(try icon(new.path) == own)
        #expect(library.follow().isEmpty)
        library.removeApp(new.path)
    }

    /// Stopped right after someone's own icon was back, or in the middle of that.
    @Test @MainActor func picksUpWhenAnOwnIconWasBack() async throws {
        for step in 0..<3 {
            let home = try home(), target = try folder("Own", in: home), paper = home.appendingPathComponent("busy.json"), library = Library(in: home)
            defer { try? FileManager.default.removeItem(at: home) }
            try IconFile.set(Library.icon(plain("#00FF00"), for: target), target.path)
            let own = try icon(target.path)
            await library.apply([(target, plain("#FF0000"))])
            // 0: nothing happened yet. 1: all done. 2: the file is there, but macOS does not know yet.
            if step > 0 { try IconFile.restore(target.path) }
            if step == 2 {
                var bytes = IconFile.information(target.path)
                bytes[8] &= ~0x04
                #expect(setxattr(target.path, IconFile.attribute, bytes, 32, 0, 0) == 0)
            }
            try JSONEncoder().encode(Library.Plan(back: [target.path])).write(to: paper)
            let after = Library(in: home)
            #expect((after.applied[target.path] != nil) == (step == 0), "step \(step)")
            #expect((IconFile.backup(target.path) != nil) == (step == 0), "step \(step)")
            #expect(try IconFile.isSet(target.path) && (icon(target.path) == own) == (step > 0), "step \(step)")
            IconFile.dropBackup(target.path)
        }
    }

    /// Two removed: the button for undo stays for the second one. What someone said OK to does not come back.
    @Test @MainActor func undoStaysForTheNext() {
        let library = Library.shared, studio = Studio.shared, found = Set(library.styles.map(\.id))
        while let old = library.removed.last { library.bringBack(old) }
        studio.tab = .library
        let ids = ["C", "B", "A"].map { library.addStyle($0, plain("#FF0000")) }
        library.removeStyle(ids[0])
        library.showsRemoved = false
        library.removeStyle(ids[1]); library.removeStyle(ids[2])
        studio.bringBack()
        #expect(library.showsRemoved && library.styles.contains { $0.id == ids[2] })
        studio.bringBack()
        #expect(!library.showsRemoved && library.styles.contains { $0.id == ids[1] } && !library.styles.contains { $0.id == ids[0] })
        // With ⌘Z that one can still come back, and the line stays away.
        studio.bringBack()
        #expect(!library.showsRemoved && library.styles.contains { $0.id == ids[0] })
        while let old = library.removed.last { library.bringBack(old) }
        for style in library.styles where !found.contains(style.id) { library.removeStyle(style.id) }
        library.showsRemoved = false
        studio.tab = .apps
    }

    /// The list cannot be saved while a folder moves: after a new start it is still found.
    @Test @MainActor func movedOnAFullDisk() async throws {
        let home = try home(), file = home.appendingPathComponent("library.json"), target = try folder("Before", in: home), new = home.appendingPathComponent("After"), last = home.appendingPathComponent("Last")
        func lock(_ on: Bool) throws { try FileManager.default.setAttributes([.immutable: on], ofItemAtPath: file.path) }
        defer { try? lock(false); try? FileManager.default.removeItem(at: home) }
        let library = Library(in: home)
        library.addFolders([target.url])
        await library.apply([(target, plain("#FF0000"))])
        library.follow()
        try lock(true)
        try FileManager.default.moveItem(at: target.url, to: new)
        #expect(library.follow() == [target.path: new.path])
        // Looking again changes nothing about that.
        library.follow()
        try lock(false)
        let again = Library(in: home)
        #expect(again.follow() == [target.path: new.path] && again.applied[new.path] != nil && again.folders == [new.path])
        // And when saving works again later, the notes go along.
        try lock(true)
        try FileManager.default.moveItem(at: new, to: last)
        #expect(again.follow().count == 1)
        try lock(false)
        #expect(again.save() && Library(in: home).notes == again.notes && again.notes[last.path] != nil)
        await again.apply([(.folder(last), nil)])
    }

    /// Folders and apps out of a backup, renamed before Ikooniko looked at the places again.
    @Test @MainActor func movedRightAfterABackup() throws {
        let home = try home(), library = Library.shared, files = FileManager.default
        defer { try? files.removeItem(at: home) }
        let place = try folder("Back", in: home), tool = try app("Back.app", in: home), gone = home.appendingPathComponent("Gone").path
        let placeNow = home.appendingPathComponent("Back now"), toolNow = home.appendingPathComponent("Back now.app")
        library.merge(folders: [place.path, gone], apps: [tool.path], colours: [], images: [], styles: [], packs: [])
        #expect(library.notes[gone] == nil)
        try files.moveItem(at: place.url, to: placeNow)
        try files.moveItem(at: tool.url, to: toolNow)
        library.follow(isSure: true)
        #expect(library.folders.contains(placeNow.path) && !library.folders.contains(place.path))
        #expect(library.apps.contains(toolNow.path) && !library.apps.contains(tool.path))
        for path in library.folders where path.hasPrefix(home.path) { library.removeFolder(path) }
        for path in library.apps where path.hasPrefix(home.path) { library.removeApp(path) }
    }

    /// Which screen counts is about this Mac: a backup of another one leaves it alone.
    @Test @MainActor func backupKeepsTheScreen() throws {
        let settings = AppSettings.shared, before = settings.values
        defer { settings.change { $0 = before } }
        settings.change { $0.screen = "HERE" }
        var backup = Backup()
        backup.settings.screen = "ELSEWHERE"
        backup.settings.joins = .leave
        Studio.shared.read(backup)
        #expect(settings.values.screen == "HERE" && settings.values.joins == .leave)
    }
}
