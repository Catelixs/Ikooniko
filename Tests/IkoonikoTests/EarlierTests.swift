import AppKit
import Testing
@testable import Ikooniko

/// Earlier icons, new apps that join a theme, examples of packs, and the choice of a screen.
extension IkoonikoTests {
    private func colour(_ hex: String) -> Design { Design { $0.shape = .square; $0.fill = .solid; $0.colour = hex; $0.content = .none } }
    private func place(_ name: String) throws -> Target {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ikooniko-test-\(UUID().uuidString)", isDirectory: true).appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return .folder(url)
    }

    @Test func earlierIconsStayShort() throws {
        var icons = EarlierIcons()
        let all = (0..<8).map { colour("#00000\($0)") }
        icons.add(nil, for: "/a", now: all[0])
        #expect(icons.places.isEmpty)
        for index in 1..<8 { icons.add(all[index - 1], for: "/a", now: all[index]) }
        #expect(icons.places["/a"]?.map(\.design) == [all[6], all[5], all[4], all[3], all[2]])
        // Chosen again: not an earlier one any more, and never twice.
        icons.add(all[7], for: "/a", now: all[5])
        #expect(icons.places["/a"]?.map(\.design) == [all[7], all[6], all[4], all[3], all[2]])
        // Two that change places keep their own.
        icons.add(all[0], for: "/b", now: nil)
        icons.move(["/a": "/b", "/b": "/a"])
        #expect(icons.places["/a"]?.map(\.design) == [all[0]] && icons.places["/b"]?.count == 5)
        icons.remove(all[0], for: "/a")
        #expect(icons.places["/a"] == nil)
        // Very many: the oldest go.
        for index in 0..<(EarlierIcons.mostTogether + 50) { icons.add(all[1], for: "/x\(index)", now: nil, date: Date(timeIntervalSince1970: Double(index))) }
        icons.trim()
        #expect(icons.places["/x0"] == nil && icons.places["/x\(EarlierIcons.mostTogether + 49)"] != nil && icons.places["/b"]?.count == 5)
        #expect(icons.places.values.reduce(0) { $0 + $1.count } == EarlierIcons.mostTogether)

        let home = try place("Files").url, file = home.appendingPathComponent("earlier.json")
        icons.write(file)
        #expect(EarlierIcons.read(file).places.count == icons.places.count)
        try Data("[]".utf8).write(to: file)
        // The copy of the last start takes its place.
        #expect(EarlierIcons.read(file).places.count == icons.places.count && Kept.isRepaired)
        // For the tests after this one.
        Kept.isRepaired = false
        #expect(EarlierIcons.read(home.appendingPathComponent("none.json")).places.isEmpty)
    }

    @Test @MainActor func backToAnEarlierIcon() async throws {
        let target = try place("Before"), library = Library.shared, studio = Studio.shared, red = colour("#FF0000"), green = colour("#00FF00")
        studio.add(folder: target.url)
        await library.apply([(target, red)])
        #expect(studio.earlier(target).isEmpty)
        await library.apply([(target, green)])
        #expect(studio.earlier(target).map(\.design) == [red])
        studio.goBack([target])
        #expect(studio.drafts[target.path] == red && library.applied[target.path]?.design == green)
        await library.apply([(target, red)])
        #expect(studio.earlier(target).map(\.design) == [green])
        // The original is back, and the own icon can still be chosen.
        await library.apply([(target, nil)])
        #expect(!IconFile.isSet(target.path) && studio.earlier(target).map(\.design) == [red, green])
        // Changed by itself: nobody chose that one.
        await library.apply([(target, green)])
        await library.apply([(target, colour("#0000FF"))], quietly: true, isFollowing: true)
        #expect(studio.earlier(target).map(\.design) == [red])
        #expect(EarlierIcons.read(AppInfo.support.appendingPathComponent("earlier.json")).places[target.path]?.count == 1)
        // Its pictures are not thrown away.
        let data = try #require(Bitmap.draw(60, 60) { NSColor.brown.setFill(); $0.fill() }.flatMap(Bitmap.png)), picture = try #require(Images.add(data))
        await library.apply([(target, Design { $0.use(image: picture.name, isCutOut: false) })])
        await library.apply([(target, nil)])
        #expect(library.usedImages.contains(picture.name))
        studio.remove(target)
        #expect(library.earlier.places[target.path] == nil && !library.usedImages.contains(picture.name))
    }

    @Test @MainActor func themeOfTheOthers() {
        let looks = Looks.packs, own = colour("#123456")
        func applied(_ designs: [Design]) -> [String: Applied] { Dictionary(uniqueKeysWithValues: designs.enumerated().map { ("/x/App\($0.offset).app", Applied(design: $0.element, bundleID: "a.b\($0.offset)")) }) }
        let three = [Design](repeating: looks[5].apps!, count: 3)
        #expect(Joining.theme(of: applied(three), in: looks) == .pack(looks[5]))
        #expect(Joining.theme(of: applied(three + [own, own]), in: looks) == .pack(looks[5]))
        // Too few, or mostly made by hand.
        #expect(Joining.theme(of: applied(Array(three.prefix(2))), in: looks) == nil && Joining.theme(of: applied(three + [own, own, own]), in: looks) == nil && Joining.theme(of: [:], in: looks) == nil)
        var soft = own
        soft.match = "wallpaper-soft"
        #expect(Joining.theme(of: applied([soft, soft, soft, own]), in: looks) == .wallpaper("wallpaper-soft"))
        // A downloaded pack: for some apps an icon, for the others a version that goes with it.
        let icons = (0..<3).map { Pack.Entry(bundleID: "a.b\($0)", appName: "App\($0)", design: colour("#00000\($0)")) }, pack = Pack(id: "online.numix", name: "N", icons: icons)
        #expect(Joining.theme(of: applied(icons.map(\.design) + [own, own, own, own]), in: looks + [pack]) == .pack(pack))
    }

