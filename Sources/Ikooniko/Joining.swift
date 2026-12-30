import AppKit
import Combine

/// Apps that were installed after someone chose a theme. They can get the same style: after a click, or by themselves.
@MainActor final class Joining: ObservableObject {
    enum Way: String, Codable, CaseIterable {
        case ask, itself, leave
        var title: String {
            switch self {
            case .ask: return L("Ask first")
            case .itself: return L("Join by themselves")
            case .leave: return L("Leave them as they are")
            }
        }
    }

    /// What most of someone's apps have.
    enum Theme: Equatable {
        case pack(Pack)
        /// One of the ideas of Match wallpaper.
        case wallpaper(String)
    }

    struct App: Equatable { let target: Target; let design: Design }

    static let shared = Joining()
    /// New apps that could join, for the line at the bottom of the window.
    @Published private(set) var waiting: [App] = []
    private let library = Library.shared
    private var isLooking = false
    /// Did not work once; not again before the next start.
    private var refused = Set<String>()

    static func key(_ app: Target) -> String { app.bundleID ?? app.path }

    /// Nil when there is no theme that a new app could belong to: a few icons made by hand are not a theme.
    static func theme(of applied: [String: Applied], in packs: [Pack]) -> Theme? {
        // Enough to know, also with very many.
        let items = applied.filter { !$0.value.isFolder }.sorted { $0.key < $1.key }.prefix(80)
        guard items.count >= 3 else { return nil }
        let matched = Dictionary(grouping: items.map(\.value.design.match).filter { !$0.isEmpty }) { $0 }.mapValues(\.count)
        if let best = matched.max(by: { ($0.value, $1.key) < ($1.value, $0.key) }), best.value >= 3, best.value * 2 > items.count { return .wallpaper(best.key) }
        let targets = items.map { path, item in (Target(path: path, name: URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent, bundleID: item.bundleID), item.design) }
        var best: (pack: Pack, count: Int)?
        for pack in packs {
            let count = targets.filter { pack.design(for: $0.0) == $0.1 }.count
            // A pack with an icon for certain apps only: the others got a version that goes with it, or were left out.
            guard count >= 3, count * (pack.apps == nil ? 4 : 2) > items.count, count > best?.count ?? 0 else { continue }
            best = (pack, count)
        }
        return best.map { .pack($0.pack) }
    }

    /// `apps`: everything on this Mac now. `mayApply`: a moment at which nothing is still being copied.
    func look(_ apps: [Target], mayApply: Bool = false) async {
        guard !isLooking, library.progress == nil else { if mayApply { Watcher.shared.check(after: 5) }; return }
        guard !apps.isEmpty else { return }
        isLooking = true
        defer { isLooking = false }
        let usual = apps.filter { !$0.isProtected && !$0.isHelper }
        // The first time everything is known.
        if library.seen.isEmpty { return library.see(usual.map(Self.key)) }
        let new = usual.filter { !library.seen.contains(Self.key($0)) }, way = AppSettings.shared.values.joins
        // Someone gave it an icon already.
        let fresh = new.filter { library.applied[$0.path] == nil && Studio.shared.drafts[$0.path] == nil }
        library.see(new.filter { !fresh.contains($0) }.map(Self.key))
        guard !fresh.isEmpty, way != .leave, let theme = Self.theme(of: library.applied, in: library.packs + Looks.packs) else {
            library.see(fresh.map(Self.key))
            return set([])
        }
        // The colours of the wallpaper may still be on their way; the next look has them.
        if case .wallpaper = theme, Backdrop.shared.looks.isEmpty { return }
        let found = await designs(theme, for: fresh)
        // Nothing in the theme for it.
        library.see(fresh.filter { app in !found.contains { $0.target == app } }.map(Self.key))
        guard way == .itself, mayApply, !AppInfo.wasReplaced else { return set(found) }
        let now = found.filter { !refused.contains($0.target.path) && Studio.shared.drafts[$0.target.path] == nil && library.applied[$0.target.path] == nil }
        let done = await library.apply(now.map { ($0.target, Optional($0.design)) }, quietly: true, isFollowing: true)
        // Those that need a password are skipped, and can be asked about.
        refused.formUnion(now.map(\.target.path).filter { !done.contains($0) && !IconFile.needsPassword($0) && !IconFile.isBlocked($0) })
        library.see(found.map(\.target).filter { done.contains($0.path) }.map(Self.key))
        set(found.filter { !done.contains($0.target.path) })
        if !done.isDisjoint(with: Target.dock()) { Library.restartDock() }
    }

    #if DEBUG
    /// For pictures of the window.
    func pretend(_ apps: [App]) { waiting = apps }
    #endif

    private func set(_ new: [App]) { if waiting != new { waiting = new } }

    private func designs(_ theme: Theme, for apps: [Target]) async -> [App] {
        switch theme {
        case .wallpaper(let id): return apps.compactMap { app in Backdrop.shared.ideas(for: app).first { $0.match == id }.map { App(target: app, design: $0) } }
        case .pack(let pack):
            let full = await OnlinePacks.completed(pack, for: apps)
            if full != pack { library.replacePack(full) }
            // Someone said that apps which are not in a pack stay as they are.
            let isLeft = AppSettings.shared.values.fills == .leave || apps.allSatisfy { full.design(for: $0) != nil }
            let fitting = isLeft ? nil : await Task.detached(priority: .utility) { Fitting.of(full) }.value
            return apps.compactMap { app in (full.design(for: app) ?? fitting?.design(for: app)).map { App(target: app, design: $0) } }
        }
    }

    /// Also without a window: reads the list of apps itself.
    func check() async {
        guard AppSettings.shared.values.joins == .itself, !library.applied.isEmpty else { return }
        // Match wallpaper needs its colours, also without a window.
        if Backdrop.shared.looks.isEmpty, library.applied.values.contains(where: { !$0.design.match.isEmpty }) {
            Backdrop.shared.refresh()
            try? await Task.sleep(nanoseconds: 3_000_000_000)
        }
        let more = library.apps
        await look(await Task.detached(priority: .utility) { Target.apps(more) }.value, mayApply: true)
    }

    /// Puts them in the window to look at; Apply puts them on the Mac.
    func join() {
        let studio = Studio.shared, apps = waiting.filter { studio.drafts[$0.target.path] == nil && library.applied[$0.target.path] == nil }
        dismiss()
        guard !apps.isEmpty else { return }
        studio.replace(apps.map { ($0.target, $0.design) })
        (studio.tab, studio.query, studio.filter) = (.apps, "", .changed)
        if let first = apps.first { studio.choose(first.target) }
    }

    /// Not asked again about these.
    func dismiss() {
        library.see(waiting.map { Self.key($0.target) })
        set([])
    }
}
