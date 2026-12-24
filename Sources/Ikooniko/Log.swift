import Foundation

/// What Ikooniko changed and what went wrong, to look back at in Developer Mode. It stays on this Mac and is never sent.
/// Paths in the home folder are written with "~", so a shared report does not show the name of the account.
final class Log: ObservableObject {
    static let shared = Log()

    enum Kind: String, Codable { case change, error, info }

    struct Entry: Codable, Identifiable, Equatable {
        var id = UUID()
        var date = Date()
        let kind: Kind
        let message: String
        var detail = ""

        var line: String { "\(Log.stamp.string(from: date)) [\(kind.rawValue)] \(message)\(detail.isEmpty ? "" : " | \(detail)")" }
    }

    static let stamp: DateFormatter = {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return format
    }()

    /// The newest first.
    @Published private(set) var entries: [Entry]
    private var saving: DispatchWorkItem?
    private static let limit = 500
    private static let file = AppInfo.support.appendingPathComponent("history.json")

    private init() {
        entries = (Kept.read([Lenient<Entry>].self, Self.file).value ?? []).compactMap(\.value)
    }

    static func add(_ kind: Kind, _ message: String, _ detail: String = "") {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let entry = Entry(kind: kind, message: message, detail: String(detail.replacingOccurrences(of: home, with: "~").prefix(1000)))
        if kind == .error { NSLog("%@", entry.line) }
        shared.entries = Array(([entry] + shared.entries).prefix(limit))
        shared.saving?.cancel()
        let work = DispatchWorkItem { shared.write() }
        shared.saving = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: work)
    }

    func write() {
        guard saving != nil else { return }
        saving?.cancel()
        saving = nil
        try? FileManager.default.createDirectory(at: AppInfo.support, withIntermediateDirectories: true)
        try? JSONEncoder().encode(entries).write(to: Self.file, options: .atomic)
    }

    func clear() {
        entries = []
        try? FileManager.default.removeItem(at: Self.file)
    }
}
