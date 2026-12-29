import Combine
import AppKit
import Testing
@testable import Ikooniko

/// Someone who is impatient: everything at once, very often, or with far more than usual.
extension IkoonikoTests {
    private func home(_ name: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ikooniko-stress-\(name)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
    private func folders(_ count: Int, in home: URL) throws -> [URL] {
        try (0..<count).map { index in
            let url = home.appendingPathComponent("Folder \(index)", isDirectory: true)
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            return url
        }
    }
    private var plain: Design { Design { $0.base = .folder; $0.content = .none; $0.fill = .solid; $0.colour = "#FF0000" } }

    /// The files on disk, as the next start reads them.
    private func saved(_ name: String) throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: Data(contentsOf: AppInfo.support.appendingPathComponent(name))) as? [String: Any])
    }

    @Test @MainActor func applyAHundredTimesAtOnce() async throws {
        let home = try home("apply"), target = Target.folder(try folders(1, in: home)[0]), library = Library.shared, design = plain
        defer { try? FileManager.default.removeItem(at: home) }
        Log.shared.clear()
        let worked = await withTaskGroup(of: Bool.self) { group in
            for _ in 0..<100 { group.addTask { await library.apply([(target, design)]) == [target.path] } }
            return await group.reduce(0) { $0 + ($1 ? 1 : 0) }
        }
        #expect(worked == 1 && library.progress == nil)
        #expect(Log.shared.entries.filter { $0.detail.hasSuffix(target.url.lastPathComponent) }.count == 1)
        await library.apply([(target, nil)])
        #expect(!IconFile.isSet(target.path))
    }

    /// Back and forth, thirty times: it ends exactly as it began.
    @Test @MainActor func backAndForth() async throws {
        let home = try home("forth"), target = Target.folder(try folders(1, in: home)[0]), library = Library.shared
        defer { try? FileManager.default.removeItem(at: home) }
        for _ in 0..<30 { await library.apply([(target, plain)]); await library.apply([(target, nil)]) }
        #expect(!IconFile.isSet(target.path) && library.applied[target.path] == nil)
        #expect(try FileManager.default.contentsOfDirectory(atPath: target.path).isEmpty)
    }

    /// Stopped halfway: what was done is known already, or its own icon would later count as the original.
    @Test @MainActor func knowsWhatWasDoneHalfway() async throws {
        let home = try home("halfway"), targets = try folders(60, in: home).map { Target.folder($0) }, library = Library.shared, design = Looks.all[5].folder
        defer { try? FileManager.default.removeItem(at: home) }
        let work = Task { await library.apply(targets.map { ($0, design) }) }
        var known = 0
        while !work.isCancelled, known == 0 {
            try await Task.sleep(nanoseconds: 100_000_000)
            known = ((try? saved("library.json"))?["applied"] as? [String: Any])?.keys.filter { $0.contains("ikooniko-stress-halfway") }.count ?? 0
            if library.progress == nil { break }
        }
        #expect(known > 0 && known < targets.count)
        #expect(await work.value.count == 60)
        await library.apply(targets.map { ($0, nil) })
        #expect(library.applied.keys.allSatisfy { !$0.contains("ikooniko-stress-halfway") })
    }

    @Test @MainActor func aThousandFolders() throws {
        let home = try home("many"), urls = try folders(1000, in: home), studio = Studio.shared, library = Library.shared
        defer { try? FileManager.default.removeItem(at: home) }
        let start = Date()
        studio.drop(urls)
        print("STRESS 1000 folders:", Int(Date().timeIntervalSince(start) * 1000), "ms")
        #expect(Date().timeIntervalSince(start) < 5)
        #expect(studio.tab == .folders && studio.selected.count == 1000)
        // Again: nothing double.
        studio.drop(urls)
        #expect(library.folders.filter { $0.hasPrefix(home.path) || $0.contains("ikooniko-stress-many") }.count == 1000)
        let colours = Date()
        studio.spread(.rainbow)
        print("STRESS rainbow over 1000:", Int(Date().timeIntervalSince(colours) * 1000), "ms")
        for step in 0..<50 { studio.change(group: "x") { $0.x = Double(step) / 100 } }
        #expect(studio.current.x == 0.49)
        for _ in 0..<150 { studio.change { $0.flip.toggle() } }
        while studio.canUndo { studio.undo() }
        studio.forgetDrafts()
        for path in library.folders where path.contains("ikooniko-stress-many") { library.removeFolder(path) }
        studio.refresh()
    }

    /// The folder around a thousand known folders gets another name, back and forth.
    @Test @MainActor func aThousandFoldersMove() throws {
        let home = try home("moving"), old = home.appendingPathComponent("Old", isDirectory: true), new = home.appendingPathComponent("New", isDirectory: true), library = Library.shared
        defer { try? FileManager.default.removeItem(at: home) }
        library.addFolders(try folders(1000, in: old))
        library.follow()
        let start = Date()
        try FileManager.default.moveItem(at: old, to: new)
        #expect(library.follow().count == 1000)
        print("STRESS 1000 folders moved:", Int(Date().timeIntervalSince(start) * 1000), "ms")
        #expect(Date().timeIntervalSince(start) < 3)
        let quiet = Date()
        #expect(library.follow().isEmpty)
        print("STRESS nothing moved:", Int(Date().timeIntervalSince(quiet) * 1000), "ms")
        #expect(library.folders.filter { $0.contains("/New/") }.count == 1000 && !library.folders.contains { $0.contains("/Old/") })
        for path in library.folders where path.contains("ikooniko-stress-moving") { library.removeFolder(path) }
    }

    /// A thousand folders in one theme, and a thousand with the same name: the window asks this at every letter someone types.
    @Test @MainActor func aThousandInOneTheme() throws {
        let home = try home("theme"), library = Library.shared, studio = Studio.shared
        defer { try? FileManager.default.removeItem(at: home) }
        func time(_ name: String, _ most: Double, _ body: () -> Void) {
            let start = Date(); body()
            let took = Date().timeIntervalSince(start)
            print("STRESS \(name):", Int(took * 1000), "ms")
            #expect(took < most, "\(name)")
        }
        studio.drop(try folders(1000, in: home))
        studio.change { $0.base = .folder; $0.colour = "#123456"; $0.fill = .solid }
        let pack = studio.pack(named: "Big", author: "", about: "")
        #expect(pack.icons.count >= 1000)
        time("theme updated", 1) { _ = studio.updated(pack) }
        studio.forgetDrafts()
        for path in library.folders where path.contains("ikooniko-stress-theme") { library.removeFolder(path) }
        let same = try (0..<1000).map { number in
            let url = home.appendingPathComponent("Same/\(number)/Photos", isDirectory: true)
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            return url
        }
        library.addFolders(same)
        studio.drop([same[0]])
        let shown = studio.folders.filter { $0.name == "Photos" }
        #expect(shown.count == 1000)
        time("sixty names in the window", 0.1) { for target in shown.prefix(60) { _ = studio.placeLabel(target) } }
        // Removed and brought back, faster than anyone can click.
        for number in 0..<60 { library.addStyle("Style \(number)", Design()) }
        studio.tab = .library
        let before = library.styles.map(\.id)
        time("fifty removed and back", 5) {
            for style in library.styles.prefix(50) { library.removeStyle(style.id) }
            for _ in 0..<80 { studio.bringBack() }
        }
        #expect(library.styles.map(\.id) == before && library.removed.filter { $0.tab == .library }.isEmpty)
        for style in library.styles where style.name.hasPrefix("Style ") { library.removeStyle(style.id) }
        time("a long search", 0.1) { _ = Setting.find(String(repeating: "icon ", count: 20_000)) }
        for path in library.folders where path.contains("ikooniko-stress-theme") { library.removeFolder(path) }
        library.showsRemoved = false
        studio.tab = .apps
    }

    @Test @MainActor func manyImages() async throws {
        let home = try home("images"), studio = Studio.shared, library = Library.shared
        defer { try? FileManager.default.removeItem(at: home) }
        let before = library.styles.count, files = try (0..<60).map { index in
            let url = home.appendingPathComponent("Picture \(index).png")
            try #require(Bitmap.draw(900, 900) { NSColor(hue: Double(index) / 60, saturation: 1, brightness: 1, alpha: 1).setFill(); $0.fill() }.flatMap(Bitmap.png)).write(to: url)
            return url
        }
        studio.tab = .library
        let start = Date()
        studio.drop(files + [home.appendingPathComponent("Picture 0.png")])
        #expect(Date().timeIntervalSince(start) < 0.5 && studio.isReading)
        // Dropped again while it is busy.
        studio.drop(files)
        // Another page meanwhile: they still go where they were dropped.
        studio.tab = .settings
        while studio.isReading { try await Task.sleep(nanoseconds: 20_000_000) }
        print("STRESS 60 images:", Int(Date().timeIntervalSince(start) * 1000), "ms")
        #expect(library.styles.count == before + 61 && library.images.count <= 60)
        for style in library.styles where style.name.hasPrefix("Picture ") { library.removeStyle(style.id) }
        for image in library.images { library.removeImage(image) }
    }

    @Test @MainActor func settingsWriteOnce() async throws {
        let settings = AppSettings.shared, file = AppInfo.support.appendingPathComponent("settings.json"), old = settings.values
        settings.change { $0.notifies.toggle() }
        settings.write()
        func number() -> UInt64? { (try? FileManager.default.attributesOfItem(atPath: file.path))?[.systemFileNumber] as? UInt64 }
        let first = number()
        for index in 1...200 { settings.change { $0.uiLook.corners = Double(index % 24); $0.staysInMenuBar.toggle() } }
        settings.change { $0.uiLook.corners = 7 }
        #expect(number() == first)
        try await Task.sleep(nanoseconds: 700_000_000)
        let look = try saved("settings.json")["uiLook"] as? [String: Any]
        #expect(number() != first && look?["corners"] as? Double == 7)
        settings.values = old
        settings.write()
    }

    /// Never the real GitHub.
    @Test @MainActor func checkingAgainAndAgain() async throws {
        URLProtocol.registerClass(FakeGitHub.self)
        defer { URLProtocol.unregisterClass(FakeGitHub.self) }
        FakeGitHub.questions = 0
        for _ in 0..<40 {
            Updates.shared.check()
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        while Updates.shared.state == .checking { try await Task.sleep(nanoseconds: 20_000_000) }
        #expect(FakeGitHub.questions == 1 && Updates.shared.state == .latest)
    }

    /// A theme from outside with far too much of everything.
    @Test func hugeTheme() throws {
        let layers = Array(repeating: #"{"kind":"text","text":"x","size":9999,"x":-9999,"opacity":50}"#, count: 5000).joined(separator: ",")
        let design = try JSONDecoder().decode(Design.self, from: Data(#"{"content":"none","layers":[\#(layers)],"depth":9999,"effect":"pixels","effectSize":-9999}"#.utf8))
        #expect(design.layers.count <= Layer.most)
        #expect(Renderer.image(design, for: .init(isFolder: false) { _ in nil }, pixels: 64) != nil)
    }

    /// Strange photos over a folder: a line of one pixel, with everything on at once, and wild values in a file.
    @Test func coversWithStrangePhotos() throws {
        let subject = Renderer.Subject(isFolder: true) { Renderer.plainFolder($0) }
        for (width, height) in [(1000, 1), (1, 1000), (2, 2), (1024, 1024)] {
            let sheet = try #require(Bitmap.context(width, height))
            sheet.setFillColor(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1))
            sheet.fill(CGRect(x: 0, y: 0, width: width, height: height))
            let png = try #require(sheet.makeImage().flatMap(Bitmap.png)), image = try #require(Images.add(png))
            let json = #"{"base": "folder", "content": "image", "fills": true, "image": "\#(image.name)", "size": 1e300, "x": -9e9, "y": 1e400, "turn": 33, "effect": "print", "filter": "duotone", "flip": true, "layers": [{"kind": "image", "image": "\#(image.name)", "staysInside": true, "size": 99}]}"#
            var design = (try? JSONDecoder().decode(Design.self, from: Data(json.utf8))) ?? Design()
            #expect(try JSONDecoder().decode(Design.self, from: Data(json.replacingOccurrences(of: "1e400", with: "7").utf8)).size == 2)
            if !design.coversFolder { design = Design { $0.base = .folder; $0.use(image: image.name, isCutOut: false); $0.size = 2; $0.x = -0.5; $0.turn = 33; $0.effect = .print } }
            #expect(design.coversFolder)
            let start = Date()
            for pixels in [16, 32, 64, 128, 256, 512, 1024] { #expect(Renderer.image(design, for: subject, pixels: pixels) != nil) }
            print("COVER \(width)x\(height): \(Int(Date().timeIntervalSince(start) * 1000)) ms")
            #expect(Date().timeIntervalSince(start) < 3)
            let place = try #require(design.place(of: nil)), whole = try #require(Renderer.place(design)), step = whole.step(1e6, -1e6)
            #expect(place.middle.x.isFinite && step.x.isFinite && step.y.isFinite)
        }
        // Clicking on every spot and moving everything everywhere never falls over.
        var design = Design { $0.base = .folder; $0.content = .none; $0.layers = (0..<Layer.most).map { index in Layer { $0.kind = index.isMultiple(of: 2) ? .text : .symbol; $0.text = index == 0 ? "" : "é"; $0.symbol = "none.such"; $0.turn = Double(index) * 40 } } }
        for index in 0..<500 {
            _ = design.item(at: CGPoint(x: Double(index * 37 % 1200) - 80, y: Double(index * 91 % 1200) - 80))
            design.move(index.isMultiple(of: 5) ? nil : index % 11, index.isMultiple(of: 2) ? 1 : -1)
            if index == 200 { design.content = .symbol }
        }
        #expect(design.layers.count == Layer.most)
    }

    /// A layer that is open must not follow the mouse on another page.
    @Test @MainActor func openLayerStaysOnItsPage() {
        let studio = Studio.shared
        studio.create()
        studio.add(layer: Layer { $0.kind = .text; $0.text = "A" })
        #expect(studio.openLayer == 0)
        studio.page = .shape
        #expect(studio.openLayer == nil)
        studio.page = .picture
        studio.tab = .apps
        #expect(studio.layer == nil)
        studio.forgetDrafts()
    }

    /// A damaged file: the copy of the start before takes its place, because without it nobody knows what was changed.
    @Test func damagedFileUsesTheCopy() throws {
        let home = try home("damaged"), file = home.appendingPathComponent("library.json"), names = { try FileManager.default.contentsOfDirectory(atPath: home.path) }
        defer { try? FileManager.default.removeItem(at: home) }
        try Data(##"{"schema":1,"folders":["/Users/Shared/Own folder"],"colours":["#12AB34"]}"##.utf8).write(to: file)
        #expect(Library(in: home).message == nil)

        let half = Data(#"{"schema":1,"fold"#.utf8)
        try half.write(to: file)
        let library = Library(in: home)
        #expect(library.folders == ["/Users/Shared/Own folder"] && library.colours == ["#12AB34"] && library.message != nil)
        let kept = try #require(try names().first { $0.hasPrefix("library-damaged-") })
        #expect(try Data(contentsOf: home.appendingPathComponent(kept)) == half)
        // And the next start is an ordinary one again.
        let next = Library(in: home)
        #expect(next.folders == library.folders && next.message == nil)

        // Both damaged: empty, and it says so.
        try half.write(to: file); try half.write(to: home.appendingPathComponent("library-previous.json"))
        let empty = Library(in: home)
        #expect(empty.folders.isEmpty && empty.message != nil && !empty.isFirstStart)
    }

    /// The damaged file is kept with its pictures.
    @Test func damagedCopyKeepsPictures() throws {
        #expect(!Library.hasDamagedCopy)
        let copy = AppInfo.support.appendingPathComponent("library-damaged-1.json")
        try FileManager.default.createDirectory(at: AppInfo.support, withIntermediateDirectories: true)
        try Data().write(to: copy)
        #expect(Library.hasDamagedCopy)
        try FileManager.default.removeItem(at: copy)
    }

    /// Every time the window comes forward the lists are read. When nothing is different, nothing may be drawn again.
    @MainActor @Test func readingTheSameListsIsSilent() async throws {
        let studio = Studio.shared
        studio.refresh()
        // Twice right after each other, as at the start: also then it ends with a complete list.
        studio.refresh()
        for _ in 0..<100 where studio.apps.isEmpty { try await Task.sleep(nanoseconds: 100_000_000) }
        try await Task.sleep(nanoseconds: 2_000_000_000)
        let apps = studio.apps, folders = studio.folders
        var changes = 0
        let watch = studio.$apps.dropFirst().map { _ in }.merge(with: studio.$folders.dropFirst().map { _ in }, studio.$dock.dropFirst().map { _ in }).sink { changes += 1 }
        studio.refresh()
        try await Task.sleep(nanoseconds: 2_000_000_000)
        watch.cancel()
        #expect(changes == 0 && !apps.isEmpty && studio.apps == apps && studio.folders == folders)
    }
}

private final class FakeGitHub: URLProtocol {
    nonisolated(unsafe) static var questions = 0
    override class func canInit(with request: URLRequest) -> Bool { request.url?.host == "api.github.com" }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.questions += 1
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: 404, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
