import SwiftUI
import UniformTypeIdentifiers

/// The window: a sidebar with the parts, the page, and a row with the actions that always apply.
struct MainView: View {
    @ObservedObject private var studio = Studio.shared
    @ObservedObject private var library = Library.shared
    @ObservedObject private var settings = AppSettings.shared
    @ObservedObject private var updates = Updates.shared
    @ObservedObject private var tour = Tour.shared
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject private var backdrop = Backdrop.shared
    @ObservedObject private var joining = Joining.shared
    @Local private var isTargeted = false
    @Local private var isNarrow = false
    /// Two apps fit next to each other on most screens.
    static let smallest = NSSize(width: 820, height: 600), roomy = 1060.0

    var body: some View {
        let style = Style(settings.values, dark: colorScheme == .dark, mood: backdrop.mood)
        HStack(spacing: 0) {
            Sidebar(studio: studio, settings: settings).frame(width: isNarrow ? 76 : 200).tourSpot(.parts)
            if !style.isCalm { Rectangle().fill(Color(nsColor: style.border)).frame(width: 1) }
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(studio.title).familyHeading(25).lineLimit(1).minimumScaleFactor(0.7).accessibilityAddTraits(.isHeader)
                    if !studio.about.isEmpty { Text(studio.about).font(.system(size: 12)).foregroundColor(style.quiet) }
                }
                .frame(maxWidth: .infinity, alignment: .leading).pageEdges().padding(.top, 8).frame(height: 76)
                Group {
                    switch studio.tab {
                    case .apps: IconsPage(isFolders: false, studio: studio, library: library)
                    case .folders: IconsPage(isFolders: true, studio: studio, library: library)
                    case .creator: CreatorPage(studio: studio, library: library)
                    case .library: LibraryPage(studio: studio, library: library)
                    case .themes: PacksPage(studio: studio, library: library)
                    case .look: LookPage(settings: settings, studio: studio)
                    case .settings: SettingsPage(settings: settings, library: library, studio: studio)
                    case .inspector: InspectorPage(studio: studio, library: library)
                    case .history: HistoryPage()
                    case .tests: TestsPage(studio: studio, library: library)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity).tourSpot(.page)
                footer(style).pageEdges().frame(height: 56)
            }
        }
        .overlay { if isTargeted { style.shape().strokeBorder(style.accentColor, lineWidth: 3).padding(6).allowsHitTesting(false) } }
        .onDrop(of: Drop.types, isTargeted: $isTargeted) { Drop.handle($0) }
        .sheet(isPresented: $library.needsPermission) { PermissionSheet(studio: studio, library: library).environment(\.style, style).familyLook(style.family).tint(style.accentColor) }
        .background { Color.clear.sheet(isPresented: Binding(get: { studio.placing != nil }, set: { if !$0 { studio.placing = nil } })) {
            if let design = studio.placing { PlaceSheet(design: design, studio: studio).environment(\.style, style).familyLook(style.family).tint(style.accentColor) }
        } }
        .background { Color.clear.sheet(isPresented: Binding(get: { !library.byHand.isEmpty }, set: { if !$0 { library.byHand = [] } })) {
            ByHandSheet(studio: studio, library: library).environment(\.style, style).familyLook(style.family).tint(style.accentColor)
        } }
        .accessibilityHidden(tour.step != nil)
        .overlayPreferenceValue(TourSpots.self) { TourView(spots: $0) }
        .frame(minWidth: Self.smallest.width, minHeight: Self.smallest.height)
        .onGeometryChange(for: Bool.self) { $0.size.width < Self.roomy } action: { isNarrow = $0 }
        .environment(\.isNarrow, isNarrow)
        .background(ThemeBackground(style: style))
        .environment(\.style, style)
        .familyLook(style.family)
        .tint(style.accentColor)
        // Nothing for the standard letters: a design here would also undo the round headings.
        .fontDesign(settings.values.uiLook.letters == .standard ? nil : settings.values.uiLook.letters.design)
        .ignoresSafeArea()
        // Every text is made again in the new language.
        .id(settings.values.language)
    }

    private var rematch: Int? { let count = backdrop.isQuiet || backdrop.looks.isEmpty ? 0 : studio.outdated.count; return count > 0 ? count : nil }

    private func footer(_ style: Style) -> some View {
        let pending = studio.pending
        return HStack(spacing: 10) {
            if let progress = library.progress {
                ProgressView(value: Double(progress.done), total: Double(progress.total)).frame(width: 160)
                Text(L("%d of %d icons", progress.done, progress.total)).foregroundColor(style.quiet).monospacedDigit()
            } else if studio.isReading {
                ProgressView().controlSize(.small)
                Text(L("Reading…")).foregroundColor(style.quiet)
            } else if let message = library.message {
                Text(message).lineLimit(2)
                Button(L("OK")) { library.message = nil }.controlSize(.small)
            } else if library.showsRemoved, let removed = studio.lastRemoved {
                Text(removed.text).lineLimit(1)
                Button(L("Undo")) { studio.bringBack() }.controlSize(.small)
                Button(L("OK")) { library.showsRemoved = false }.controlSize(.small)
            } else if !library.waiting.isEmpty {
                Text(L("Icons removed by an update: %d", library.waiting.count)).foregroundColor(style.notice)
                Button(L("Put back…")) { Task { await library.reapply(quietly: false) } }.controlSize(.small).explained(L("Puts your icons back that an update removed."))
            } else if library.suggestsDock {
                Text(L("Done! Does the Dock still show the old icon?"))
                Button(L("Restart the Dock")) { Library.restartDock() }.controlSize(.small).explained(L("Starts the Dock again so it shows the new icons. Your Dock is gone for a moment."))
                Button(L("Not needed")) { library.suggestsDock = false }.controlSize(.small)
            } else if !joining.waiting.isEmpty {
                let text = joining.waiting.count == 1 ? L("New: %@. Same style as your other apps?", joining.waiting[0].target.name) : L("New apps: %d. Same style as your other apps?", joining.waiting.count)
                Text(text).lineLimit(1).help(text)
                Button(L("Show it")) { joining.join() }.controlSize(.small).explained(L("Gives it the style in the window first. Nothing changes until you click Apply."))
                Button(L("Not needed")) { joining.dismiss() }.controlSize(.small)
            } else if let count = rematch {
                Text(L("You have another wallpaper. Icons that can match it: %d", count))
                Button(L("Match again")) { studio.matchAgain() }.controlSize(.small).explained(L("Gives those icons the colours of your new wallpaper. Nothing changes until you click Apply."))
                Button(L("Not needed")) { backdrop.isQuiet = true }.controlSize(.small)
            } else {
                // The title says it already.
                if studio.waitingHere == 0 {
                    Text(pending.isEmpty && library.applied.isEmpty ? L("Nothing changed yet") : pending.isEmpty ? L("Everything on your Mac is up to date") : pending.count == 1 ? L("1 change is not on your Mac yet") : L("%d changes are not on your Mac yet", pending.count))
                        .font(.system(size: 12)).foregroundColor(style.quiet)
                }
                if let release = updates.available { Button(L("Version %@ is available", release.version)) { studio.tab = .settings }.buttonStyle(.link).font(.system(size: 12)) }
            }
            Spacer()
            if studio.tab.hasDesign {
                if studio.tab != .creator, pending.count > 1 { Button(L("Discard all")) { studio.forgetDrafts() }.disabled(studio.isBusy).explained(L("Forgets every change that is not on your Mac yet. Your Mac stays as it is.")) }
                Button { studio.undo() } label: { Image(systemName: "arrow.uturn.backward") }.disabled(!studio.canUndo).explained(L("Takes back your last change in this window.")).accessibilityLabel(L("Undo"))
                Button { studio.redo() } label: { Image(systemName: "arrow.uturn.forward") }.disabled(!studio.canRedo).explained(L("Does the change again that you took back.")).accessibilityLabel(L("Redo"))
                // The button in the panel is for what is selected.
                if studio.offersAll {
                    Button(L("Apply all (%d)", pending.count)) { studio.apply(studio.draftTargets) }.buttonStyle(.familyMain).disabled(studio.isBusy)
                        .explained(L("Puts every new icon on your Mac. With Original you always get the old one back."))
                }
            } else if studio.tab == .themes {
                Button { studio.askPack() } label: { Label(L("Open a theme…"), systemImage: "square.and.arrow.down") }.explained(L("Opens a theme file of yourself or someone else."))
            }
        }
        .controlSize(.large)
    }
}

