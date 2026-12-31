import AppKit
import Combine
import UniformTypeIdentifiers

/// The parts of the window, as in the sidebar.
enum Tab: String, CaseIterable {
    case apps, folders, creator, library, themes, look, settings
    /// Only in Developer Mode.
    case inspector, history, tests

    static let forEveryone: [Tab] = [.apps, .folders, .creator, .library, .themes, .settings]
    /// `look` is the second half of Settings.
    static let forDevelopers: [Tab] = [.inspector, .history, .tests]

    var title: String {
        switch self {
        case .apps: return L("App icons")
        case .folders: return L("Folder icons")
        case .creator: return L("Icon Creator")
        case .library: return L("Library")
        case .themes: return L("Themes")
        case .look: return L("App style")
        case .settings: return L("Settings")
        case .inspector: return L("Details")
        case .history: return L("History")
        case .tests: return L("Tests")
        }
    }

    /// One line that says what you can do there.
    var about: String {
        switch self {
        case .apps: return L("Choose an app and give it another icon")
        case .folders: return L("Give your folders a colour, a picture or a symbol")
        case .creator: return L("Make your own icon from nothing")
        case .library: return L("Your own icons, to use again and again")
        case .themes: return L("Many icons at once, in one style")
        case .look: return L("How the window of Ikooniko looks")
        case .settings: return L("How Ikooniko works, and what it does by itself")
        case .inspector, .history, .tests: return ""
        }
    }

    var symbol: String {
        switch self {
        case .apps: return "square.grid.2x2"
        case .folders: return "folder"
        case .creator: return "paintbrush.pointed"
        case .library: return "books.vertical"
        case .themes: return "swatchpalette"
        case .look: return "paintpalette"
        case .settings: return "gearshape"
        case .inspector: return "magnifyingglass"
        case .history: return "list.bullet.rectangle"
        case .tests: return "checklist"
        }
    }

    /// Where the design panel is, so where changes are made.
    var hasDesign: Bool { self == .apps || self == .folders || self == .creator }
}

/// What someone is doing in the window. Changes are drafts, visible everywhere, until Apply puts them on the Mac.
final class Studio: ObservableObject {
    static let shared = Studio()

    enum Filter: String, CaseIterable {
        case all, changed, dock
        var title: String { self == .all ? L("All") : self == .changed ? L("Changed") : L("In the Dock") }
        /// What the button above the list does.
        var about: String { self == .all ? L("Shows everything in the list.") : self == .changed ? L("Shows only what has another icon.") : L("Shows only the apps in your Dock.") }
        var icon: String { self == .all ? "square.grid.2x2" : self == .changed ? "paintbrush" : "dock.rectangle" }
    }
    enum Page: String, CaseIterable {
        case styles, picture, shape, badge
        var title: String {
            switch self {
            case .styles: return L("Styles")
            case .picture: return L("Picture")
            case .shape: return L("Shape")
            case .badge: return L("Badge")
            }
        }
    }

    @Published var tab = Tab.apps { didSet { if tab != oldValue { layer = nil; library.showsRemoved = false; search = ""; spot = nil } } }
    /// What someone looks for on the pages with settings and themes. Goes away with the page.
    @Published var search = ""
    /// The theme of your own that is being changed.
    @Published var changing: Pack?
    /// The setting that lights up. See Search.swift.
    @Published var spot: String?
    var spotEnd: DispatchWorkItem?
    @Published var filter = Filter.all
    @Published var query = ""
    @Published var page = Page.styles
    @Published private(set) var apps: [Target] = [] { didSet { places = nil } }
    @Published private(set) var folders: [Target] = [] { didSet { (places, labels) = (nil, nil) } }
    /// Finds a target quickly, also between a thousand folders.
    private var places: [String: Target]?
    /// For folders with a name that another one has too. Made once: with a thousand folders, asking for each one takes too long.
    private var labels: [String: String]?

