import AppKit
import Testing
@testable import Ikooniko

/// Whole packs of others. Nothing here uses the internet.
extension IkoonikoTests {
    /// A small pack like those on GitHub: real files, second names, and things that do not belong there.
    private func archive(_ source: OnlinePacks.Source, in home: URL, round: Bool = true) throws -> URL {
        let files = FileManager.default, root = home.appendingPathComponent("pack-1"), apps = root.appendingPathComponent(source.apps[0])
        try files.createDirectory(at: apps, withIntermediateDirectories: true)
        let shape = round ? ##"<circle cx="24" cy="24" r="22" fill="#3060C0"/>"## : ##"<rect x="2" y="2" width="44" height="44" rx="10" fill="#FFFFFF"/>"##
        for index in 0..<60 { try "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"48\" height=\"48\">\(shape)<rect x=\"20\" y=\"20\" width=\"8\" height=\"\(index % 8 + 1)\" fill=\"#FF0000\"/></svg>".write(to: apps.appendingPathComponent("app\(index).svg"), atomically: true, encoding: .utf8) }
        try files.createSymbolicLink(atPath: apps.appendingPathComponent("com.example.Second.svg").path, withDestinationPath: "middle.svg")
        try files.createSymbolicLink(atPath: apps.appendingPathComponent("middle.svg").path, withDestinationPath: "app3.svg")
        try files.createSymbolicLink(atPath: apps.appendingPathComponent("round-and-round.svg").path, withDestinationPath: "round-and-round.svg")
        try files.createSymbolicLink(atPath: apps.appendingPathComponent("outside.svg").path, withDestinationPath: "../../../../../../etc/passwd.svg")
        try "no".write(to: root.appendingPathComponent("run.sh"), atomically: true, encoding: .utf8)
        let file = home.appendingPathComponent("pack.tgz"), process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
        process.arguments = ["-czf", file.path, "-C", home.path, "pack-1"]
        try process.run()
        process.waitUntilExit()
        return file
    }
    private func space() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ikooniko-online-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test @MainActor func onlinePack() async throws {
        let home = try space(), source = try #require(OnlinePacks.all.first { $0.id == "online.numix" })
        defer { try? FileManager.default.removeItem(at: home); OnlinePacks.remove(source.id) }
        try OnlinePacks.unpack(try archive(source, in: home), source)
        let index = try #require(OnlinePacks.index(source.id))
        #expect(index.apps["comexamplesecond"] == index.apps["app3"] && index.apps["app3"] != nil)
        #expect(index.apps["roundandround"] == nil && index.apps["outside"] == nil && index.apps.count == 62)
        #expect(try FileManager.default.contentsOfDirectory(atPath: OnlinePacks.folder(source.id).path).allSatisfy { $0.hasSuffix(".svg") || $0 == "index.json" })

        let known = Target(path: "/x/Whatever.app", name: "Whatever", bundleID: "com.example.second"), other = Target(path: "/System/Applications/Calculator.app", name: "Nothing like it", bundleID: "a.b.c")
        let pack = try await OnlinePacks.pack(source, for: [known, other])
        #expect(pack.icons.count == 1 && pack.design(for: known)?.content == .image && pack.design(for: other) == nil && pack.license == "GPL-3.0")
        // An app that came later.
        let later = Target(path: "/x/App5.app", name: "App5 (Beta)", bundleID: "q.w.e"), more = await OnlinePacks.completed(pack, for: [known, other, later])
        #expect(more.icons.count == 2 && more.design(for: later)?.content == .image)
        // Round pictures, so the others become round too.
        let fitting = Fitting.of(more)
        #expect(fitting.shape == .circle && !fitting.isWhite && fitting.design(for: other).shape == .circle)
        #expect(Renderer.image(fitting.design(for: other), for: Library.subject(other), pixels: 128) != nil)
    }