/// The parts, with the technical ones below their own heading.
private struct Sidebar: View {
    @ObservedObject var studio: Studio
    @ObservedObject var settings: AppSettings
    @Environment(\.style) private var style
    @Environment(\.isNarrow) private var isNarrow

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if isNarrow { Color.clear.frame(height: 56) } else { HStack(spacing: 7) {
                Text(AppInfo.name).familyHeading(18)
                Text("Beta").font(.system(size: 10, weight: .semibold)).padding(.horizontal, 5).padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 5).fill(style.accentColor.opacity(0.28)))
            }
            .padding(.horizontal, 10).padding(.top, 48).padding(.bottom, 14) }
            ForEach(Tab.forEveryone.filter { $0 != .settings }, id: \.self) { item($0) }
            if settings.values.developerMode {
                if isNarrow { Divider().padding(.vertical, 8) } else { Text(L("Developer").uppercased()).font(.system(size: 10, weight: .semibold)).foregroundColor(.quiet)
                    .padding(.horizontal, 10).padding(.top, 18).padding(.bottom, 4) }
                ForEach(Tab.forDevelopers, id: \.self) { item($0) }
            }
            Spacer()
            row(NuvikoFamily.nuvikoPlace == nil ? L("More apps…") : L("Open Nuviko"), "square.stack.3d.up", isOn: false, count: 0, help: L("The other free apps of the family, in one place.")) { NuvikoFamily.openNuviko() }
            item(.settings)
            // On one line when that fits. A link ignores lineLimit, and wide letters need two.
            if !isNarrow {
                ViewThatFits(in: .horizontal) {
                    CoffeeNote(dutch: NuvikoFamily.isDutch).fixedSize()
                    CoffeeNote(dutch: NuvikoFamily.isDutch)
                }
                .font(.system(size: 11)).padding(.leading, 10).padding(.trailing, -6)
            }
        }
        .padding(.horizontal, 10).padding(.bottom, 14)
        .background(style.sidebar)
    }

    private func item(_ tab: Tab) -> some View {
        // Changes that still have to be applied.
        let count = tab == .apps || tab == .folders ? studio.draftTargets.filter { $0.isFolder == (tab == .folders) }.count : 0
        return row(tab.title, tab.symbol, isOn: studio.tab == tab || tab == .settings && studio.tab == .look, count: count, help: tab.about.isEmpty ? nil : tab.about) { studio.query = ""; studio.tab = tab }
    }

    private func row(_ title: String, _ symbol: String, isOn: Bool, count: Int, help: String?, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: symbol).font(.system(size: 13, weight: .semibold)).foregroundColor(isOn ? style.accentColor : .quiet).frame(width: 18)
                if !isNarrow {
                    Text(title).font(.system(size: 13, weight: isOn ? .bold : .medium, design: style.headings)).lineLimit(1)
                    Spacer(minLength: 0)
                }
                if count > 0, !isNarrow {
                    Text("\(count)").font(.system(size: 11, weight: .bold)).foregroundColor(style.onAccent).padding(.horizontal, 6).padding(.vertical, 1)
                        .background(Capsule().fill(style.accentColor)).accessibilityLabel(L("%d changes are not on your Mac yet", count))
                }
            }
            .padding(.horizontal, isNarrow ? 0 : 10).frame(maxWidth: isNarrow ? .infinity : nil).frame(height: 34)
            .overlay(alignment: .topTrailing) { if count > 0, isNarrow { Circle().fill(style.accentColor).frame(width: 8, height: 8).padding(5).accessibilityLabel(L("%d changes are not on your Mac yet", count)) } }
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(isOn ? style.chosen : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).explained(isNarrow ? title + (help.map { "\n" + $0 } ?? "") : help).accessibilityLabel(count > 0 ? title + ", " + L("%d changes are not on your Mac yet", count) : title)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