    /// What tells it from the other one: the folder around it, or the whole place when that has the same name too.
    func placeLabel(_ target: Target) -> String? {
        guard target.isFolder else { return nil }
        if labels == nil {
            var new: [String: String] = [:]
            for same in Dictionary(grouping: folders, by: { $0.name.lowercased() }).values where same.count > 1 {
                let around = Dictionary(grouping: same) { DockGroups.has($0.path) ? $0.place : $0.url.deletingLastPathComponent().lastPathComponent }
                for (name, list) in around { for folder in list { new[folder.path] = list.count > 1 ? folder.place : name } }
            }
            labels = new
        }
        return labels?[target.path]
    }
    @Published private(set) var dock: [String] = []
    @Published private var chosenApps: [String] = []
    @Published private var chosenFolders: [String] = []
    /// What the panel changes. Apps and folders each keep their own; in the Icon Creator it is the icon you make.
    private(set) var selection: [String] {
        get { tab == .creator ? [Target.creator.path] : tab == .folders ? chosenFolders : chosenApps }
        set { if tab == .folders { chosenFolders = newValue } else if tab != .creator { chosenApps = newValue } }
    }
    /// The icon of the library that is open in the Icon Creator. Nil for a new one.
    @Published private(set) var editing: UUID?
    /// Open in the library.
    @Published var libraryChoice: UUID?
    /// A design that looks for an app or folder to go on.
    @Published var placing: Design?
    /// Kept on disk, because macOS may want Ikooniko to start again before it can change apps.
    @Published private(set) var drafts: [String: Design] = [:] { didSet { if drafts != oldValue { keepDrafts() } } }
    private static let draftsFile = AppInfo.support.appendingPathComponent("drafts.json")
    private var keeping: DispatchWorkItem?
    @Published var showsProtected = false
    /// The style that Paste style gives.
    @Published var copied: Design?
    /// The layer that is open; that one is dragged in the preview.
    @Published var layer: Int?
    /// Only where the layers are on screen; elsewhere dragging moves the picture itself.
    var openLayer: Int? { page == .picture ? layer : nil }
    /// The pack that is open on the Themes page.
    @Published var packID: String?

    private var undoStack: [[String: Design]] = [], redoStack: [[String: Design]] = []
    private var lastGroup: String?, lastChange = Date.distantPast
    let library = Library.shared

    /// The app only uses `shared`; a test can make one of its own.
    init() {
        let moved = library.follow()
        guard let kept = Kept.read([String: Lenient<Design>].self, Self.draftsFile).value.map({ Dictionary($0.map { (moved[$0.key] ?? $0.key, $0.value) }) { first, _ in first } }) else { return }
        // What is on the Mac already, is not a change any more.
        drafts = kept.compactMapValues(\.value).filter { $0.key == Target.creator.path || FileManager.default.fileExists(atPath: $0.key) && library.applied[$0.key]?.design != $0.value }
    }