    /// Three apps have a theme; a fourth one is installed.
    @Test @MainActor func newAppJoins() async throws {
        let library = Library.shared, joining = Joining.shared, studio = Studio.shared, settings = AppSettings.shared, home = try place("Apps").url, look = Looks.packs[5]
        func app(_ name: String) throws -> Target {
            let url = home.appendingPathComponent(name + ".app"), inside = url.appendingPathComponent("Contents")
            try FileManager.default.createDirectory(at: inside, withIntermediateDirectories: true)
            try PropertyListSerialization.data(fromPropertyList: ["CFBundleIdentifier": "test.joins." + name, "CFBundleIconFile": "x"], format: .xml, options: 0).write(to: inside.appendingPathComponent("Info.plist"))
            return .app(url)
        }
        let old = try ["One", "Two", "Three"].map(app), others = library.applied.filter { !$0.value.isFolder }.keys.map { Target.app(URL(fileURLWithPath: $0)) }
        await library.apply(others.map { ($0, nil) })
        library.see(["test.start"])
        await library.apply(old.map { ($0, look.apps) })
        #expect(old.allSatisfy { library.applied[$0.path] != nil })
        settings.change { $0.joins = .ask }
        await joining.look(old)
        #expect(joining.waiting.isEmpty)

        let new = try app("Four")
        await joining.look(old + [new], mayApply: true)
        #expect(joining.waiting == [Joining.App(target: new, design: look.apps!)] && library.applied[new.path] == nil)
        joining.join()
        #expect(studio.drafts[new.path] == look.apps && joining.waiting.isEmpty)
        studio.forgetDrafts()
        // Answered once is enough.
        await joining.look(old + [new], mayApply: true)
        #expect(joining.waiting.isEmpty)

        // By themselves, but not while the window only reads the list.
        settings.change { $0.joins = .itself }
        let next = try app("Five"), made = try app("Six")
        studio.replace([(made, colour("#ABCDEF"))])
        await joining.look(old + [new, next, made])
        #expect(joining.waiting.map(\.target) == [next] && library.applied[next.path] == nil)
        await joining.look(old + [new, next, made], mayApply: true)
        #expect(library.applied[next.path]?.design == look.apps && library.applied[made.path] == nil && joining.waiting.isEmpty)
        studio.forgetDrafts()

        settings.change { $0.joins = .leave }
        await joining.look(old + [new, next, made, try app("Seven")], mayApply: true)
        #expect(joining.waiting.isEmpty && library.seen.contains("test.joins.Seven"))
        settings.change { $0.joins = .ask }
        await library.apply((old + [next]).map { ($0, nil) })
    }

    @Test func examplesAreTheSameForEverybody() async throws {
        for source in OnlinePacks.all { for name in PackExamples.names {
            let address = PackExamples.address(name, in: source)
            #expect(address.scheme == "https" && address.host == "raw.githubusercontent.com" && address.path.contains(source.commit) && address.path.hasSuffix("/\(name).svg"))
        } }
        // One is missing, one is not a picture, and nothing is left behind.
        let home = try place("Examples").url
        let pictures = await PackExamples.fetch(OnlinePacks.all[0]) { name in
            guard name != "slack" else { return nil }
            let file = home.appendingPathComponent(name)
            try? Data((name == "gimp" ? "no" : "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"48\" height=\"48\"><circle cx=\"24\" cy=\"24\" r=\"22\" fill=\"red\"/></svg>").utf8).write(to: file)
            return file
        }
        #expect(pictures.count == PackExamples.names.count - 2)
        #expect(try FileManager.default.contentsOfDirectory(atPath: home.path).isEmpty)
    }

    /// The only other test that really uses the internet (0.3 MB): IKOONIKO_LIVE=1 swift test --filter reallyGetsExamples
    @Test(.enabled(if: ProcessInfo.processInfo.environment["IKOONIKO_LIVE"] == "1")) @MainActor func reallyGetsExamples() async throws {
        let examples = PackExamples.shared
        try await Task.sleep(nanoseconds: 500_000_000)
        for source in OnlinePacks.all {
            for _ in 0..<5 { examples.get(source) }
            while examples.busy != nil { try await Task.sleep(nanoseconds: 20_000_000) }
            #expect(examples.pictures[source.id]?.count == PackExamples.names.count, "\(source.name)")
        }
    }

    @Test func screensWithOneName() {
        #expect(Backdrop.listed([("a", "Built-in"), ("b", "DELL"), ("c", "DELL")]).map(\.name) == ["Built-in", "DELL (1)", "DELL (2)"])
        #expect(Backdrop.listed([("a", "Built-in")]) == [.init(id: "a", name: "Built-in")])
    }
}