enum Permission {
    /// "App Management": macOS asks once whether an app may change other apps.
    static func open() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AppBundles") { NSWorkspace.shared.open(url) }
    }
}

/// Shown when macOS stopped a change: what to do, step by step.
struct PermissionSheet: View {
    @ObservedObject var studio: Studio
    @ObservedObject var library: Library
    @Environment(\.style) private var style

    var body: some View {
        let replaced = AppInfo.wasReplaced
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: replaced ? "arrow.clockwise.circle.fill" : "hand.raised.circle.fill").font(.system(size: 34)).foregroundColor(style.accentColor)
                Text(replaced ? L("Ikooniko has to start again") : L("Your Mac wants your permission first")).familyHeading(18)
            }
            if replaced {
                Text(L("There is a new version of Ikooniko in place of this one. After a restart everything works again; your changes stay.")).fixedSize(horizontal: false, vertical: true)
            } else {
                Text(L("An icon is part of an app, and macOS only lets apps you trust change other apps. You do this once.")).fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 10) {
                    step(1, L("Click Open System Settings. You come to App Management."))
                    step(2, L("Turn on Ikooniko. Not in the list? Click + and choose Ikooniko."))
                    step(3, L("Does macOS want to quit Ikooniko? That is fine, your changes stay."))
                }
                Note(L("Ikooniko is on, but it still does not work? Then remove it from the list with − and add it again. This can happen after a new version."))
            }
            HStack {
                Button(L("Later")) { library.needsPermission = false }.keyboardShortcut(.cancelAction)
                if !replaced { Button(L("More help")) { GuideWindow.shared.open("permission") } }
                Spacer()
                if replaced {
                    Button(L("Restart Ikooniko")) { restart() }.buttonStyle(.familyMain).keyboardShortcut(.defaultAction)
                } else {
                    Button(L("Try again")) { studio.tryAgain() }
                    Button(L("Open System Settings")) { Permission.open() }.buttonStyle(.familyMain).keyboardShortcut(.defaultAction)
                }
            }
            .controlSize(.large)
        }
        .padding(24).frame(width: 620)
    }

    private func step(_ number: Int, _ text: String) -> some View { StepRow(number: number) { Text(text).fixedSize(horizontal: false, vertical: true) } }

    private func restart() {
        studio.writeDrafts()
        if !AppInfo.isTest { Updater.reopenAfterQuit(withWindow: true) }
        library.needsPermission = false
        NSApp.terminate(nil)
    }
}