    @Test @MainActor func fittingOnWhite() async throws {
        let home = try space(), source = try #require(OnlinePacks.all.first { $0.id == "online.numix" })
        defer { try? FileManager.default.removeItem(at: home); OnlinePacks.remove(source.id) }
        try OnlinePacks.unpack(try archive(source, in: home, round: false), source)
        let pack = try await OnlinePacks.pack(source, for: [Target(path: "/x/App1.app", name: "App1"), Target(path: "/x/App2.app", name: "App2")])
        #expect(Fitting.of(pack) == Fitting(shape: .squircle, isWhite: true))
        // Also for a theme that someone made.
        let own = Pack(name: "Own", icons: [.init(appName: "A", design: Design { $0.shape = .hexagon; $0.fill = .solid; $0.colour = "#102030" })])
        #expect(Fitting.of(own).shape == .hexagon && !Fitting.of(own).isWhite)
    }

    @Test func wrongPack() throws {
        let home = try space(), source = OnlinePacks.all[0], file = home.appendingPathComponent("bad.tgz")
        defer { try? FileManager.default.removeItem(at: home) }
        try Data("<html>".utf8).write(to: file)
        #expect(throws: (any Error).self) { try OnlinePacks.unpack(file, source) }
        #expect(OnlinePacks.index(source.id) == nil)
    }

    /// Cut off halfway, as when the connection breaks.
    @Test @MainActor func halfAPack() throws {
        let home = try space(), source = OnlinePacks.all[2], whole = try Data(contentsOf: archive(source, in: home)), file = home.appendingPathComponent("half.tgz")
        defer { try? FileManager.default.removeItem(at: home) }
        try whole.prefix(whole.count / 2).write(to: file)
        #expect(throws: (any Error).self) { try OnlinePacks.unpack(file, source) }
        #expect(OnlinePacks.index(source.id) == nil)
    }

    /// The name of a pack is also the name of a folder. One from a file of someone else must never point to another place.
    @Test @MainActor func namesNeverLeaveTheFolder() throws {
        let files = FileManager.default, precious = AppInfo.support.appendingPathComponent("precious-\(UUID().uuidString)", isDirectory: true)
        try files.createDirectory(at: precious, withIntermediateDirectories: true)
        try files.createDirectory(at: OnlinePacks.folder("online.numix"), withIntermediateDirectories: true)
        defer { try? files.removeItem(at: precious); OnlinePacks.remove("online.numix") }
        Library.shared.removePack("online.numix/../../\(precious.lastPathComponent)")
        #expect(files.fileExists(atPath: precious.path))
        Library.shared.removePack("online.")
        Library.shared.removePack("online./..")
        #expect(files.fileExists(atPath: OnlinePacks.folder("online.numix").path))
        #expect(OnlinePacks.index("online.numix/../..") == nil)
    }

    /// Names that only belong to Ikooniko itself, twice the same, and the ordinary ones.
    @Test @MainActor func packsInABackup() throws {
        let home = try space(), file = home.appendingPathComponent("x.ikobackup"), library = Library.shared
        defer { try? FileManager.default.removeItem(at: home) }
        let look = Looks.packs[0].apps, ids = ["ikooniko.paper", "online.numix/../../..", "online.papirus", "mine", "mine"]
        try PackFile.zip(to: file) { content in
            var backup = Backup()
            backup.packs = ids.map { Pack(id: $0, name: "Fake", apps: look) }
            try JSONEncoder.tidy.encode(backup).write(to: content.appendingPathComponent(Backup.manifest))
        }
        let read = try Backup.read(file), before = library.packs
        #expect(read.packs.count == 5 && read.packs.map(\.id).filter { ids.contains($0) } == ["online.papirus", "mine", "mine"])
        library.merge(folders: ["/a/b", "/a/b"], apps: [], colours: [], images: [], styles: [], packs: read.packs)
        #expect(library.packs.filter { $0.id == "mine" }.count == 1 && library.folders.filter { $0 == "/a/b" }.count == 1)
        library.removeFolder("/a/b")
        for pack in library.packs where !before.contains(pack) { library.removePack(pack.id) }
    }

