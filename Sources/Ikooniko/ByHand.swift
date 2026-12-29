import Combine
import SwiftUI

/// An app that macOS lets nobody but Finder change, also not with a password: Ikooniko prepares everything, someone pastes it.
struct HandWork: Identifiable {
    let target: Target
    /// Nil: the original has to come back.
    let design: Design?
    /// What to paste. For an original that is the icon someone gave it before Ikooniko; nil when there was none.
    let icon: NSImage?
    var isDone = false
    var id: String { target.path }

    init(target: Target, design: Design?, icon: NSImage? = nil, isDone: Bool = false) {
        (self.target, self.design, self.isDone) = (target, design, isDone)
        self.icon = icon ?? (design == nil ? IconFile.older(target.path) : nil)
    }
}

extension IconFile {
    /// The icon someone gave it before Ikooniko, as a picture. Drawn at once, because the file it comes from goes away again.
    static func older(_ path: String) -> NSImage? {
        guard let file = backup(path) else { return nil }
        let files = FileManager.default, place = files.temporaryDirectory.appendingPathComponent("Ikooniko-\(UUID().uuidString)", isDirectory: true)
        defer { try? files.removeItem(at: place) }
        do {
            try files.createDirectory(at: place, withIntermediateDirectories: true)
            try files.copyItem(at: file, to: place.appendingPathComponent(name))
        } catch { return nil }
        var bytes = [UInt8](repeating: 0, count: 32)
        bytes[8] = 0x04
        guard setxattr(place.path, attribute, bytes, 32, 0, 0) == 0 else { return nil }
        let icon = NSWorkspace.shared.icon(forFile: place.path)
        return image([16, 32, 64, 128, 256, 512, 1024].compactMap { side in Bitmap.draw(side, side) { icon.draw(in: $0) } })
    }

    /// When the icon of its own was made. Nil without one.
    static func date(_ path: String) -> Date? {
        guard isSet(path) else { return nil }
        let file = URL(fileURLWithPath: path).appendingPathComponent(name).path
        return (try? FileManager.default.attributesOfItem(atPath: file))?[.modificationDate] as? Date
    }

    /// The Info window of Finder.
    static func showInfo(_ path: String) {
        let board = NSPasteboard(name: .init("ikooniko-info"))
        board.clearContents()
        board.setPropertyList([path], forType: .init("NSFilenamesPboardType"))
        if !NSPerformService("Finder/Show Info", board) { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)]) }
    }

    /// Closes only the Info window of this app, and leaves others alone. The first time macOS asks whether Ikooniko may
    /// control Finder; without that the window just stays open.
    static func closeInfo(_ path: String, then done: @escaping () -> Void) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", closing, path]
        (process.standardOutput, process.standardError) = (FileHandle.nullDevice, FileHandle.nullDevice)
        process.terminationHandler = { _ in DispatchQueue.main.async(execute: done) }
        do { try process.run() } catch { done() }
    }

    private static let closing = """
    on run argv
        with timeout of 120 seconds
            tell application "Finder"
                set wanted to (POSIX file (item 1 of argv)) as alias
                repeat with n from (count of information windows) to 1 by -1
                    try
                        if ((item of information window n) as alias) is wanted then close information window n
                    end try
                end repeat
            end tell
        end timeout
    end run
    """

    static func copy(_ icon: NSImage) {
        let board = NSPasteboard.general, item = NSPasteboardItem()
        board.clearContents()
        if let data = icon.tiffRepresentation { item.setData(data, forType: .tiff) }
        board.writeObjects([item])
    }
}

/// One app after another, with only two things to do for each.
struct ByHandSheet: View {
    @ObservedObject var studio: Studio
    @ObservedObject var library: Library
    @Environment(\.style) private var style
    /// The one that is being done, and since when.
    @Local private var current: String?
    @Local private var before: Date?
    private let clock = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        let list = library.byHand, done = list.filter(\.isDone).count
        VStack(alignment: .leading, spacing: 14) {
            Text(done == list.count ? L("All done!") : L("macOS protects these apps extra")).font(.system(size: 18, weight: .bold))
            Text(L("Your permission and password are fine. But macOS only lets Finder change these apps. Ikooniko prepares each icon, you only paste it."))
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 8) {
                step(1, L("Click Start next to an app. Its Info window opens."))
                step(2, L("Click the small icon at the top left of that window, so it gets a border."))
                step(3, L("Press ⌘V, or ⌫ when it says so next to the app. macOS can ask for your password."))
            }
            ScrollView {
                LazyVStack(spacing: 4) { ForEach(list) { row($0) } }
            }
            .frame(height: min(280, Double(list.count) * 48))
            HStack {
                if done < list.count { Button(L("Leave these apps as they are")) { studio.leave(list.filter { !$0.isDone }.map(\.target)) }.help(L("Their changes go away; the icon stays as it is now")) }
                Button(L("More help")) { GuideWindow.shared.open("paste") }
                Spacer()
                Button(done == list.count ? L("Close") : L("Later")) { library.byHand = [] }.keyboardShortcut(.cancelAction)
            }
            .controlSize(.large)
        }
        .padding(24).frame(width: 520)
        .onReceive(clock) { _ in look() }
    }

    private func row(_ work: HandWork) -> some View {
        let isRemoval = work.design == nil && work.icon == nil
        return HStack(spacing: 10) {
            Image(nsImage: work.design == nil ? work.icon ?? Pictures.icon(.standard(isFolder: work.target.isFolder), for: work.target, points: 64) : Pictures.icon(work.design!, for: work.target, points: 64)).resizable().frame(width: 34, height: 34)
            Text(work.target.name).lineLimit(1)
            Spacer()
            if work.isDone { Label(L("Done"), systemImage: "checkmark.circle.fill").foregroundColor(.green) } else {
                if current == work.id { ProgressView().controlSize(.small); Text(isRemoval ? L("Press ⌫ now") : L("Paste it now")).foregroundColor(.secondary) }
                // After one is done, Return starts the next.
                if current == nil, work.id == library.byHand.first(where: { !$0.isDone })?.id { Button(L("Start")) { start(work) }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction) } else {
                    Button(current == work.id ? L("Open again") : L("Start")) { start(work) }
                }
            }
        }
        .padding(.horizontal, 10).frame(height: 44)
        .background(RoundedRectangle(cornerRadius: 10).fill(current == work.id ? style.accentColor.opacity(0.18) : Color.primary.opacity(0.05)))
    }

    private func step(_ number: Int, _ text: String) -> some View { StepRow(number: number) { Text(text).fixedSize(horizontal: false, vertical: true) } }

    private func start(_ work: HandWork) {
        if current != work.id { (current, before) = (work.id, IconFile.date(work.id)) }
        if let icon = work.icon { IconFile.copy(icon) }
        IconFile.showInfo(work.id)
    }

    /// Sees by itself that it worked.
    private func look() {
        guard let current, let work = library.byHand.first(where: { $0.id == current && !$0.isDone }), Library.isPasted(work, since: before) else { return }
        self.current = nil
        studio.finished(work)
        // Finder first gets a moment to finish the icon.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { IconFile.closeInfo(work.id) { NSApp.activate(ignoringOtherApps: true) } }
    }
}