/// Files, and pictures straight from a website or another app.
enum Drop {
    static let types: [UTType] = [.fileURL, .image]

    static func handle(_ providers: [NSItemProvider], on target: Target? = nil) -> Bool {
        let files = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }
        if !files.isEmpty {
            var urls = [URL?](repeating: nil, count: files.count)
            let group = DispatchGroup()
            for (index, file) in files.enumerated() {
                group.enter()
                _ = file.loadObject(ofClass: URL.self) { url, _ in DispatchQueue.main.async { urls[index] = url; group.leave() } }
            }
            group.notify(queue: .main) { Studio.shared.drop(urls.compactMap { $0 }, on: target) }
            return true
        }
        guard let picture = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.image.identifier) }) else { return false }
        picture.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
            DispatchQueue.main.async {
                if let image = data.flatMap(Images.add) { Studio.shared.use(image: image, on: target) } else { Library.shared.message = L("This image could not be read.") }
            }
        }
        return true
    }
}

// MARK: - Settings

struct SettingsPage: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var library: Library
    @ObservedObject var studio: Studio
    @Local private var opensAtLogin = LoginItem.isOn
    @Local private var asksRestore = false
    /// Icons that are not where Ikooniko put them.
    @Local private var lost = 0
    /// macOS said no to notifications.
    @Local private var isRefused = false

    private func look() { lost = library.lost.count }

    /// One that was removed meanwhile stays visible as nothing chosen.
    private func themes(_ now: String) -> [(String, String)] {
        let all = (library.packs + Looks.packs).map { ($0.id, L($0.name)) }
        return all.contains { $0.0 == now } ? all : [(now, L("None"))] + all
    }

    private func notify(_ on: Bool) {
        guard on else { settings.change { $0.notifies = false }; return }
        Task { @MainActor in
            let isAllowed = await Notices.ask()
            isRefused = !isAllowed
            settings.change { $0.notifies = isAllowed }
        }
    }

    var body: some View {
        Searchable(studio: studio) {
            VStack(spacing: 18) {
                SettingsGroup(L("General")) {
                    MenuRow(L("Light or dark"), help: L("Makes the window light or dark, or lets it follow your Mac."), Binding(get: { settings.values.uiAppearance }, set: { new in settings.change { $0.uiAppearance = new } }), UIAppearance.allCases.map { ($0, $0.title) })
                    MenuRow(L("Language"), help: L("The language of Ikooniko. Your other apps stay as they are."), Binding(get: { settings.values.language }, set: { new in settings.change { $0.language = new } }), [("system", L("Like my Mac")), ("en", "English"), ("nl", "Nederlands")])
                    SwitchRow(L("Open at login"), help: L("Starts Ikooniko out of sight when you log in, so your icons come back after updates."), Binding(get: { opensAtLogin }, set: { on in
                        LoginItem.set(on)
                        opensAtLogin = LoginItem.isOn
                    }))
                    SwitchRow(L("Icon in the menu bar"), help: L("Puts a small folder at the top of your screen, to open Ikooniko quickly."), Binding(get: { settings.values.staysInMenuBar }, set: { on in settings.change { $0.staysInMenuBar = on } }))
                    Note(L("Without it, Ikooniko is only in the Dock while its window is open."))
                    SwitchRow(L("Notifications"), help: L("Sends a message when icons were put back, or when one needs you."), Binding(get: { settings.values.notifies }, set: notify))
                    if isRefused {
                        Row(L("macOS does not allow notifications of Ikooniko"), help: L("Opens the page of macOS where you allow notifications.")) { Button(L("Open System Settings")) { Notices.openSettings() } }
                    } else { Note(L("Only when icons were put back after an update, or when one needs you.")) }
                }
                SettingsGroup(L("Your icons")) {
                    let count = library.applied.count, lost = lost
                    Row(count == 0 ? L("No icons changed yet") : lost == 0 ? L("All icons are in place: %d", count) : L("Icons that are gone: %d", lost), help: L("Looks whether every icon is still where Ikooniko put it.")) {
                        if lost > 0 { Button(L("Put back…")) { Task { @MainActor in await library.reapply(quietly: false); look() } }.disabled(studio.isBusy) } else if count > 0 { Button(L("Check now")) { look() } }
                    }
                    MenuRow(L("Apps that a theme has no icon for"), help: L("What happens when a theme misses an app: ask you, make a matching icon, or leave it."), Binding(get: { settings.values.fills }, set: { new in settings.change { $0.fills = new } }), Filling.allCases.map { ($0, $0.title) })
                    MenuRow(L("New apps, when you use a theme"), help: L("What happens when you install an app while your icons have one style."), Binding(get: { settings.values.joins }, set: { new in settings.change { $0.joins = new } }), Joining.Way.allCases.map { ($0, $0.title) })
                    Note(L("A new app can get the same style as your other apps. Apps that need your password always wait for you."))
                    SwitchRow(L("Put icons back after updates"), help: L("Puts your icon back when an update of an app removes it."), Binding(get: { settings.values.reapplies }, set: { on in settings.change { $0.reapplies = on } }))
                    Note(L("An update of an app brings its own icon back. Ikooniko notices this and puts yours back. For that it keeps running out of sight when you close the window; Quit Ikooniko stops it."))
                    Row(L("You still see an old icon"), help: L("Starts the Dock again so it shows the new icons. Your Dock is gone for a moment.")) { Button(L("Restart the Dock")) { Library.restartDock() } }
                    Row(L("Changing apps is not allowed"), help: L("Opens the page of macOS where you allow Ikooniko to change icons.")) { Button(L("Open System Settings")) { Permission.open() } }
                }
                SettingsGroup(L("Icons that change by themselves")) {
                    let values = settings.values
                    MenuRow(L("Change by themselves"), help: L("Lets your icons follow your wallpaper, or light and dark. Off: they only change when you click Apply."), Binding(get: { values.follows }, set: { new in settings.change { $0.follows = new } }), Follow.Kind.allCases.map { ($0, $0.title) })
                    switch values.follows {
                    case .nothing: Note(L("Off: your icons only change when you click Apply."))
                    case .wallpaper: Note(L("Icons that you matched get the colours of your new wallpaper, at most every half hour."))
                    case .appearance:
                        MenuRow(L("Theme when light"), help: L("The theme your icons get when your Mac turns light."), Binding(get: { values.lightPack }, set: { new in settings.change { $0.lightPack = new } }), themes(values.lightPack))
                        MenuRow(L("Theme when dark"), help: L("The theme your icons get when your Mac turns dark."), Binding(get: { values.darkPack }, set: { new in settings.change { $0.darkPack = new } }), themes(values.darkPack))
                        Row(L("Put the theme of now on your Mac"), help: L("Shows the theme on your icons first. Nothing changes until you click Apply.")) { Button(L("Try it first")) { if let pack = Follow.pack(Follow.isDark ? values.darkPack : values.lightPack) { studio.tryOut(pack) } } }
                        Note(L("Icons with one of these two themes change along when your Mac turns light or dark."))
                    }
                    if values.follows != .nothing { Note(L("Your Dock disappears for a moment then. Icons you made yourself, and apps that need your password, stay as they are. For this Ikooniko keeps running out of sight.")) }
                }
                SettingsGroup(L("The family")) {
                    if NuvikoFamily.nuvikoPlace != nil {
                        Row(L("All apps in one place"), help: L("Opens Nuviko, where you find all apps of the family.")) { Button(L("Open Nuviko")) { NuvikoFamily.openNuviko() } }
                        Note(L("Nuviko updates Ikooniko and the other apps, and gives them all the same style."))
                    } else {
                        Row(L("More apps in the same style"), help: L("Shows the other free apps of the family.")) { Button(L("Show them…")) { NuvikoFamily.openNuviko() } }
                    }
                }
                SettingsGroup(L("Privacy")) {
                    Note(L("No account, no ads, no tracking. Your images and settings stay on this Mac. Ikooniko only goes online to look for a new version, which you can turn off below, and to get an icon pack, or examples of it, when you ask for one."))
                    Row(L("Your images and settings"), help: L("Shows the folder in Finder where Ikooniko keeps everything.")) { Button(L("Show in Finder")) { NSWorkspace.shared.activateFileViewerSelecting([AppInfo.support]) } }
                }
                SettingsGroup(L("About")) {
                    Row(L("Help with everything"), help: L("Opens the guide, with short answers to common questions.")) { Button(L("Open the guide")) { GuideWindow.shared.open() } }
                    Row(L("How it works"), help: L("Walks you through the window in less than a minute.")) { Button(L("Show me around")) { Tour.shared.start() } }
                    UpdateSettings()
                    Row(L("Ikooniko is free and stays free")) { CoffeeButton(dutch: NuvikoFamily.isDutch) }
                }
                More("settings", studio, title: L("More settings"), help: L("A backup, everything back to how it was, and technical pages.")) {
                    SettingsGroup(L("Backup")) {
                        Row(L("Keep everything in one file"), help: L("Saves your settings, library, themes and icons in one file, at a place you choose.")) { Button(L("Save…")) { studio.askBackup() } }
                        Row(L("Put a backup back"), help: L("Opens a file you saved before. Your icons first wait until you click Apply.")) { Button(L("Choose…")) { studio.askReadBackup() } }
                        Note(L("With your settings, library, themes and which icon goes where. Handy for a new Mac. Your icons first wait until you click Apply."))
                        Row(L("Back to how it was"), help: L("Gives every app and folder the icon back that it had before Ikooniko. Asks you first.")) { Button(L("Restore everything…")) { asksRestore = true }.disabled(library.applied.isEmpty || studio.isBusy) }
                    }
                    SettingsGroup(L("For developers")) {
                        SwitchRow(L("Developer Mode"), help: L("Adds pages with technical details, a history and tests to the sidebar."), Binding(get: { settings.values.developerMode }, set: { on in settings.change { $0.developerMode = on } }))
                        Note(L("Adds technical details of apps, a history with errors, and tests to the sidebar. You do not need it to change icons."))
                    }
                }
            }
            .frame(maxWidth: 560).padding(.vertical, 6).frame(maxWidth: .infinity)
        }
        .onAppear(perform: look)
        .onReceive(library.$applied) { _ in DispatchQueue.main.async(execute: look) }
        .alert(L("Restore all original icons?"), isPresented: $asksRestore) {
            Button(L("Restore everything")) { studio.restoreEverything() }
            Button(L("Cancel"), role: .cancel) {}
        } message: { Text(L("All apps and folders get the icon back that they had before Ikooniko. Your styles and themes stay.")) }
    }
}