    private func keepDrafts() {
        keeping?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.writeDrafts() }
        keeping = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
    }

    /// Also right before Ikooniko stops.
    func writeDrafts() {
        keeping?.cancel()
        try? FileManager.default.createDirectory(at: AppInfo.support, withIntermediateDirectories: true)
        try? JSONEncoder().encode(drafts).write(to: Self.draftsFile, options: .atomic)
    }

    // MARK: Lists

    /// Reading the apps now, and whether to do it once more after that.
    private var isRefreshing = false, refreshesAgain = false, looksAgain = false

    func carry(_ moved: [String: String]) {
        // Also in the lists, or what is chosen would be nowhere until they are read again.
        func now(_ list: [Target]) -> [Target] {
            var seen = Set<String>()
            return list.map { target in moved[target.path].map { target.isFolder ? .folder(URL(fileURLWithPath: $0)) : .app(URL(fileURLWithPath: $0)) } ?? target }.filter { seen.insert($0.path).inserted }
        }
        (apps, folders) = (now(apps), now(folders))
        drafts = Self.carried(drafts, moved)
        undoStack = undoStack.map { Self.carried($0, moved) }
        redoStack = redoStack.map { Self.carried($0, moved) }
        (chosenApps, chosenFolders) = (chosenApps.map { moved[$0] ?? $0 }, chosenFolders.map { moved[$0] ?? $0 })
    }

    /// These are gone. Also in what can be undone, or a change could come back for something that is not there.
    func leave(_ gone: Set<String>) {
        func without(_ drafts: [String: Design]) -> [String: Design] { drafts.filter { !gone.contains($0.key) } }
        if drafts.keys.contains(where: gone.contains) { drafts = without(drafts) }
        (undoStack, redoStack) = (undoStack.map(without), redoStack.map(without))
        // A step that only was about these would undo nothing.
        while undoStack.last == drafts { undoStack.removeLast() }
        while redoStack.last == drafts { redoStack.removeLast() }
        folders.removeAll { gone.contains($0.path) }
        guard chosenFolders.contains(where: gone.contains) else { return }
        chosenFolders.removeAll(where: gone.contains)
        if chosenFolders.isEmpty, let first = folders.first(where: { !$0.isProtected }) ?? folders.first { chosenFolders = [first.path] }
    }

    /// Waits for the first list of apps.
    var whenListed: (() -> Void)?

    func refresh() {
        // At the start this is asked twice right after each other.
        guard !isRefreshing else { refreshesAgain = true; return }
        isRefreshing = true
        follow()
        // An app that is gone can be an update or a move; a bit later that is clear.
        if library.isWaitingForMoved, !looksAgain {
            looksAgain = true
            DispatchQueue.main.asyncAfter(deadline: .now() + Library.patience + 1) { [weak self] in self?.looksAgain = false; self?.refresh() }
        }
        let known = Target.knownFolders + library.folders.filter { FileManager.default.fileExists(atPath: $0) }.map { .folder(URL(fileURLWithPath: $0)) }, nowInDock = Target.dock()
        // The whole window is drawn again after a change, so only when there is one.
        if folders != known { folders = known }
        if dock != nowInDock { dock = nowInDock }
        Backdrop.shared.refresh()
        let more = library.apps, folders = folders.map { (target: $0, file: Originals.saved($0)) }
        // What Ikooniko changed is drawn from the original it kept.
        let kept = library.applied.keys.reduce(into: [String: URL]()) { $0[$1] = Originals.saved(Target(path: $1, name: "")) }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let apps = Target.apps(more)
            Originals.prepare(folders + apps.map { ($0, kept[$0.path]) })
            DispatchQueue.main.async {
                guard let self else { return }
                self.isRefreshing = false
                if self.apps != apps { self.apps = apps }
                // What cannot be changed any more must not keep waiting for Apply.
                let locked = self.targets.filter { $0.isProtected && self.drafts[$0.path] != nil }
                if !locked.isEmpty { self.drafts = self.drafts.filter { path, _ in !locked.contains { $0.path == path } } }
                // One from the Dock is one that everybody knows; the first of the list is often a helper of another app.
                if self.chosenApps.isEmpty, let first = self.dock.lazy.compactMap({ path in apps.first { $0.path == path && !$0.isProtected } }).first ?? apps.first(where: { !$0.isProtected }) { self.chosenApps = [first.path] }
                if self.chosenFolders.isEmpty, let first = self.folders.first(where: { !$0.isProtected }) ?? self.folders.first { self.chosenFolders = [first.path] }
                if let next = self.whenListed { self.whenListed = nil; next() }
                Task { @MainActor in await Joining.shared.look(apps) }
                if self.refreshesAgain { self.refreshesAgain = false; self.refresh() }
            }
        }
    }

    /// The window opens again: what is seen first is read on all cores, instead of one by one while the window is being drawn.
    func warmUp() { Originals.prepare((shown.prefix(60) + dock.compactMap(target)).map { ($0, Originals.saved($0)) }) }

    var targets: [Target] { apps + folders }
    func target(_ path: String) -> Target? {
        if path == Target.creator.path { return .creator }
        let places = places ?? Dictionary(targets.map { ($0.path, $0) }) { first, _ in first }
        self.places = places
        return places[path]
    }

    var shown: [Target] {
        let kind = tab == .folders ? folders : apps
        let list: [Target]
        switch filter {
        case .changed: list = kind.filter { drafts[$0.path] != nil || library.applied[$0.path] != nil }
        case .dock where tab != .folders: list = dock.compactMap { path in kind.first { $0.path == path } }
        case .all, .dock: list = kind
        }
        // What cannot be changed comes last.
        let found = query.isEmpty ? list : list.filter { $0.name.localizedCaseInsensitiveContains(query) }
        return found.filter { !$0.isProtected } + (showsProtected || !query.isEmpty || tab == .folders ? found.filter(\.isProtected) : [])
    }
    /// Apps of macOS that are left out of the list.
    var hiddenCount: Int { showsProtected || !query.isEmpty || tab == .folders || filter != .all ? 0 : apps.filter(\.isProtected).count }

    // MARK: Selection

    var selected: [Target] { selection.compactMap(target) }
    var changeable: [Target] { selected.filter { !$0.isProtected } }

    func choose(_ target: Target, adding: Bool = false, range: Bool = false) {
        tab = target.isCreator ? .creator : target.isFolder ? .folders : .apps
        layer = nil
        guard !target.isCreator else { return }
        if range, let last = selection.last, let from = shown.firstIndex(where: { $0.path == last }), let to = shown.firstIndex(of: target) {
            for item in shown[min(from, to)...max(from, to)] where !selection.contains(item.path) { selection.append(item.path) }
        } else if adding {
            if let index = selection.firstIndex(of: target.path) { if selection.count > 1 { selection.remove(at: index) } } else { selection.append(target.path) }
        } else { selection = [target.path] }
    }

    func chooseAllShown() { let all = shown.filter { !$0.isProtected }.map(\.path); if !all.isEmpty { selection = all } }

    // MARK: Designs

    func design(for target: Target) -> Design { target.isCreator ? drafts[target.path] ?? Looks.start : drafts[target.path] ?? library.applied[target.path]?.design ?? .standard(isFolder: target.isFolder) }
    /// What the panel shows: the first of the selection.
    var current: Design { (changeable.first ?? selected.first).map(design) ?? Design() }

    /// Changes everything that is selected, each from its own design. Changes with the same `group`, shortly after each other, are undone in one go.
    func change(group: String? = nil, _ body: (inout Design) -> Void) {
        var new = drafts
        for target in changeable {
            let old = design(for: target)
            var design = old
            body(&design)
            // Chosen by hand now, so another wallpaper leaves these colours alone.
            if design.match == old.match, !design.hasColours(of: old) { design.match = "" }
            put(design, on: target, in: &new)
        }
        set(new, group: group)
    }

    /// Certain designs for certain icons, as one change.
    func replace(_ changes: [(Target, Design)], group: String? = nil) {
        var new = drafts
        for (target, design) in changes where !target.isProtected { put(design, on: target, in: &new) }
        set(new, group: group)
    }

    // MARK: Match

    @Published var opened: Set<String> = []

    /// Which idea the first of the selection has, counted from 1. Nil: none of them.
    var idea: (number: Int, count: Int)? {
        guard let first = changeable.first, case let ideas = Backdrop.shared.ideas(for: first), let index = ideas.firstIndex(where: { $0.match == design(for: first).match }) else { return nil }
        return (index + 1, ideas.count)
    }

    /// Colours that suit the wallpaper; every next click shows another idea.
    func match(_ targets: [Target]? = nil, idea wanted: Int? = nil) {
        let index = wanted ?? (idea?.number ?? 0)
        var new = drafts
        for target in targets ?? changeable where !target.isProtected {
            let ideas = Backdrop.shared.ideas(for: target)
            if !ideas.isEmpty { put(ideas[index % ideas.count], on: target, in: &new) }
        }
        set(new)
    }

    /// Everything on this Mac. What has a picture, symbol or text that someone chose keeps it.
    func matchAll() { match(targets.filter { [.original, .none].contains(design(for: $0).content) }, idea: max(0, (idea?.number ?? 1) - 1)) }

    /// On the Mac, in the colours of an older wallpaper.
    var outdated: [Target] { targets.filter { target in library.applied[target.path].map { drafts[target.path] == nil && Backdrop.shared.isOutdated($0.design, isFolder: target.isFolder) } ?? false } }

    func matchAgain() {
        var new = drafts
        for target in outdated {
            guard let now = library.applied[target.path]?.design, let idea = Backdrop.shared.ideas(for: target).first(where: { $0.match == now.match }) else { continue }
            put(now.coloured(as: idea), on: target, in: &new)
        }
        set(new)
        (tab, query, filter) = (new.keys.contains { target($0)?.isFolder == false } ? .apps : .folders, "", .changed)
    }

    func use(_ look: (Bool) -> Design) {
        var new = drafts
        for target in changeable { put(look(target.isFolder), on: target, in: &new) }
        set(new)
    }

    private func put(_ design: Design, on target: Target, in drafts: inout [String: Design]) {
        guard !target.isCreator else { drafts[target.path] = design; return }
        let now = library.applied[target.path]?.design ?? .standard(isFolder: target.isFolder)
        drafts[target.path] = design == now ? nil : design
    }

    private func set(_ new: [String: Design], group: String? = nil) {
        guard new != drafts else { return }
        let continues = group != nil && group == lastGroup && Date().timeIntervalSince(lastChange) < 1
        if !continues {
            undoStack.append(drafts)
            // Fewer steps back when each one is about very many icons, or it would take a lot of memory.
            while undoStack.count > 100 || (undoStack.count > 10 && undoStack.reduce(0, { $0 + $1.count }) > 20_000) { undoStack.removeFirst() }
        }
        redoStack.removeAll()
        (lastGroup, lastChange) = (group, Date())
        drafts = new
    }

    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }
    func undo() { guard let old = undoStack.popLast() else { return }; redoStack.append(drafts); goBack(to: old) }
    func redo() { guard let new = redoStack.popLast() else { return }; undoStack.append(drafts); goBack(to: new) }

    /// Undo without seeing what happens is confusing, so the page of the change opens.
    private func goBack(to other: [String: Design]) {
        lastGroup = nil
        let changed = Set(drafts.keys).union(other.keys).filter { drafts[$0] != other[$0] }.compactMap(target)
        drafts = other
        let pages = Set(changed.map { $0.isCreator ? Tab.creator : $0.isFolder ? .folders : .apps })
        if let page = pages.first, !pages.contains(tab) { tab = page }
    }

    /// Changes that are not on the Mac yet. What is in the Icon Creator does not count: it is not for anything yet.
    var pending: [String: Design] { drafts.filter { $0.key != Target.creator.path } }
    func forgetDrafts() { set(drafts.filter { $0.key == Target.creator.path }) }

    /// A design for these apps and folders, to look at first.
    func put(_ design: Design, on targets: [Target]) {
        var new = drafts
        for target in targets where !target.isProtected { put(design, on: target, in: &new) }
        set(new)
        guard let first = targets.first else { return }
        (query, filter) = ("", .all)
        choose(first)
        for other in targets.dropFirst() where other.isFolder == first.isFolder { choose(other, adding: true) }
    }

    /// Icons from a backup, on the same place or on the same app somewhere else.
    func draft(_ icons: [Backup.Icon]) -> Int {
        folders = Target.knownFolders + library.folders.filter { FileManager.default.fileExists(atPath: $0) }.map { .folder(URL(fileURLWithPath: $0)) }
        for path in library.apps where target(path) == nil && FileManager.default.fileExists(atPath: path) { apps.append(.app(URL(fileURLWithPath: path))) }
        var new = drafts
        for icon in icons {
            let match = targets.first { $0.path == icon.path && $0.isFolder == icon.isFolder } ?? targets.first { !icon.isFolder && icon.bundleID != nil && $0.bundleID == icon.bundleID }
            if let match, !match.isProtected { put(icon.design, on: match, in: &new) }
        }
        let count = new.filter { $0.value != drafts[$0.key] }.count
        set(new)
        return count
    }

    // MARK: Icon Creator

    /// Whether there is something in the Icon Creator that is not in the library.
    var isUnsaved: Bool {
        let now = design(for: .creator)
        return editing.flatMap { id in library.styles.first { $0.id == id } }.map { $0.design != now } ?? (now != Looks.start)
    }

    func create(_ design: Design = Looks.start, editing id: UUID? = nil) {
        var new = drafts
        new[Target.creator.path] = design
        set(new)
        (editing, page, tab) = (id, .picture, .creator)
    }

    func edit(_ saved: SavedStyle) { create(saved.design, editing: saved.id) }

    /// Over the one that is open, or as a new icon in the library.
    func save(as name: String, isNew: Bool) {
        let design = design(for: .creator)
        if !isNew, let editing, library.styles.contains(where: { $0.id == editing }) {
            library.changeStyle(editing) { $0.name = name; $0.design = design }
        } else { editing = library.addStyle(name, design) }
        libraryChoice = editing
    }

    /// Pictures as icons in the library.
    func collect(_ pictures: [(name: String, isCutOut: Bool)], titles: [String]) {
        let new = zip(pictures, titles).map { picture, title in SavedStyle(name: String(title.prefix(80)), design: Design { $0.use(image: picture.name, isCutOut: picture.isCutOut) }) }
        library.addStyles(new.reversed())
        libraryChoice = new.last?.id ?? libraryChoice
    }

    // MARK: On the Mac

    var isBusy: Bool { library.progress != nil }
    @Published var question: Question?
    /// Looks up the icons of a pack; not twice at the same time.
    @Published var isStarting = false
    /// Many images were dropped and are still on their way.
    @Published private(set) var isReading = false
    var draftTargets: [Target] { targets.filter { drafts[$0.path] != nil } }

    func apply(_ targets: [Target]) {
        let changes = targets.compactMap { target in drafts[target.path].map { (target: target, design: Optional($0)) } }
        run(changes)
    }

    func restore(_ targets: [Target]) {
        guard !isBusy else { return }
        var new = drafts
        for target in targets { new[target.path] = nil }
        set(new)
        run(targets.map { ($0, nil) })
    }

    /// Everything Ikooniko ever changed, also what is not in the list any more.
    func restoreEverything() {
        follow(isSure: true)
        let all = library.applied.compactMap { path, item -> Target? in
            guard FileManager.default.fileExists(atPath: path) else { return nil }
            let url = URL(fileURLWithPath: path)
            return item.isFolder ? .folder(url) : .app(url)
        }
        restore(all)
    }

    private func run(_ changes: [(target: Target, design: Design?)]) {
        guard !changes.isEmpty, !isBusy else { return }
        if AppInfo.wasReplaced { library.needsPermission = true; return }
        Task { @MainActor in
            let done = await library.apply(changes)
            guard !done.isEmpty else { return }
            // Someone may have changed one again while Ikooniko was busy; that is a new change.
            for change in changes where done.contains(change.target.path) && drafts[change.target.path] == change.design { drafts[change.target.path] = nil }
            // From here on "back" means Restore original.
            undoStack.removeAll()
            redoStack.removeAll()
        }
    }

    /// Pasted in Finder.
    func finished(_ work: HandWork) {
        library.finish(work)
        if drafts[work.id] == work.design { drafts[work.id] = nil }
    }

    /// Not worth the trouble: these keep the icon they have.
    func leave(_ targets: [Target]) {
        library.byHand = []
        set(drafts.filter { path, _ in !targets.contains { $0.path == path } })
    }

    /// Back from System Settings: when the permission is there, go on without another click.
    func goOnWhenAllowed() {
        guard library.needsPermission, !isBusy, !AppInfo.wasReplaced, !library.refused.isEmpty else { return }
        let own = library.refused.first { !IconFile.needsPassword($0.target.path) }
        if let own { if !IconFile.isBlocked(own.target.path) { tryAgain() } } else if !IconFile.lacksPermission { tryAgain() }
    }

    /// After the permission was given.
    func tryAgain() {
        let again = library.refused
        library.needsPermission = false
        run(again)
    }

    // MARK: Packs

    func matches(_ pack: Pack) -> [Target] { targets.filter { pack.design(for: $0) != nil } }

    /// Shows a pack on everything it is for, without changing anything on the Mac yet.
    func tryOut(_ pack: Pack, folders withFolders: Bool = true, more: [(Target, Design)] = []) {
        var new = drafts
        for target in targets where withFolders || !target.isFolder { if let design = pack.design(for: target) { put(design, on: target, in: &new) } }
        for (target, design) in more { put(design, on: target, in: &new) }
        set(new)
        (query, filter) = ("", .all)
        tab = matches(pack).contains { !$0.isFolder } ? .apps : .folders
    }

    /// Everything as it is now, also what was not applied yet.
    func pack(named name: String, author: String, about: String) -> Pack {
        let icons = targets.compactMap { target -> Pack.Entry? in
            guard !target.isProtected, drafts[target.path] != nil || library.applied[target.path] != nil else { return nil }
            let design = design(for: target)
            return target.isFolder ? .init(folder: target.url.lastPathComponent, design: design) : .init(bundleID: target.bundleID, appName: target.name, design: design)
        }
        // Pictures out of a pack of someone else keep its licence and the name of who made them.
        let used = Set(icons.flatMap(\.design.images)), sources = library.packs.filter { pack in pack.id.hasPrefix(OnlinePacks.prefix) && pack.designs.contains { !used.isDisjoint(with: $0.images) } }
        let credits = sources.map { "\($0.name): \($0.author)" }.joined(separator: ", ")
        return Pack(name: name, author: author, license: sources.first?.license ?? "", about: [about, credits].filter { !$0.isEmpty }.joined(separator: " · "), icons: icons)
    }

    func open(packs files: [URL]) {
        reading({ files.map { file in Result { try PackFile.read(file) } } }) { [self] in
            for read in $0 {
                switch read {
                case .success(let pack):
                    library.addPack(pack)
                    (tab, packID) = (.themes, pack.id)
                case .failure(let problem): library.message = problem.localizedDescription
                }
            }
        }
    }

    /// A file of someone else can take long to read. The window keeps working meanwhile.
    func reading<Value>(_ work: @escaping () throws -> Value, _ done: @escaping (Value) -> Void) {
        guard !isReading else { return NSSound.beep() }
        isReading = true
        Task { @MainActor in
            let result = await Task.detached(priority: .userInitiated) { Result { try work() } }.value
            isReading = false
            switch result {
            case .success(let value): done(value)
            case .failure(let problem): library.message = problem.localizedDescription
            }
        }
    }

    // MARK: Files

    /// Pictures, folders, apps and packs can all be dropped on the window.
    @discardableResult func drop(_ urls: [URL], on target: Target? = nil) -> Bool {
        // Something that was renamed and is dropped here again is the same thing, not a new one.
        follow(isSure: true)
        var used = false
        var images: [URL] = [], newFolders: [URL] = [], packs: [URL] = []
        for url in urls {
            var isFolder: ObjCBool = false
            guard url.isFileURL, FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder) else { continue }
            if url.pathExtension.lowercased() == PackFile.type { packs.append(url); used = true } else if url.pathExtension == "app" {
                add(app: url, adding: used)
                used = true
            } else if isFolder.boolValue {
                newFolders.append(url)
            } else { images.append(url) }
        }
        if !newFolders.isEmpty { add(folders: newFolders, adding: used); used = true }
        if !packs.isEmpty { open(packs: packs) }
        guard !images.isEmpty else { return used }
        if images.count <= 3, !images.contains(where: Images.isDrawing) { return take(images.map { ($0, Images.add($0)) }, on: target, inLibrary: tab == .library) || used }
        // Many at once take a while, and so can one drawing; the window keeps working.
        guard !isReading else { NSSound.beep(); return used }
        isReading = true
        if images.count > Self.mostImages { library.message = L("Only the first %d images were added.", Self.mostImages) }
        let (files, inLibrary) = (Array(images.prefix(Self.mostImages)), tab == .library)
        Task { @MainActor in
            let read = await Self.read(files)
            isReading = false
            take(read, on: target, inLibrary: inLibrary)
        }
        return true
    }

    private static let mostImages = 200
    private typealias Read = (file: URL, image: (name: String, isCutOut: Bool)?)

    /// A few at the same time, and back in the order they had.
    private static func read(_ files: [URL]) async -> [Read] {
        await withTaskGroup(of: [(Int, Read)].self) { group in
            for worker in 0..<4 {
                group.addTask(priority: .userInitiated) { stride(from: worker, to: files.count, by: 4).map { index in (index, (files[index], autoreleasepool { Images.add(files[index]) })) } }
            }
            var found: [(Int, Read)] = []
            for await part in group { found += part }
            return found.sorted { $0.0 < $1.0 }.map(\.1)
        }
    }

    /// All of them are kept to choose from; the first one is used.
    @discardableResult private func take(_ read: [Read], on target: Target?, inLibrary: Bool) -> Bool {
        if let wrong = read.last(where: { $0.image == nil }) { library.message = L("“%@” is not an image that Ikooniko can read.", wrong.file.lastPathComponent) }
        let pictures = read.compactMap(\.image), titles = read.filter { $0.image != nil }.map { $0.file.deletingPathExtension().lastPathComponent }
        guard let first = pictures.first else { return false }
        library.addImages(pictures.map(\.name).reduce(into: []) { if !$0.contains($1) { $0.append($1) } })
        if inLibrary, target == nil { collect(pictures, titles: titles) } else { use(image: first, on: target) }
        return true
    }

    /// Also apps outside the Applications folder.
    private func add(app url: URL, adding: Bool) {
        let real = url.resolvingSymlinksInPath()
        (tab, filter, query) = (.apps, .all, "")
        if let known = target(real.path) ?? target(url.path) { return choose(known, adding: adding) }
        let new = Target.app(real, isProtected: real.path.hasPrefix("/System/"))
        guard !new.isProtected else { library.message = new.lockedReason; return }
        library.addApp(real.path)
        apps = Target.sorted(apps + [new])
        choose(new, adding: adding)
    }

    func add(folder url: URL, adding: Bool = false) { add(folders: [url], adding: adding) }

    /// All in one go: with hundreds of folders, one by one would make the window stand still.
    private func add(folders urls: [URL], adding: Bool) {
        follow(isSure: true)
        library.addFolders(urls)
        let known = Dictionary(folders.map { ($0.path, $0) }) { first, _ in first }
        folders = Target.knownFolders + library.folders.map { known[$0] ?? .folder(URL(fileURLWithPath: $0)) }
        (tab, filter, query, layer) = (.folders, .all, "", nil)
        let new = urls.map(\.standardizedFileURL.path).filter { target($0) != nil }
        var seen = Set<String>()
        if !new.isEmpty { chosenFolders = ((adding ? chosenFolders : []) + new).filter { seen.insert($0).inserted } }
    }

    /// The folders inside, next to the folder itself: chosen together, and with the same look when it has one.
    func addSubfolders(of target: Target) {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isPackageKey, .isSymbolicLinkKey]
        guard let inside = try? FileManager.default.contentsOfDirectory(at: target.url, includingPropertiesForKeys: Array(keys), options: .skipsHiddenFiles) else {
            library.message = L("macOS does not let Ikooniko look inside %@.", target.name)
            return
        }
        let found = inside.filter { url in
            guard let values = try? url.resourceValues(forKeys: keys) else { return false }
            return values.isDirectory == true && values.isPackage != true && values.isSymbolicLink != true
        }.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        guard !found.isEmpty else { library.message = L("There are no folders in %@.", target.name); return }
        // More than this would only make the list unusable.
        let used = found.prefix(200)
        follow(isSure: true)
        library.addFolders(Array(used))
        folders = Target.knownFolders + library.folders.map { .folder(URL(fileURLWithPath: $0)) }
        (tab, filter, query) = (.folders, .all, "")
        let new = used.compactMap { self.target($0.standardizedFileURL.path) }.filter { !$0.isProtected }
        let look = design(for: target)
        // A folder that already has a look of its own keeps it.
        let plain = new.filter { design(for: $0) == .standard(isFolder: true) }
        if look != .standard(isFolder: true), !plain.isEmpty { put(look, on: plain) }
        chosenFolders = ((target.isProtected ? [] : [target]) + new).map(\.path)
        if found.count > used.count { library.message = L("Only the first %d folders were added.", used.count) }
    }

    /// A website full of icons. Nothing is sent: the name only goes on the clipboard, for its search field.
    func findOnline() {
        if tab != .creator, let first = selected.first {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(first.name, forType: .string)
        }
        NSWorkspace.shared.open(URL(string: "https://macosicons.com")!)
    }

    func remove(_ target: Target) {
        library.removeFolder(target.path)
        library.removeApp(target.path)
        folders.removeAll { $0 == target }
        apps.removeAll { $0 == target }
        drafts[target.path] = nil
        chosenApps.removeAll { $0 == target.path }
        chosenFolders.removeAll { $0 == target.path }
        if selection.isEmpty, let first = shown.first { selection = [first.path] }
    }

    func use(image: (name: String, isCutOut: Bool), on target: Target? = nil) {
        if let target { if !selection.contains(target.path) { choose(target) } } else if tab == .library {
            // Straight from a website, without a name.
            library.addImage(image.name)
            return collect([image], titles: [L("Own image")])
        } else if !tab.hasDesign { tab = .creator }
        change { $0.use(image: image.name, isCutOut: image.isCutOut) }
        library.addImage(image.name)
        (page, layer) = (.picture, nil)
    }

    /// One of the images that were used before.
    func choose(image name: String) {
        guard let image = Images.load(name) else { return }
        // Pictures with empty edges are cut to size, so only their corners tell whether they are see-through.
        change { $0.use(image: name, isCutOut: Images.isCutOut(image)) }
    }

    func paste() {
        let board = NSPasteboard.general
        if let urls = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty { drop(urls); return }
        for type in [NSPasteboard.PasteboardType.png, .tiff] { if let data = board.data(forType: type), let image = Images.add(data) { return use(image: image) } }
        NSSound.beep()
    }

    func askImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = Images.types
        panel.allowsMultipleSelection = true
        panel.message = L("Choose an image for the icon. More than one is fine too: they stay in your list.")
        if panel.runModal() == .OK { drop(panel.urls) }
    }

    func askTargets() {
        let panel = NSOpenPanel()
        (panel.canChooseDirectories, panel.canChooseFiles, panel.allowsMultipleSelection) = (true, true, true)
        panel.allowedContentTypes = tab == .folders ? [.folder] : [.application]
        panel.message = tab == .folders ? L("Choose folders to give another icon") : L("Choose apps to give another icon")
        if panel.runModal() == .OK { drop(panel.urls) }
    }

    /// One style as a file, for someone else.
    func share(_ style: SavedStyle) {
        let isFolder = style.design.base == .folder
        export(Pack(name: style.name, apps: isFolder ? nil : style.design, folders: isFolder ? style.design : nil))
    }

    func askPack() {
        let panel = NSOpenPanel()
        if let type = UTType(filenameExtension: PackFile.type) { panel.allowedContentTypes = [type] }
        panel.message = L("Choose a theme (.iko)")
        if panel.runModal() == .OK, let url = panel.url { open(packs: [url]) }
    }

    func export(_ pack: Pack) {
        let panel = NSSavePanel()
        if let type = UTType(filenameExtension: PackFile.type) { panel.allowedContentTypes = [type] }
        panel.nameFieldStringValue = pack.name.replacingOccurrences(of: "/", with: "-") + "." + PackFile.type
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try PackFile.write(pack, to: url) } catch { library.message = error.localizedDescription }
    }

    /// The icon as a picture or as an icon file with all sizes, also for things that cannot be changed.
    func export(_ target: Target, as type: UTType = .png) { export(design(for: target), for: target, named: target.name, as: type) }

    func export(_ design: Design, for target: Target, named name: String, as type: UTType) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [type]
        panel.nameFieldStringValue = name.replacingOccurrences(of: "/", with: "-") + (type == .icns ? ".icns" : ".png")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let data = Bitmap.file(type, { Renderer.image(design, for: Library.subject(target), pixels: $0) }) else { library.message = L("The icon could not be made."); return }
        do { try data.write(to: url) } catch { library.message = error.localizedDescription }
    }

    /// Keys in the window. True when it did something with it.
    func handle(_ event: NSEvent) -> Bool {
        guard tab.hasDesign, event.modifierFlags.contains(.command), event.modifierFlags.isDisjoint(with: [.shift, .option]) else { return false }
        switch event.charactersIgnoringModifiers {
        case "a" where tab != .creator: chooseAllShown()
        case "v": paste()
        default: return false
        }
        return true
    }
}