    @Test func namesOfApps() {
        #expect(OnlinePacks.names("Adobe After Effects 2027", "com.adobe.AfterEffects.application").contains("adobeaftereffect"))
        #expect(OnlinePacks.names("Adobe Photoshop 2027", nil) == ["adobephotoshop"])
        #expect(OnlinePacks.names("Microsoft Excel", "com.microsoft.Excel").contains("msexcel"))
        #expect(OnlinePacks.names("Opera GX", "com.operasoftware.OperaGX").first == "operagx")
        #expect(OnlinePacks.names("T3 Code (Beta)", nil) == ["t3code"])
        #expect(OnlinePacks.names("X", nil).isEmpty)
        // Always one exact version, from one place.
        #expect(OnlinePacks.all.allSatisfy { $0.commit.count == 40 && $0.download.host == "codeload.github.com" })
    }

    @Test @MainActor func askingAboutTheOthers() async throws {
        let studio = Studio.shared, settings = AppSettings.shared
        studio.refresh()
        for _ in 0..<200 where studio.apps.isEmpty { try await Task.sleep(nanoseconds: 50_000_000) }
        let apps = studio.apps.filter { !$0.isProtected }
        guard apps.count > 1 else { return }
        let pack = Pack(name: "One", icons: [.init(bundleID: apps[0].bundleID, appName: apps[0].name, design: Design { $0.shape = .circle; $0.fill = .solid })])
        #expect(!studio.missing(in: pack).isEmpty && studio.missing(in: Looks.packs[0]).isEmpty)
        func start() async throws { studio.start(pack, appliesNow: false); studio.start(pack, appliesNow: false); while studio.isStarting { try await Task.sleep(nanoseconds: 5_000_000) } }
        studio.forgetDrafts()
        settings.change { $0.fills = .ask }
        try await start()
        #expect(studio.question?.missing == studio.missing(in: pack) && studio.pending.isEmpty)
        // On the page where the question is, also when it was started from the menu bar.
        #expect(studio.tab == .themes && studio.packID == pack.id && studio.question?.fitting == Fitting.of(pack))
        studio.question = nil
        settings.change { $0.fills = .leave }
        try await start()
        #expect(studio.question == nil && studio.pending.count == 1)
        studio.forgetDrafts()
        settings.change { $0.fills = .match }
        try await start()
        #expect(studio.pending.count == apps.count && studio.pending.values.allSatisfy { $0.shape == .circle })
        studio.forgetDrafts()
        settings.change { $0.fills = .ask }
    }

    /// The only test that really downloads (3 MB), so only when asked: IKOONIKO_LIVE=1 swift test --filter reallyDownloads
    @Test(.enabled(if: ProcessInfo.processInfo.environment["IKOONIKO_LIVE"] == "1")) @MainActor func reallyDownloads() async throws {
        let online = OnlinePacks.shared, source = OnlinePacks.all[2]
        // The first answer about the network takes a moment.
        try await Task.sleep(nanoseconds: 500_000_000)
        for _ in 0..<10 { online.get(source); online.get(OnlinePacks.all[3]) }
        #expect(online.busy == source.id)
        online.cancel()
        while online.busy != nil { try await Task.sleep(nanoseconds: 20_000_000) }
        #expect(OnlinePacks.index(source.id) == nil && Library.shared.message == nil)
        let start = Date()
        online.get(source)
        while online.busy != nil { try await Task.sleep(nanoseconds: 20_000_000) }
        print("LIVE", Int(Date().timeIntervalSince(start) * 1000), "ms", OnlinePacks.index(source.id)?.apps.count ?? 0, "names")
        #expect(Library.shared.packs.contains { $0.id == source.id })
        Library.shared.removePack(source.id)
        #expect(OnlinePacks.index(source.id) == nil)
    }
}
