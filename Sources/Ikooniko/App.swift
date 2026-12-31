import AppKit
import ServiceManagement
import SwiftUI
import Combine

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    private var statusItem: NSStatusItem?
    private var window: NSWindow?
    private var keys: Any?
    private var openLinks: [OpenLink] = []
    /// This is the only copy that runs.
    private var isReady = false
    private var subscriptions = Set<AnyCancellable>()
    // Knows the language, so it comes before everything that has a name.
    private let settings = AppSettings.shared
    private let library = Library.shared

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Two copies would overwrite each other's settings.
        if let id = Bundle.main.bundleIdentifier, !AppInfo.isTest, let other = NSRunningApplication.runningApplications(withBundleIdentifier: id).first(where: { $0 != .current }) {
            // The same app: that one comes forward. An older one, or one whose files are gone, makes room for this one.
            if !Self.isOutdated(other) || !Self.quit(other) {
                NSWorkspace.shared.openApplication(at: other.bundleURL ?? Bundle.main.bundleURL, configuration: .init()) { _, _ in DispatchQueue.main.async { NSApp.terminate(nil) } }
                return
            }
        }
        AppInfo.rememberStart()
        isReady = true
        makeMainMenu()
        showStatusItem(settings.values.staysInMenuBar)
        settings.$values.dropFirst().receive(on: DispatchQueue.main).sink { [weak self] new in
            self?.window?.appearance = new.uiAppearance.appearance
            self?.showStatusItem(new.staysInMenuBar)
        }.store(in: &subscriptions)
        settings.$values.map(\.language).removeDuplicates().dropFirst().receive(on: DispatchQueue.main).sink { [weak self] _ in self?.makeMainMenu() }.store(in: &subscriptions)
        keys = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, let window = self.window, event.window === window, window.attachedSheet == nil, !(window.firstResponder is NSText) else { return event }
            return Tour.shared.handle(event) || Studio.shared.handle(event) ? nil : event
        }
        // macOS offers to start Ikooniko again after giving permission. A sheet would stop that.
        NotificationCenter.default.addObserver(forName: NSWindow.willBeginSheetNotification, object: nil, queue: .main) { note in
            let window = note.object as? NSWindow
            DispatchQueue.main.async { window?.attachedSheet?.preventsApplicationTerminationWhenModal = false }
        }
        NSApp.servicesProvider = self
        Updates.shared.start()
        // Before the others hear that it can do this.
        if !AppInfo.isTest {
            openLinks = [
                OpenLink { [weak self] id in OpenLink.app(id).map { url in self?.show { Studio.shared.show(app: url) } } },
                OpenLink(DockGroups.message, isValid: DockGroups.isID) { [weak self] id in DockGroups.folder(id).map { url in self?.show { Studio.shared.add(folder: url) } } }
            ]
        }
        // Nuviko can see Ikooniko and give it the same style as the other apps.
        NuvikoLink.start(isOn: !AppInfo.isTest, features: ["icons", OpenLink.feature, DockGroups.feature], theme: { AppSettings.shared.values.uiTheme.rawValue }) { name in
            guard let theme = UITheme(rawValue: name) else { return false }
            AppSettings.shared.change { $0.uiTheme = theme; $0.uiLook.followTheme() }
            return true
        }
        // Once, at the third start: the other apps of the family, and Nuviko that installs them.
        NuvikoFamily.start(isOn: !AppInfo.isTest, dutch: { NuvikoFamily.isDutch })
        Watcher.shared.start()
        Follow.shared.start()
        let used = library.usedImages.union(Studio.shared.drafts.values.flatMap(\.images))
        let packs = Set(library.packs.map(\.id))
        if !Library.hasDamagedCopy, OnlinePacks.shared.busy == nil { OnlinePacks.clean(keeping: packs) }
        if !Library.hasDamagedCopy { DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 5) { Images.prune(keeping: used) } }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 8) { Leftovers.clean() }
        if Kept.isRepaired, library.message == nil { library.message = L("A file was damaged. Ikooniko uses the copy of the start before this one; look whether everything is there.") }
        // From there it cannot open at login or update itself.
        if AppInfo.isRunningFromDownload, library.message == nil { library.message = L("Tip: drag Ikooniko to Applications, so everything keeps working.") }
        // At login there is no window, only a look at which icons are gone.
        if isStartedByMac { DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self] in self?.settle() } } else { openWindow() }
        library.$progress.dropFirst().filter { $0 == nil }.receive(on: DispatchQueue.main).sink { [weak self] _ in
            // Changed without a window, so nobody looks at the pictures.
            if self?.window == nil { Pictures.rest() }
            self?.settle()
        }.store(in: &subscriptions)
        OnlinePacks.shared.$busy.map { $0 == nil }.merge(with: Studio.shared.$isReading.map(!)).dropFirst(2).filter { $0 }.receive(on: DispatchQueue.main).sink { [weak self] _ in self?.settle() }.store(in: &subscriptions)
        if !settings.values.knowsBasics, window != nil, !AppInfo.isTest { Tour.shared.start() }
        #if DEBUG
        // With IKOONIKO_UPDATE_TEST: looks at that address and installs what is there, in place of this test build.
        if AppInfo.isTest, CommandLine.arguments.contains("--update-test") {
            Updater.check { result in
                guard case let .newer(release) = result else { print("UPDATE", result); return NSApp.terminate(nil) }
                Task { do { try await Updater.install(release); print("UPDATE installed", release.version) } catch { print("UPDATE refused", error) }; await MainActor.run { NSApp.terminate(nil) } }
            }
        }
        if let index = CommandLine.arguments.firstIndex(of: "--snapshot"), index + 1 < CommandLine.arguments.count { Snapshots.write(to: URL(fileURLWithPath: CommandLine.arguments[index + 1]), window: window) }
        if CommandLine.arguments.contains("--measure") { Measure.start() }
        if let index = CommandLine.arguments.firstIndex(of: "--stress"), index + 1 < CommandLine.arguments.count { Stress.start(self, URL(fileURLWithPath: CommandLine.arguments[index + 1])) }
        #endif
    }

    /// A pack that was double-clicked, or something dropped on the icon in the Dock.
    func application(_ application: NSApplication, open urls: [URL]) {
        openWindow()
        Studio.shared.drop(urls)
    }

    /// Right-click in Finder → Services. The name is in Info.plist.
    @objc func styleItems(_ board: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString>) {
        guard let urls = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty else { return }
        openWindow()
        Studio.shared.drop(urls)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        openWindow()
        return false
    }

    /// Dockiko asks for another icon for an app or a group.
    private func show(_ choose: () -> Void) {
        openWindow()
        // A question that is open is about what is chosen now, so that stays.
        guard window?.attachedSheet == nil, NSApp.modalWindow == nil else { return }
        choose()
    }

    // MARK: Window

    @objc func openWindow() {
        if window == nil {
            Studio.shared.warmUp()
            let new = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1240, height: 800), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
            new.title = AppInfo.name
            new.titleVisibility = .hidden // the sidebar has its own
            new.titlebarAppearsTransparent = true
            // Only there to give the top of the window some height.
            new.toolbar = NSToolbar()
            new.toolbarStyle = .unified
            new.titlebarSeparatorStyle = .none
            new.isReleasedWhenClosed = false
            new.delegate = self
            new.appearance = settings.values.uiAppearance.appearance
            new.contentView = NSHostingView(rootView: MainView())
            new.contentMinSize = MainView.smallest
            new.center()
            new.setFrameAutosaveName("Main")
            window = new
        }
        Studio.shared.refresh()
        // In the Dock and with a menu bar as long as the window is open.
        // A test build stays out of the Dock; there it would only be a nameless "exec" block.
        NSApp.setActivationPolicy(AppInfo.isTest ? .accessory : .regular)
        window?.makeKeyAndOrderFront(nil)
        // Not with the cursor in the search field.
        DispatchQueue.main.async { [weak self] in self?.window?.makeFirstResponder(nil) }
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowWillClose(_ notification: Notification) {
        window?.contentView = nil
        window = nil
        // The views let go of their pictures first.
        DispatchQueue.main.async { Pictures.rest() }
        // Not at once: going in and out of the Dock quickly can leave blocks behind there that belong to nothing.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in if self?.window == nil { NSApp.setActivationPolicy(.accessory) } }
        settle()
    }

    /// Without a window Ikooniko only keeps running when there is something to do: an icon in the menu bar, or icons
    /// to watch. Out of sight then; opening the app brings the window back.
    private func settle() {
        // What someone started goes on: a pack on its way, or pictures that are being read.
        guard window == nil, library.progress == nil, OnlinePacks.shared.busy == nil, !Studio.shared.isReading, Updates.shared.state != .installing, !settings.values.staysInMenuBar, settings.values.follows == .nothing else { return }
        if !settings.values.reapplies && settings.values.joins != .itself || library.applied.isEmpty { NSApp.terminate(nil) }
    }

    func applicationWillTerminate(_ notification: Notification) {
        guard isReady else { return }
        // Halfway through applying: what is done is kept.
        if library.progress != nil { library.save() }
        settings.write()
        Studio.shared.writeDrafts()
        Log.shared.write()
    }

    private static func isOutdated(_ other: NSRunningApplication) -> Bool {
        guard let place = other.bundleURL, let file = other.executableURL, let started = other.launchDate,
              let changed = (try? FileManager.default.attributesOfItem(atPath: file.path))?[.creationDate] as? Date else { return true }
        return place.resolvingSymlinksInPath() != Bundle.main.bundleURL.resolvingSymlinksInPath() || changed > started
    }

    private static func quit(_ other: NSRunningApplication) -> Bool {
        other.terminate()
        let end = Date().addingTimeInterval(4)
        while !other.isTerminated, Date() < end { RunLoop.current.run(until: Date().addingTimeInterval(0.1)) }
        return other.isTerminated
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        guard window != nil else { return }
        // Apps may have come or gone meanwhile.
        Studio.shared.refresh()
        Studio.shared.goOnWhenAllowed()
    }

    // MARK: Menus

    private var isStartedByMac: Bool {
        CommandLine.arguments.contains("--background")
            || NSAppleEventManager.shared().currentAppleEvent?.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem)
    }

    private func showStatusItem(_ shows: Bool) {
        if !shows {
            if let statusItem { NSStatusBar.system.removeStatusItem(statusItem) }
            statusItem = nil
            return
        }
        guard statusItem == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "folder", accessibilityDescription: AppInfo.name)
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item
    }

    /// Built again every time it opens, so it is always up to date.
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        add(menu, L("Open Ikooniko…"), #selector(openWindow))
        if let release = Updates.shared.available { add(menu, L("Version %@ is available", release.version) + "…", #selector(showUpdate)) }
        if !library.waiting.isEmpty { add(menu, L("Put icons back (%d)…", library.waiting.count), #selector(putBack)) }
        let themes = NSMenu()
        for pack in library.packs + Looks.packs {
            if pack.id == Looks.packs[0].id, !library.packs.isEmpty { themes.addItem(.separator()) }
            add(themes, L(pack.name), #selector(tryTheme(_:))).representedObject = pack.id
        }
        let item = NSMenuItem(title: L("Themes"), action: nil, keyEquivalent: "")
        item.submenu = themes
        menu.addItem(item)
        menu.addItem(.separator())
        add(menu, L("Restart the Dock"), #selector(restartDock))
        add(menu, NuvikoFamily.nuvikoPlace == nil ? L("More apps…") : L("Open Nuviko"), #selector(openNuviko))
        add(menu, L("Open at login"), #selector(toggleLogin)).state = LoginItem.isOn ? .on : .off
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: L("Quit Ikooniko"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    @discardableResult private func add(_ menu: NSMenu, _ title: String, _ action: Selector, _ key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        menu.addItem(item)
        return item
    }

    @objc private func showUpdate() { openWindow(); Studio.shared.tab = .settings }
    @objc private func putBack() { Task { @MainActor in await library.reapply(quietly: false) } }
    /// To look at first; nothing changes until Apply.
    @objc private func tryTheme(_ item: NSMenuItem) {
        guard let pack = (item.representedObject as? String).flatMap(Follow.pack) else { return }
        openWindow()
        Task { @MainActor in
            // The list may still be on its way.
            for _ in 0..<100 where Studio.shared.apps.isEmpty { try? await Task.sleep(nanoseconds: 100_000_000) }
            Studio.shared.start(pack, appliesNow: false)
        }
    }
    @objc private func copyStyle() { Studio.shared.copyStyle() }
    @objc private func pasteStyle() { Studio.shared.pasteStyle() }
    @objc private func restartDock() { Library.restartDock() }
    @objc private func toggleLogin() { LoginItem.set(!LoginItem.isOn); if library.message != nil { openWindow() } }
        /// While typing, ⌘Z is about the text.
    private var typing: UndoManager? { (NSApp.keyWindow?.firstResponder as? NSTextView)?.undoManager }
    @objc private func undoChange() { if let typing, typing.canUndo { typing.undo() } else if Studio.shared.tab.hasDesign { Studio.shared.undo() } else { Studio.shared.bringBack() } }
    @objc private func redoChange() { if let typing, typing.canRedo { typing.redo() } else if Studio.shared.tab.hasDesign { Studio.shared.redo() } }
    @objc private func addTargets() { openWindow(); Studio.shared.askTargets() }
    @MainActor @objc private func openNuviko() { NuvikoFamily.openNuviko() }
    @objc private func openGuide() { GuideWindow.shared.open() }
    @objc private func newIcon() { openWindow(); Studio.shared.tab = .creator }
    @objc private func showPage(_ item: NSMenuItem) { openWindow(); Studio.shared.query = ""; Studio.shared.tab = Tab.forEveryone[item.tag] }
    @objc private func openPack() { openWindow(); Studio.shared.askPack() }

    private func makeMainMenu() {
        let main = NSMenu()
        func submenu(_ title: String) -> NSMenu {
            let item = NSMenuItem(), menu = NSMenu(title: title)
            item.submenu = menu
            main.addItem(item)
            return menu
        }
        let appMenu = submenu(AppInfo.name)
        appMenu.addItem(withTitle: L("About Ikooniko"), action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: L("Hide Ikooniko"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(withTitle: L("Quit Ikooniko"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        let file = submenu(L("File"))
        add(file, L("Add folders or apps…"), #selector(addTargets), "a").keyEquivalentModifierMask = [.command, .shift]
        add(file, L("Make an icon"), #selector(newIcon), "n")
        add(file, L("Open a theme…"), #selector(openPack), "o")

        let edit = submenu(L("Edit"))
        add(edit, L("Undo"), #selector(undoChange), "z")
        add(edit, L("Redo"), #selector(redoChange), "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: L("Cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: L("Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: L("Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(.separator())
        add(edit, L("Copy style"), #selector(copyStyle), "c").keyEquivalentModifierMask = [.command, .option]
        add(edit, L("Paste style"), #selector(pasteStyle), "v").keyEquivalentModifierMask = [.command, .option]
        edit.addItem(.separator())
        edit.addItem(withTitle: L("Select all"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")

        let view = submenu(L("View"))
        for (index, tab) in Tab.forEveryone.enumerated() { add(view, tab.title, #selector(showPage(_:)), "\(index + 1)").tag = index }

        let windows = submenu(L("Window"))
        windows.addItem(withTitle: L("Minimise"), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windows.addItem(withTitle: L("Close"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        NSApp.mainMenu = main
        NSApp.windowsMenu = windows

        let help = submenu(L("Help"))
        add(help, L("Guide"), #selector(openGuide), "?")
        NSApp.helpMenu = help
    }
}

/// The way to Nuviko, the app all others come together in.
extension NuvikoFamily {
    static var isDutch: Bool { let language = AppSettings.shared.values.language; return language == "nl" || (language == "system" && isDutchMac) }
    static var nuvikoPlace: URL? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: "io.github.catelixs.nuviko") }

    /// Without Nuviko: what other apps there are.
    @MainActor static func openNuviko() {
        if let place = nuvikoPlace { NSWorkspace.shared.openApplication(at: place, configuration: .init()) } else { show(dutch: isDutch) }
    }
}

enum LoginItem {
    static var isOn: Bool { SMAppService.mainApp.status == .enabled }

    static func set(_ on: Bool) {
        do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } } catch {
            Library.shared.message = L("Opening at login could not be changed: %@", error.localizedDescription)
        }
    }
}

#if DEBUG
/// `Ikooniko --snapshot <folder>`: goes through the window and keeps a picture of every page. Only drafts, nothing is changed on the Mac.
enum Snapshots {
    static func write(to folder: URL, window: NSWindow?) {
        guard AppInfo.isTest, let window else { print("Set IKOONIKO_HOME first"); return NSApp.terminate(nil) }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let studio = Studio.shared, settings = AppSettings.shared
        func look(_ theme: UITheme, _ appearance: UIAppearance) { settings.change { $0.uiTheme = theme; $0.uiAppearance = appearance } }
        func pick(_ name: String) { if let target = studio.targets.first(where: { $0.name == name || $0.url.lastPathComponent == name }) { studio.choose(target) } }
        var steps: [(String, () -> Void)] = [
            // IKOONIKO_SIZE: such as 820x600.
            ("size", { if let size = ProcessInfo.processInfo.environment["IKOONIKO_SIZE"]?.split(separator: "x").compactMap({ Double($0) }), size.count == 2 { window.setContentSize(NSSize(width: size[0], height: size[1])) } }),
            ("tour", { look(.standard, .dark); Tour.shared.start() }),
            ("tour-parts", { Tour.shared.next() }),
            ("tour-side", { Tour.shared.next(); Tour.shared.next() }),
            ("apps", { Tour.shared.finish() }),
            ("theme-tried", { studio.tryOut(Looks.packs[2]) }),
            ("more-styles", { studio.opened = ["styles"]; studio.page = .styles }),
            ("folder", { studio.opened = []; studio.forgetDrafts(); studio.tab = .folders; pick("Documents"); studio.change { $0.fill = .gradient; $0.colour = "#FF9F7C"; $0.colour2 = "#B565A7"; $0.choose(content: .symbol); $0.symbol = "paintbrush.fill" } }),
            ("styles", { studio.page = .styles; Library.shared.addColour("#12A89D"); Library.shared.addStyle("Mijn map", studio.current, category: "Mappen") }),
            ("creator", { studio.create() }),
            ("creator-text", { studio.change { $0 = Looks.restyle($0, as: Looks.all[5]); $0.choose(content: .text); $0.text = "Iko"; $0.font = "serif"; $0.opacity = 0.9; $0.shadow = 0.4 } }),
            ("creator-styles", { studio.page = .styles; studio.save(as: "Letters", isNew: true) }),
            ("library", { Library.shared.addStyle("Ster", Looks.start, category: "Werk"); if let id = studio.editing { Library.shared.changeStyle(id) { $0.isFavourite = true } }; studio.tab = .library }),
            ("place", { studio.placing = Looks.start }),
            ("picture", { studio.placing = nil; studio.tab = .apps; studio.page = .picture }),
            ("shape", { studio.page = .shape; pick("Curviko"); studio.change { $0.choose(fill: .gradient) } }),
            ("badge", { studio.page = .badge; studio.change { $0.badge = .symbol } }),
            ("themes", { studio.tab = .themes; studio.packID = Looks.packs[11].id }),
            ("online", {
                // IKOONIKO_PACKS: a folder with packs that were fetched before, as <id>.tgz.
                guard let folder = ProcessInfo.processInfo.environment["IKOONIKO_PACKS"] else { return }
                for source in OnlinePacks.all { Task { @MainActor in
                    do { try await OnlinePacks.shared.install(source, from: URL(fileURLWithPath: folder).appendingPathComponent(source.id + ".tgz")); print("PACK", source.id, Library.shared.packs.first { $0.id == source.id }?.icons.compactMap { $0.appName ?? $0.folder } ?? []) } catch { print("PACK", source.id, error) }
                } }
            }),
            ("wait-1", {}), ("wait-2", {}), ("wait-3", {}), ("wait-4", {}), ("wait-5", {}), ("wait-6", {}), ("wait-7", {}),
            ("online-ask", { if let pack = Follow.pack("online.numix") { studio.packID = pack.id; studio.start(pack, appliesNow: false) } }),
            ("online-numix", { studio.question = nil; if let pack = Follow.pack("online.numix") { studio.use(pack, fills: true, appliesNow: false) } }),
            ("online-whitesur", { studio.forgetDrafts(); if let pack = Follow.pack("online.whitesur") { studio.use(pack, fills: true, appliesNow: false) } }),
            ("online-papirus", { studio.forgetDrafts(); if let pack = Follow.pack("online.papirus") { studio.use(pack, fills: true, appliesNow: false) } }),
            ("online-colloid", { studio.forgetDrafts(); if let pack = Follow.pack("online.colloid") { studio.use(pack, fills: true, appliesNow: false) } }),
            ("online-folders", { studio.tab = .folders }),
            ("look", { studio.forgetDrafts(); studio.tab = .look }),
            ("settings", { settings.change { $0.developerMode = true }; studio.tab = .settings }),
            ("settings-more", { if let one = Setting.find("developer").first { studio.show(one) } }),
            ("themes-packs", { studio.changing = nil; studio.showPacks() }),
            ("inspector", { studio.tab = .inspector }),
            ("history", { Log.add(.change, "Nieuw icoon: Test", "/Applications/Test.app"); Log.add(.error, "Test", "Test"); studio.tab = .history }),
            ("tests", { studio.tab = .tests }),
            ("light", { look(.frost, .light); studio.page = .styles; studio.tab = .apps }),
            ("match", { look(.standard, .dark); studio.page = .styles; studio.tab = .apps; studio.matchAll() }),
            ("match-blend", { studio.chooseAllShown(); studio.match(idea: 2) }),
            ("match-dark", { studio.match(idea: 1) }),
            ("options", { if let app = studio.apps.first(where: { !$0.isProtected }) { studio.choose(app) }; studio.page = .shape; studio.opened = ["background", "picture", "colours"]; studio.change { $0.shape = .flower; $0.pattern = .waves } }),
            ("options-shapes", {
                let shapes: [Design.Shape] = [.rounded, .flower, .leaf, .drop, .shield, .hexagon], patterns = Design.Pattern.allCases, blends = Design.Blend.allCases
                for (index, app) in studio.apps.filter({ !$0.isProtected }).enumerated() {
                    studio.choose(app)
                    studio.change { $0 = Looks.all[[17, 18, 19, 20][index % 4]].app; if index % 3 > 0 { $0.choose(fill: .gradient); $0.shape = shapes[index % 6]; $0.size = 0.6; $0.pattern = patterns[index % 5]; $0.blend = blends[index % 3]; $0.colour3 = "#FF7DB4" } }
                }
                studio.page = .picture
            }),
            ("layers", {
                studio.create()
                studio.page = .picture
                window.setContentSize(NSSize(width: 1240, height: 1700))
                studio.change { $0.symbol = "cat.fill"; $0.shape = .circle; $0.depth = 0.5 }
                studio.add(layer: Layer { $0.kind = .text; $0.text = "🎩"; $0.x = 0; $0.y = 0.4; $0.size = 0.5 })
                studio.add(layer: Layer { $0.kind = .text; $0.text = "MIAU"; $0.x = 0.05; $0.y = -0.38; $0.turn = -8 })
            }),
            ("photo", {
                studio.tab = .folders; pick("Downloads"); studio.page = .picture
                // IKOONIKO_PHOTO: any photo.
                if let path = ProcessInfo.processInfo.environment["IKOONIKO_PHOTO"], let image = Images.add(URL(fileURLWithPath: path)) { studio.use(image: image) }
            }),
            ("photo-layers", { studio.add(.text); studio.bind(layer: 0, \.text).wrappedValue = "School"; studio.bind(layer: 0, \.size).wrappedValue = 0.6; studio.bind(layer: 0, \.x).wrappedValue = 0; studio.bind(layer: 0, \.y).wrappedValue = -0.2 }),
            // The mouse in this window only: drag the word, make it larger, click the photo under it and drag that.
            ("photo-mouse", {
                func mouse(_ from: CGPoint, _ to: CGPoint) {
                    let steps = from == to ? [from] : (0...6).map { CGPoint(x: from.x + (to.x - from.x) * Double($0) / 6, y: from.y + (to.y - from.y) * Double($0) / 6) }
                    func send(_ type: NSEvent.EventType, _ point: CGPoint) {
                        let height = window.contentView?.bounds.height ?? 0
                        if let event = NSEvent.mouseEvent(with: type, location: CGPoint(x: point.x, y: height - point.y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1), let view = window.contentView {
                            // Straight to the view: a window that is not in front would only come to the front.
                            switch type { case .leftMouseDown: view.mouseDown(with: event); case .leftMouseUp: view.mouseUp(with: event); default: view.mouseDragged(with: event) }
                        }
                        RunLoop.main.run(until: Date() + 0.03)
                    }
                    send(.leftMouseDown, steps[0]); steps.dropFirst().forEach { send(.leftMouseDragged, $0) }; send(.leftMouseUp, steps.last!)
                }
                func tell(_ what: String) { let now = studio.current; print("MOUSE", what, "open:", studio.layer.map(String.init) ?? "photo", "word:", now.layers.map { [$0.x, $0.y, $0.size] }, "photo:", [now.x, now.y, now.size]) }
                tell("start")
                mouse(CGPoint(x: 1055, y: 184), CGPoint(x: 1065, y: 164)); tell("word dragged 10 right, 20 up")
                mouse(CGPoint(x: 1010, y: 130), CGPoint(x: 1010, y: 130)); tell("photo clicked")
                mouse(CGPoint(x: 1010, y: 130), CGPoint(x: 1010, y: 150)); tell("photo dragged 20 down")
                mouse(CGPoint(x: 1065, y: 164), CGPoint(x: 1065, y: 164)); tell("word clicked")
                mouse(CGPoint(x: 1088, y: 170), CGPoint(x: 1108, y: 178)); tell("corner of the word dragged out")
            }),
            ("photo-small", { studio.layer = nil; studio.change { $0.cover(false) } }),
            ("rainbow", { window.setContentSize(NSSize(width: 1240, height: 800)); studio.tab = .apps; studio.page = .styles; studio.forgetDrafts(); studio.filter = .dock; studio.chooseAllShown(); studio.spread(.rainbow) }),
            ("effects", {
                studio.filter = .all
                let effects = Design.Effect.allCases, shapes: [Design.Shape] = [.squircle, .heart, .star]
                for (index, app) in studio.apps.filter({ !$0.isProtected }).enumerated() {
                    studio.choose(app)
                    if index < 6 { studio.use(Looks.all[21 + index % 3].design) } else {
                        studio.change { $0 = Design(); $0.effect = effects[index % 5]; if index % 2 == 0 { $0.choose(fill: .gradient); $0.shape = shapes[index % 3]; $0.size = 0.5; $0.depth = 0.8; $0.pattern = index % 4 == 0 ? .rays : .checks } }
                    }
                }
                studio.page = .shape
            }),
            ("signs", { studio.page = .styles; studio.tab = .folders; studio.chooseAllShown(); studio.addSigns(to: studio.folders) }),
            ("follow", { window.setContentSize(NSSize(width: 1240, height: 1700)); settings.change { $0.follows = .appearance }; studio.tab = .settings }),
            ("by-hand", { window.setContentSize(NSSize(width: 1240, height: 800)); look(.standard, .dark); Library.shared.byHand = studio.apps.filter { !$0.isProtected }.prefix(4).enumerated().map { HandWork(target: $1, design: Looks.all[10].app, icon: nil, isDone: $0 == 0) } }),
            ("find-settings", { Library.shared.byHand = []; studio.forgetDrafts(); studio.tab = .settings; studio.search = "update" }),
            ("find-nothing", { studio.search = "qqq" }),
            ("find-light", { if let one = Setting.find("developer").first { studio.show(one) } }),
            ("find-look", { if let one = Setting.find("transparency").first { studio.show(one) } }),
            ("themes-open", { studio.tab = .themes }),
            ("find-themes", { studio.search = "neon" }),
            ("own-theme", {
                studio.search = ""
                if let folder = studio.folders.first(where: { !$0.isProtected }) { studio.put(Looks.all[13].design(isFolder: true), on: [folder]) }
                let pack = Pack(name: "My theme", author: "Emma", icons: [.init(appName: "Other", design: Looks.all[10].app)])
                Library.shared.addPack(pack); (studio.tab, studio.packID) = (.themes, pack.id)
            }),
            ("own-theme-change", { studio.changing = Library.shared.packs.first }),
            ("fill", { studio.changing = nil; studio.tab = .themes; let pack = Looks.packs[5]; studio.question = .init(pack: pack, missing: Array(studio.apps.prefix(6)), fitting: .of(pack), appliesNow: false) }),
            ("own-theme-removed", { studio.changing = nil; if let pack = Library.shared.packs.first { Library.shared.removePack(pack.id) } }),
            ("twins", {
                // Two folders with one name, in the folder for test data.
                let places = ["Work/School", "Home/School"].map { AppInfo.support.appendingPathComponent("Folders/" + $0, isDirectory: true) }
                for place in places { try? FileManager.default.createDirectory(at: place, withIntermediateDirectories: true) }
                studio.drop(places); if let last = studio.folders.last(where: { $0.name == "School" }) { studio.choose(last) }
            }),
            ("earlier", {
                // A folder for test data: this one really gets a few icons.
                let place = AppInfo.support.appendingPathComponent("Folders/Holiday", isDirectory: true)
                try? FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
                studio.drop([place]); studio.page = .styles
                guard let target = studio.selected.first else { return }
                Task { @MainActor in for index in [2, 5, 13, 11] { await Library.shared.apply([(target, Looks.all[index].folder)]) } }
            }),
            ("joining", { studio.tab = .apps; let new: [Joining.App] = Array(studio.apps.filter { !$0.isProtected }.prefix(1).map { .init(target: $0, design: Looks.all[5].app) }); Task { @MainActor in Joining.shared.pretend(new) } }),
            ("examples", { studio.tab = .themes; studio.search = "vinceliuice"; Task { @MainActor in PackExamples.shared.get(OnlinePacks.all[0]) } }),
            ("examples-there", {}),
            ("guide", { Library.shared.byHand = []; GuideWindow.shared.open("paste") }),
            // Last: quitting has to work with this open.
            ("permission", { GuideWindow.shared.window?.close(); look(.standard, .dark); Library.shared.needsPermission = true })
        ]
        if Target.isDemo {
            func dress() {
                look(.standard, .dark)
                let symbols = ["star.fill", "doc.text.fill", "arrow.down", "film", "music.note", "photo.fill", "briefcase.fill", "paintbrush.fill", "gamecontroller.fill", "book.fill", "airplane", "leaf.fill", "camera.fill", "hammer.fill"]
                for (index, target) in studio.targets.enumerated() {
                    studio.choose(target)
                    studio.use(Looks.all[[11, 13, 14, 2, 5, 8, 7, 6, 3, 4, 12][index % 11]].design)
                    if target.isFolder { studio.change { $0.choose(content: .symbol); $0.symbol = symbols[(index - studio.apps.count) % symbols.count] } }
                }
            }
            steps = [
                ("icons", { dress(); if let app = studio.apps.first { studio.choose(app) } }),
                ("folders", { if let folder = studio.folders.last { studio.choose(folder) } }),
                ("creator", { studio.create(); studio.change { $0 = Looks.restyle($0, as: Looks.all[5]); $0.symbol = "leaf.fill"; $0.shadow = 0.4; $0.gloss = 0.3 } }),
                ("packs", { studio.forgetDrafts(); studio.tab = .themes; studio.packID = Looks.packs[5].id })
            ]
        }
        // IKOONIKO_STEPS: only these, with commas between them.
        if let only = ProcessInfo.processInfo.environment["IKOONIKO_STEPS"] { let names = only.split(separator: ",").map(String.init); steps = steps.filter { names.contains($0.0) } }
        func next(_ index: Int) {
            guard index < steps.count else { return NSApp.terminate(nil) }
            steps[index].1()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                capture(GuideWindow.shared.window.flatMap { $0.isVisible ? $0 : nil } ?? window, folder.appendingPathComponent(String(format: "%02d-", index) + steps[index].0 + ".png"))
                next(index + 1)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { next(0) }
    }

    private static func capture(_ window: NSWindow, _ file: URL) {
        // While the Mac is locked the screen gives white pictures: then the window draws itself.
        if ProcessInfo.processInfo.environment["IKOONIKO_LOCKED"] != nil {
            guard let view = (window.attachedSheet ?? window).contentView, let page = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
            view.cacheDisplay(in: view.bounds, to: page)
            try? page.representation(using: .png, properties: [:])?.write(to: file)
            return
        }
        typealias Capture = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage"),
              // 8: only this window, 1: without its shadow.
              let image = unsafeBitCast(symbol, to: Capture.self)(.null, 8, UInt32((window.attachedSheet ?? window).windowNumber), 1)?.takeRetainedValue() else { return }
        try? Bitmap.png(image)?.write(to: file)
    }
}

/// `Ikooniko --stress <folder with folders>`: someone in a hurry. Prints how long the window stood still and how much memory it takes.
enum Stress {
    static func start(_ app: AppDelegate, _ folder: URL) {
        guard AppInfo.isTest else { print("Set IKOONIKO_HOME first"); return NSApp.terminate(nil) }
        AppSettings.shared.change { $0.staysInMenuBar = true }
        let studio = Studio.shared
        var last = Date(), longest = 0.0
        let beat = Timer(timeInterval: 0.01, repeats: true) { _ in longest = max(longest, Date().timeIntervalSince(last)); last = Date() }
        RunLoop.main.add(beat, forMode: .common)
        func say(_ name: String) { print("STRESS \(name): \(memory()) MB, longest wait \(Int(longest * 1000)) ms"); fflush(stdout); longest = 0 }
        func again(_ times: Int, _ pause: Double, _ body: @escaping (Int) -> Void, then: @escaping () -> Void) {
            guard times > 0 else { return then() }
            body(times)
            DispatchQueue.main.asyncAfter(deadline: .now() + pause) { again(times - 1, pause, body, then: then) }
        }
        func wait(_ seconds: Double, _ name: String, _ then: @escaping () -> Void) { DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { say(name); then() } }
        func close() { NSApp.windows.first { $0.delegate === app }?.close() }
        func reopen(_ step: Int) { close(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { app.openWindow() } }
        let steps: [(@escaping () -> Void) -> Void] = [
            { next in wait(4, "started", next) },
            { next in again(100, 0.05, { studio.tab = Tab.forEveryone[$0 % Tab.forEveryone.count] }, then: { wait(1, "100 pages", next) }) },
            { next in
                studio.tab = .apps
                again(100, 0.02, { step in
                    studio.page = Studio.Page.allCases[step % 4]
                    studio.change(group: "s") { $0.size = 0.3 + Double(step) / 200 }
                }, then: { wait(1, "100 changes", next) })
            },
            { next in again(60, 0.03, { step in AppSettings.shared.change { $0.uiTheme = UITheme.allCases[step % UITheme.allCases.count]; $0.uiLook.corners = Double(step % 24) } }, then: { wait(1, "60 looks", next) }) },
            { next in studio.drop((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []); wait(3, "many folders", next) },
            { next in studio.spread(.rainbow); wait(3, "rainbow over them", next) },
            { next in again(30, 0.03, { step in studio.change(group: "t") { $0.colour = step % 2 == 0 ? "#FF0000" : "#00FF00" } }, then: { wait(1, "30 changes to all", next) }) },
            { next in studio.tab = .apps; again(25, 0.3, reopen, then: { wait(2, "25 windows", next) }) },
            { next in again(25, 0.3, reopen, then: { wait(2, "25 windows more", next) }) },
            { next in close(); wait(3, "closed", next) }
        ]
        func run(_ index: Int) {
            if index < steps.count { steps[index]({ run(index + 1) }) } else if CommandLine.arguments.contains("--stay") { print("READY"); fflush(stdout) } else { NSApp.terminate(nil) }
        }
        run(0)
    }

    private static func memory() -> Int {
        var info = task_vm_info_data_t(), count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) } }
        return result == KERN_SUCCESS ? Int(info.phys_footprint / 1_000_000) : 0
    }
}
#endif