/// Drawn icons for the window, so scrolling stays smooth.
enum Pictures {
    private static let cache: NSCache<NSString, NSImage> = { let cache = NSCache<NSString, NSImage>(); (cache.countLimit, cache.totalCostLimit) = (1500, 120_000_000); return cache }()

    static func icon(_ design: Design, for target: Target, points: Double) -> NSImage {
        let pixels = Int(points * 2), key = "\(target.path)|\(pixels)|\(design.hashValue)" as NSString
        if let known = cache.object(forKey: key) { return known }
        guard let drawn = Renderer.image(design, for: Library.subject(target), pixels: pixels) else { return NSImage() }
        let image = NSImage(cgImage: drawn, size: NSSize(width: points, height: points))
        cache.setObject(image, forKey: key, cost: pixels * pixels * 4)
        return image
    }

    static func forget() { cache.removeAllObjects() }

    /// The window is gone: so is most of the memory.
    static func rest() {
        forget()
        Originals.forget()
        Images.forget()
        malloc_zone_pressure_relief(nil, 0)
    }
}

// MARK: - What the window says

extension Studio {
    /// The part of Themes with the packs of others.
    static let packs = "online"
    func showPacks() { tab = .themes; search = ""; opened.insert(Self.packs); spot = Self.packs }

    /// New icons on this page that are not on the Mac yet.
    var waitingHere: Int { tab == .apps || tab == .folders ? draftTargets.filter { $0.isFolder == (tab == .folders) }.count : 0 }
    /// How things stand, when there is something to say.
    var title: String { let count = waitingHere; return count == 0 ? (tab == .look ? Tab.settings : tab).title : count == 1 ? L("1 new icon is waiting") : L("%d new icons are waiting", count) }
    var about: String { let count = waitingHere; return count == 0 ? tab.about : count == 1 ? L("You already see it here. Click Apply to put it on your Mac.") : L("You already see them here. Click Apply to put them on your Mac.") }
    /// "Apply all" is there, also for icons that are not chosen now. Then only that button has a colour.
    var offersAll: Bool { tab.hasDesign && tab != .creator && pending.keys.contains { !selection.contains($0) } }
}
