import AppKit

/// A few pictures out of a pack, to see what it looks like before the whole pack is fetched. Only after a click, and always
/// the same ones, so they say nothing about the apps on this Mac. They are never kept on disk.
@MainActor final class PackExamples: ObservableObject {
    static let shared = PackExamples()
    /// Apps that many people know, and that every pack in the list has as a file of its own.
    nonisolated static let names = ["firefox", "google-chrome", "discord", "telegram", "slack", "vlc", "blender", "gimp"]
    /// The largest one is 21 KB.
    private static let most: Int64 = 300_000

    @Published private(set) var pictures: [String: [NSImage]] = [:]
    @Published private(set) var busy: String?

    nonisolated static func address(_ name: String, in source: OnlinePacks.Source) -> URL {
        URL(string: "https://raw.githubusercontent.com/\(source.repository)/\(source.commit)/\(source.apps[0])/\(name).svg")!
    }

    func get(_ source: OnlinePacks.Source) {
        guard busy == nil, pictures[source.id] == nil, NuvikoOnline.shared.isOnline else { return }
        busy = source.id
        // Very slow internet: then the ones that are there by then, or none.
        let end = Date().addingTimeInterval(30)
        Task {
            defer { busy = nil }
            let found = await Self.fetch(source) { name in
                var request = URLRequest(url: Self.address(name, in: source), timeoutInterval: 20)
                request.setValue("Ikooniko", forHTTPHeaderField: "User-Agent")
                let left = end.timeIntervalSinceNow
                return left > 0 ? try? await Download.file(request, most: Self.most, seconds: left) : nil
            }
            // One that is missing is no problem.
            if found.count >= 3 { pictures[source.id] = found } else {
                Log.add(.error, L("The examples could not be fetched. Try again later."), source.name)
                Library.shared.message = L("The examples could not be fetched. Try again later.")
            }
        }
    }

    /// Two at the same time: each drawing gets a careful Ikooniko of its own.
    nonisolated static func fetch(_ source: OnlinePacks.Source, _ get: @escaping @Sendable (String) async -> URL?) async -> [NSImage] {
        await withTaskGroup(of: [(Int, CGImage)].self) { group in
            for worker in 0..<2 {
                group.addTask {
                    var mine: [(Int, CGImage)] = []
                    for index in stride(from: worker, to: names.count, by: 2) {
                        guard let file = await get(names[index]) else { continue }
                        defer { try? FileManager.default.removeItem(at: file) }
                        if let image = Drawing.image(file), let small = Bitmap.draw(96, 96, { NSImage(cgImage: image, size: .zero).draw(in: $0) }) { mine.append((index, small)) }
                    }
                    return mine
                }
            }
            var all: [(Int, CGImage)] = []
            for await some in group { all += some }
            return all.sorted { $0.0 < $1.0 }.map { NSImage(cgImage: $0.1, size: NSSize(width: 48, height: 48)) }
        }
    }
}
