import SwiftUI

/// An icon that something had before the one of now, to choose again.
struct Earlier: Codable, Equatable {
    var design: Design
    /// Until when it was used.
    var date = Date()
}

/// The earlier icons of every app and folder, in a file of their own: `library.json` is written while Ikooniko is busy, and has to stay small.
struct EarlierIcons: Equatable {
    /// For one app or folder, and for everything together.
    static let most = 5, mostTogether = 3000
    private(set) var places: [String: [Earlier]] = [:]

    var images: [String] { places.values.joined().flatMap(\.design.images) }

    /// `now`: what it has instead. That one is not an earlier one any more.
    mutating func add(_ old: Design?, for path: String, now: Design?, date: Date = Date()) {
        var list = places[path] ?? []
        if let old, old != now { list.removeAll { $0.design == old }; list.insert(Earlier(design: old, date: date), at: 0) }
        list.removeAll { $0.design == now }
        places[path] = list.isEmpty ? nil : Array(list.prefix(Self.most))
    }

    mutating func remove(_ design: Design, for path: String) {
        places[path]?.removeAll { $0.design == design }
        if places[path]?.isEmpty == true { places[path] = nil }
    }
    mutating func forget(_ path: String) { places[path] = nil }

    mutating func move(_ moved: [String: String]) {
        let known = moved.compactMap { old, new in places[old].map { (new, $0) } }
        for old in moved.keys { places[old] = nil }
        for (new, list) in known { places[new] = list }
    }

    /// The oldest go when there are very many.
    mutating func trim() {
        guard places.values.reduce(0, { $0 + $1.count }) > Self.mostTogether else { return }
        let first = places.values.joined().map(\.date).sorted(by: >)[Self.mostTogether - 1]
        places = places.compactMapValues { list in let kept = list.filter { $0.date >= first }; return kept.isEmpty ? nil : kept }
    }

    static func read(_ file: URL) -> EarlierIcons {
        var icons = EarlierIcons()
        let size = (try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        // Much larger is not ours.
        guard size < 100_000_000, let places = Kept.read([String: [Lenient<Earlier>]].self, file).value else { return icons }
        icons.places = places.mapValues { Array($0.compactMap(\.value).prefix(most)) }.filter { !$0.value.isEmpty }
        return icons
    }

    /// Losing these is a pity, but nothing on the Mac depends on them.
    func write(_ file: URL) {
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(places).write(to: file, options: .atomic)
    }
}

extension Studio {
    /// The earlier icons of one app or folder, without the one it has in the window now.
    func earlier(_ target: Target) -> [Earlier] { (library.earlier.places[target.path] ?? []).filter { $0.design != library.applied[target.path]?.design } }

    /// The last one, to look at first.
    func goBack(_ targets: [Target]) { replace(targets.compactMap { target in earlier(target).first.map { (target, $0.design) } }) }
}

/// "Used before": in the panel, below the buttons for a picture.
struct EarlierPanel<Tile: View>: View {
    let target: Target
    @ObservedObject var studio: Studio
    @ObservedObject var library: Library
    @ViewBuilder let tile: (String, Design, @escaping () -> Void) -> Tile

    var body: some View {
        let targets = studio.changeable
        if targets.count > 1 {
            let count = targets.filter { !studio.earlier($0).isEmpty }.count
            if count > 0 {
                Heading(L("Used before"))
                Button { studio.goBack(targets) } label: { Label(L("Back to their previous icon (%d)", count), systemImage: "clock.arrow.circlepath").frame(maxWidth: .infinity) }.controlSize(.large)
            }
        } else {
            let list = studio.earlier(target)
            if !list.isEmpty {
                Heading(L("Used before"))
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 10) {
                    ForEach(Array(list.enumerated()), id: \.offset) { _, old in
                        tile(old.date.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: NuvikoFamily.isDutch ? "nl" : "en"))), old.design) { studio.replace([(target, old.design)]) }
                            .help(L("You used this icon until %@", old.date.formatted(Date.FormatStyle(date: .long, time: .omitted, locale: Locale(identifier: NuvikoFamily.isDutch ? "nl" : "en")))))
                            .contextMenu { Button(L("Remove")) { library.forgetEarlier(old.design, for: target.path) } }
                    }
                }
            }
        }
    }
}
