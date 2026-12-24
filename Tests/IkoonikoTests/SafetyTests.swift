import AppKit
import Network
import Testing
@testable import Ikooniko

/// Files of someone with bad intentions, and what happens when Ikooniko or the Mac stops in the middle of something.
extension IkoonikoTests {
    private func space() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ikooniko-test-safe-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
    private func theme(_ json: String, _ place: URL) throws -> URL {
        let file = place.appendingPathComponent("\(UUID().uuidString).iko")
        try PackFile.zip(to: file) { try Data(json.utf8).write(to: $0.appendingPathComponent(PackFile.manifest)) }
        return file
    }
    private var blue: Design { Design { $0.base = .folder; $0.content = .none; $0.fill = .solid; $0.colour = "#0000FF" } }

    /// Two kilobytes that ask for a hundred million shapes: drawing that would never end. Written in every way that a check beforehand could miss.
    @Test func drawingsThatNeverEnd() throws {
        let place = try space(), head = ##"<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="100" height="100">"##
        defer { try? FileManager.default.removeItem(at: place) }
        func add(_ body: String) throws -> Bool { let file = place.appendingPathComponent("x.svg"); try Data((head + body + "</svg>").utf8).write(to: file); return Images.add(file) != nil }
        // Built piece by piece: older Swift versions give up on one long sum.
        func bomb(_ link: (Int) -> String) -> String {
            var text = ##"<defs><g id="a0"><rect width="50" height="50"/></g>"##
            for step in 1...9 { text += "<g id=\"a\(step)\">"; text += String(repeating: link(step - 1), count: 10); text += "</g>" }
            text += "</defs>"
            text += link(9)
            return text
        }
        var patterns = "<style>"
        for step in 0...8 { patterns += ".c\(step){fill:url(#p\(step))}" }
        patterns += ##"</style><defs><pattern id="p0" width="1" height="1"><rect width="1" height="1"/></pattern>"##
        for step in 1...8 {
            patterns += ##"<pattern id="p\##(step)" width="5" height="5" patternUnits="userSpaceOnUse">"##
            patterns += String(repeating: ##"<rect width="5" height="5" class="c\##(step - 1)"/>"##, count: 10)
            patterns += "</pattern>"
        }
        patterns += ##"</defs><rect width="99" height="99" class="c8"/>"##
        for body in [bomb { ##"<use xlink:href="#a\##($0)"/>"## }, bomb { ##"<use xlink:href=" #a\##($0)"/>"## }, patterns] {
            let began = Date()
            #expect(try !add(body) && Date().timeIntervalSince(began) < 14)
        }
        #expect(try add(##"<defs><linearGradient id="g"/><g id="s"><rect width="9" height="9"/></g></defs><use xlink:href="#s"/><rect fill="url(#g)" width="50" height="50"/>"##))
    }

    /// One letter with a million accents, and three thousand times the same very large picture.
    @Test func themesThatLookSmall() throws {
        let place = try space()
        defer { try? FileManager.default.removeItem(at: place) }
        let long = "a" + String(repeating: "\u{301}", count: 1_000_000)
        let pack = try PackFile.read(theme(#"{"format":1,"id":"\#(long)","name":"\#(long)","about":"\#(long)","apps":{"content":"text","text":"\#(long)"},"icons":[{"appName":"\#(long)","design":{"content":"text"}}]}"#, place))
        #expect(pack.name.utf8.count < 3000 && pack.id.utf8.count < 4000 && pack.about.utf8.count < 13_000)
        let text: Int = pack.apps?.text.utf8.count ?? 0, appName: Int = pack.icons.first?.appName?.utf8.count ?? 0
        #expect(text < 400 && appName < 9000)
        // Real letters stay whole.
        #expect("👨‍👩‍👧‍👦🏴󠁧󠁢󠁥󠁮󠁧󠁿é".cut(3) == "👨‍👩‍👧‍👦🏴󠁧󠁢󠁥󠁮󠁧󠁿é" && "abc".cut(2) == "ab")
        let file = place.appendingPathComponent("many.iko"), icons = (0..<3000).map { #"{"appName":"\#($0)","design":{"content":"image","image":"big.png"}}"# }.joined(separator: ",")
        try PackFile.zip(to: file) { folder in
            try Data(#"{"format":1,"name":"x","icons":[\#(icons)]}"#.utf8).write(to: folder.appendingPathComponent(PackFile.manifest))
            try #require(Bitmap.draw(6000, 6000) { NSColor.red.setFill(); $0.fill() }.flatMap(Bitmap.png)).write(to: folder.appendingPathComponent("big.png"))
        }
        let began = Date()
        #expect(try PackFile.read(file).icons.count == 3000 && Date().timeIntervalSince(began) < 6)
    }

    @Test func themesWithFarTooMuch() throws {
        let place = try space()
        defer { try? FileManager.default.removeItem(at: place) }
        let icons = (0..<100_000).map { #"{"bundleID":"a.\#($0)","design":{"content":"text"}}"# }.joined(separator: ","), began = Date()
        let pack = try PackFile.read(theme(#"{"format":1,"id":"\#(String(repeating: "q", count: 100_000))","name":"x","apps":{"content":"symbol","symbol":"\#(String(repeating: "s", count: 100_000))"},"icons":[\#(icons)]}"#, place))
        #expect(pack.icons.count == 3000 && pack.id.count == 100 && pack.apps?.symbol.count == 100 && Date().timeIntervalSince(began) < 3)
        // One wrong item does not take the others along.
        #expect(try PackFile.read(theme(#"{"format":1,"name":"x","icons":[4,{"appName":"A","design":{"content":"text"}}]}"#, place)).icons.count == 1)
    }

    /// Every list on its own is not too long, but all of them together are.
    @Test func backupsWithFarTooMuch() throws {
        let place = try space(), file = place.appendingPathComponent("x.ikobackup"), began = Date()
        defer { try? FileManager.default.removeItem(at: place) }
        let icons = [String](repeating: #"{"appName":"a","design":{}}"#, count: 2500).joined(separator: ",")
        func write(_ packs: Int) throws {
            let all = (0..<packs).map { #"{"format":1,"id":"p\#($0)","name":"x","icons":[\#(icons)]}"# }.joined(separator: ",")
            try PackFile.zip(to: file) { try Data(#"{"format":1,"packs":[\#(all)]}"#.utf8).write(to: $0.appendingPathComponent(Backup.manifest)) }
        }
        try write(200)
        #expect(throws: PackFile.Problem.self) { try Backup.read(file) }
        try write(4)
        #expect(try Backup.read(file).packs.map(\.icons.count) == [2500, 2500, 2500, 2500] && Date().timeIntervalSince(began) < 20)
    }

    /// One server that never stops sending, and one that sends a little now and then.
    @Test @MainActor func downloadsWithoutAnEnd() async throws {
        for (piece, pause) in [(1_000_000, 0.0), (10, 0.1)] {
            let server = try NWListener(using: .tcp, on: .any)
            server.newConnectionHandler = { line in
                line.start(queue: .global())
                func more() { line.send(content: Data(count: piece), completion: .contentProcessed { error in if error == nil { DispatchQueue.global().asyncAfter(deadline: .now() + pause, execute: more) } }) }
                line.send(content: Data("HTTP/1.1 200 OK\r\nConnection: close\r\n\r\n".utf8), completion: .contentProcessed { _ in more() })
            }
            server.start(queue: .global())
            defer { server.cancel() }
            while server.port == nil || server.port == .any { try await Task.sleep(nanoseconds: 10_000_000) }
            let began = Date(), url = try #require(URL(string: "http://127.0.0.1:\(server.port!.rawValue)/x"))
            await #expect(throws: (any Error).self) { try await Download.file(URLRequest(url: url), most: 50_000_000, seconds: 2) }
            #expect(Date().timeIntervalSince(began) < 6)
        }
    }

    /// A zip that says it is small.
    @Test func zipThatLies() throws {
        let place = try space(), file = place.appendingPathComponent("bomb.iko")
        defer { try? FileManager.default.removeItem(at: place) }
        try PackFile.zip(to: file) { folder in
            try Data(#"{"format":1,"name":"x","apps":{"content":"text"}}"#.utf8).write(to: folder.appendingPathComponent(PackFile.manifest))
            let zeros = folder.appendingPathComponent("zeros")
            _ = FileManager.default.createFile(atPath: zeros.path, contents: nil)
            try FileHandle(forWritingTo: zeros).truncate(atOffset: 900_000_000)
        }
        var bytes = try Data(contentsOf: file)
        // In the list at the end of the zip: the size after unpacking.
        var at = bytes.startIndex
        while let next = bytes.range(of: Data([0x50, 0x4B, 1, 2]), in: at..<bytes.endIndex) { bytes.replaceSubrange((next.lowerBound + 24)..<(next.lowerBound + 28), with: [100, 0, 0, 0]); at = next.upperBound }
        try bytes.write(to: file)
        #expect(throws: PackFile.Problem.self) { try PackFile.read(file) }
    }

    @Test func updatesOnlyFromGitHub() {
        func answer(_ url: String, _ size: Int = 5) -> Data { Data(#"{"tag_name":"v9.0.0","assets":[{"name":"Ikooniko.dmg","size":\#(size),"browser_download_url":"\#(url)","digest":"sha256:00"}]}"#.utf8) }
        let ours = "https://github.com/\(AppInfo.repository)/releases/download/v9.0.0/Ikooniko.dmg"
        #expect(Updater.release(from: answer(ours)) != nil && Updater.release(from: answer(ours.replacingOccurrences(of: "catelixs", with: "Catelixs"))) != nil)
        let others = ["https://github.com/someone/Ikooniko/releases/download/v9/Ikooniko.dmg", "https://github.com/catelixs/Ikooniko/releases/download/../../../../x/y.dmg", "https://github.com/catelixs/Ikooniko/releases/download/%2e%2e/%2e%2e/x.dmg",
                      "https://a@github.com/catelixs/Ikooniko/releases/download/v9/Ikooniko.dmg", "https://github.com:8443/catelixs/Ikooniko/releases/download/v9/Ikooniko.dmg", "https://github.com/catelixs/Ikooniko/raw/main/Ikooniko.dmg"]
        for url in others + ["http://github.com/x", "https://github.com.example.org/x", "file:///tmp/x", "https://example.org/github.com"] { #expect(Updater.release(from: answer(url)) == nil, "\(url)") }
        #expect(Updater.release(from: answer(ours, 900_000_000)) == nil)
    }

    /// Signed by someone else, or by nobody: with the right name it is still not an update.
    @Test func updatesOnlyFromTheMaker() throws {
        let place = try space(), copy = place.appendingPathComponent("Ikooniko.app")
        defer { try? FileManager.default.removeItem(at: place) }
        #expect(!Updater.isGenuine(URL(fileURLWithPath: "/System/Applications/Calculator.app")))
        try FileManager.default.copyItem(at: URL(fileURLWithPath: "/System/Applications/Calculator.app"), to: copy)
        let sign = Process()
        sign.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        sign.arguments = ["--force", "--deep", "--sign", "-", "--identifier", AppInfo.bundleID, copy.path]
        sign.standardError = FileHandle.nullDevice
        try sign.run()
        sign.waitUntilExit()
        #expect(sign.terminationStatus == 0 && !Updater.isGenuine(copy))
    }

    /// Gone or damaged: the copy takes its place, and the damaged one stays.
    @Test func everyFileHeals() throws {
        let place = try space(), file = place.appendingPathComponent("settings.json")
        defer { try? FileManager.default.removeItem(at: place); Kept.isRepaired = false }
        #expect(Kept.read([String: Int].self, file).value == nil && !Kept.read([String: Int].self, file).wasDamaged)
        try Data(#"{"a":1}"#.utf8).write(to: file)
        #expect(Kept.read([String: Int].self, file).value == ["a": 1] && !Kept.isRepaired)
        for damage in [Data(), Data("{".utf8), Data([0xFF, 0, 0xFE])] {
            try damage.write(to: file)
            let read = Kept.read([String: Int].self, file)
            #expect(read.value == ["a": 1] && read.wasDamaged && Kept.isRepaired && !Kept.read([String: Int].self, file).wasDamaged)
        }
        try FileManager.default.removeItem(at: file)
        #expect(Kept.read([String: Int].self, file).value == ["a": 1])
        #expect(try FileManager.default.contentsOfDirectory(atPath: place.path).contains { $0.hasPrefix("settings-damaged-") })
    }

    /// A crash right after an icon was put on something, before that was written down.
    @Test @MainActor func picksUpAfterACrash() throws {
        let place = try space(), changed = place.appendingPathComponent("Changed"), untouched = place.appendingPathComponent("Untouched"), older = place.appendingPathComponent("Older")
        defer { try? FileManager.default.removeItem(at: place) }
        for folder in [changed, untouched, older] { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        // Someone's own icon from long before.
        try IconFile.set(Library.icon(blue, for: .folder(older)), older.path)
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -5000)], ofItemAtPath: older.appendingPathComponent(IconFile.name).path)
        let plan = [changed, untouched, older].reduce(into: Library.Plan()) { $0.icons[$1.path] = Applied(design: blue, isFolder: true) }
        try JSONEncoder().encode(plan).write(to: place.appendingPathComponent("busy.json"))
        try IconFile.set(Library.icon(blue, for: .folder(changed)), changed.path)
        #expect(Set(Library(in: place).applied.keys) == [changed.path])
        #expect(!FileManager.default.fileExists(atPath: place.appendingPathComponent("busy.json").path) && Library(in: place).applied.count == 1)
        // Stopped while icons went back: what is back already stays back, and the other one is still known.
        try IconFile.restore(changed.path)
        try JSONEncoder().encode(Library.Plan(back: [changed.path, older.path])).write(to: place.appendingPathComponent("busy.json"))
        let after = Library(in: place)
        #expect(after.applied.isEmpty && after.lost.isEmpty)
        try IconFile.set(Library.icon(blue, for: .folder(changed)), changed.path)
        try JSONEncoder().encode(plan).write(to: place.appendingPathComponent("busy.json"))
        #expect(Library(in: place).applied.count == 1)
        // Damaged too: nothing happens.
        try Data("{".utf8).write(to: place.appendingPathComponent("busy.json"))
        #expect(Library(in: place).applied.count == 1)
    }

    /// The disk is still full at the next start: the list of what was changed stays until it is really saved.
    @Test @MainActor func picksUpAgainOnAFullDisk() async throws {
        let place = try space(), file = place.appendingPathComponent("library.json"), first = place.appendingPathComponent("First"), second = place.appendingPathComponent("Second")
        func lock(_ on: Bool) throws { try FileManager.default.setAttributes([.immutable: on], ofItemAtPath: file.path) }
        defer { try? lock(false); try? FileManager.default.removeItem(at: place) }
        for folder in [first, second] { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        let library = Library(in: place)
        #expect(library.save())
        try lock(true)
        await library.apply([(.folder(first), blue)])
        #expect(IconFile.isSet(first.path) && library.applied.count == 1)
        // Nothing new as long as the first one is not on the disk.
        let done = await library.apply([(.folder(second), blue)])
        #expect(done.isEmpty && !IconFile.isSet(second.path))
        for _ in 0..<2 { #expect(Library(in: place).applied.count == 1) }
        try lock(false)
        #expect(Library(in: place).applied.count == 1 && Library(in: place).applied.count == 1)
        #expect(!FileManager.default.fileExists(atPath: place.appendingPathComponent("busy.json").path))
    }

    /// What cannot be written down, is not changed either.
    @Test @MainActor func nothingChangesWithoutPaper() async throws {
        let place = try space(), target = Target.folder(place), paper = AppInfo.support.appendingPathComponent("busy.json")
        defer { try? FileManager.default.removeItem(at: place); try? FileManager.default.removeItem(at: paper) }
        // A folder in the place of the file, so writing fails like on a full disk.
        try FileManager.default.createDirectory(at: paper.appendingPathComponent("x"), withIntermediateDirectories: true)
        let done = await Library.shared.apply([(target, blue)])
        #expect(done.isEmpty && !IconFile.isSet(target.path) && Library.shared.progress == nil && Library.shared.message != nil)
        try FileManager.default.removeItem(at: paper)
        Library.shared.message = nil
        let again = await Library.shared.apply([(target, blue)])
        #expect(again.count == 1 && !FileManager.default.fileExists(atPath: paper.path))
        await Library.shared.apply([(target, nil)])
    }

    @Test func leftoversGoAway() throws {
        let place = try space(), old = place.appendingPathComponent("Ikooniko-Update-1/disk"), new = place.appendingPathComponent("Ikooniko-Pack-2"), other = place.appendingPathComponent("Other")
        defer { try? FileManager.default.removeItem(at: place) }
        for folder in [old, new, other] { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        for folder in [old.deletingLastPathComponent(), other] { try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -9000)], ofItemAtPath: folder.path) }
        Leftovers.clean(place)
        #expect(try Set(FileManager.default.contentsOfDirectory(atPath: place.path)) == ["Ikooniko-Pack-2", "Other"])
    }

    /// A folder of someone else, with a link in the place where the icon goes: the file it points to stays as it is.
    @Test @MainActor func iconThatIsALink() async throws {
        let place = try space(), folder = place.appendingPathComponent("Folder"), precious = place.appendingPathComponent("precious.txt"), icon = folder.appendingPathComponent(IconFile.name)
        defer { try? FileManager.default.removeItem(at: place) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("precious".utf8).write(to: precious)
        try FileManager.default.createSymbolicLink(at: icon, withDestinationURL: precious)
        func attributes() -> Int { listxattr(precious.path, nil, 0, 0) }
        let before = attributes()
        await Library.shared.apply([(.folder(folder), blue)])
        #expect(try Data(contentsOf: precious) == Data("precious".utf8) && attributes() == before)
        await Library.shared.apply([(.folder(folder), nil)])
        #expect(try Data(contentsOf: precious) == Data("precious".utf8))
        Library.shared.message = nil
    }
}
