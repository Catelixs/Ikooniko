import AppKit
import Combine

/// Icons that change by themselves, with the wallpaper or with light and dark. Off until someone chooses it, and only for
/// icons that are matched or have one of the two themes: what someone made by hand is never touched.
final class Follow {
    enum Kind: String, Codable, CaseIterable {
        case nothing, wallpaper, appearance
        var title: String {
            switch self {
            case .nothing: return L("Off")
            case .wallpaper: return L("With my wallpaper")
            case .appearance: return L("With light and dark")
            }
        }
    }

    static let shared = Follow()
    private var subscriptions = Set<AnyCancellable>()
    private var timer: Timer?
    /// A wallpaper that changes every few minutes must not make the Dock blink every few minutes.
    private static let pause = 1800.0
    private var last = Date.distantPast
    /// Did not work once; not again every few minutes, only after a new start.
    private var refused = Set<String>()
    private let library = Library.shared, settings = AppSettings.shared

    static var isDark: Bool { UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)?["AppleInterfaceStyle"] as? String == "Dark" }
    static func pack(_ id: String) -> Pack? { (Library.shared.packs + Looks.packs).first { $0.id == id } }

    func start() {
        guard !AppInfo.isTest else { return }
        settings.$values.map(\.follows).removeDuplicates().receive(on: DispatchQueue.main).sink { [weak self] in self?.turn($0) }.store(in: &subscriptions)
        Backdrop.shared.$looks.dropFirst().receive(on: DispatchQueue.main).sink { [weak self] _ in self?.check() }.store(in: &subscriptions)
        DistributedNotificationCenter.default().addObserver(forName: Notification.Name("AppleInterfaceThemeChangedNotification"), object: nil, queue: .main) { [weak self] _ in
            // macOS is busy with the change itself first.
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self?.check() }
        }
    }

    private func turn(_ kind: Kind) {
        timer?.invalidate()
        timer = nil
        guard kind != .nothing else { return }
        check()
        // macOS does not tell when the wallpaper changes, so look now and then. That costs almost nothing.
        let new = Timer(timeInterval: 120, repeats: true) { [weak self] _ in self?.look() }
        new.tolerance = 60
        RunLoop.main.add(new, forMode: .common)
        timer = new
        look()
    }

    private func look() {
        if settings.values.follows == .wallpaper { Backdrop.shared.refresh() }
        check()
    }

    private func check() {
        let kind = settings.values.follows
        guard kind != .nothing, library.progress == nil, !AppInfo.wasReplaced else { return }
        if kind == .wallpaper, Date().timeIntervalSince(last) < Self.pause { return }
        Studio.shared.follow()
        // Something that waits for Apply is someone's newest idea.
        let drafts = Studio.shared.drafts, items = library.applied.filter { path, _ in drafts[path] == nil && !refused.contains(path) }
        let new: [String: Design]
        if kind == .appearance {
            guard let light = Self.pack(settings.values.lightPack), let dark = Self.pack(settings.values.darkPack) else { return }
            new = Self.switched(items, light: light, dark: dark, isDark: Self.isDark)
        } else { new = Self.rematched(items) }
        // Nobody is there to give a password, so those stay as they are.
        let changes = new.compactMap { path, design -> (target: Target, design: Design?)? in
            guard let item = items[path], FileManager.default.fileExists(atPath: path), !IconFile.needsPassword(path), !IconFile.isBlocked(path) else { return nil }
            let target = Self.target(path, item)
            return target.isProtected ? nil : (target, design)
        }
        guard !changes.isEmpty else { return }
        last = Date()
        Task { @MainActor in
            // Someone clicked Apply just now. That goes first; the next look tries again.
            guard library.progress == nil else { last = .distantPast; return }
            let done = await library.apply(changes, quietly: true, isFollowing: true)
            refused.formUnion(changes.map(\.target.path).filter { !done.contains($0) })
            if !done.isDisjoint(with: Target.dock()) { Library.restartDock() }
        }
    }

    private static func target(_ path: String, _ item: Applied) -> Target { item.isFolder ? .folder(URL(fileURLWithPath: path)) : .app(URL(fileURLWithPath: path)) }

    /// Icons that have the theme of the other half of the day.
    static func switched(_ items: [String: Applied], light: Pack, dark: Pack, isDark: Bool) -> [String: Design] {
        let (from, to) = isDark ? (light, dark) : (dark, light)
        return items.reduce(into: [:]) { result, item in
            // By name and kind only; whether it may change is looked at later.
            let url = URL(fileURLWithPath: item.key), target = Target(path: item.key, name: url.deletingPathExtension().lastPathComponent, bundleID: item.value.bundleID, isFolder: item.value.isFolder)
            guard item.value.design == from.design(for: target), let new = to.design(for: target), new != item.value.design else { return }
            result[item.key] = new
        }
    }

    /// Matched icons in the colours of the wallpaper of now.
    static func rematched(_ items: [String: Applied]) -> [String: Design] {
        items.reduce(into: [:]) { result, item in
            guard Backdrop.shared.isOutdated(item.value.design, isFolder: item.value.isFolder),
                  let idea = Backdrop.shared.ideas(for: target(item.key, item.value)).first(where: { $0.match == item.value.design.match }) else { return }
            result[item.key] = item.value.design.coloured(as: idea)
        }
    }
}
