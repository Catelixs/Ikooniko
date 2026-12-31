import SwiftUI

/// Words that all have to be in a text, in any order. Capitals and accents do not matter.
struct Wanted {
    private let words: [String]
    var isEmpty: Bool { words.isEmpty }

    init(_ query: String) { words = Array(Set(Self.plain(String(query.prefix(200))).split(whereSeparator: \.isWhitespace).map(String.init))) }

    static func plain(_ text: String) -> String { text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil) }

    func fits(_ texts: [String]) -> Bool {
        let all = Self.plain(texts.joined(separator: "\n"))
        return words.allSatisfy { all.contains($0) }
    }

    /// A text in the code and what it is called in Dutch: both can be typed, whatever the language of the app is.
    static func both(_ english: String) -> [String] { [english, Translations.dutch[english]].compactMap { $0 } }
}

/// One setting that can be found with ⌘F.
struct Setting: Identifiable {
    let tab: Tab
    /// The heading above it, and its name: the English text of the code.
    let group: String, title: String
    /// What lights up, when the row itself is not always there.
    var row: String?
    /// Other words people may use, English and Dutch.
    var words = ""
    /// Below "More settings", which has to open first.
    var isInMore: Bool { tab == .settings && (group == "Backup" || group == "For developers") }
    var id: String { group + "|" + title }
    var spot: String { row ?? title }

    static func find(_ query: String) -> [Setting] {
        let wanted = Wanted(query)
        guard !wanted.isEmpty else { return [] }
        let found = all.filter { wanted.fits(Wanted.both($0.title) + Wanted.both($0.group) + [$0.words]) }
        // Its own name says more than another word for it.
        func isNamed(_ setting: Setting) -> Bool { wanted.fits(Wanted.both(setting.title)) }
        return found.filter(isNamed) + found.filter { !isNamed($0) }
    }

    /// A test looks whether every row of the two pages is in here.
    static let all: [Setting] = [
        .init(tab: .settings, group: "General", title: "Light or dark", words: "appearance mode theme night weergave donkere modus nacht uiterlijk"),
        .init(tab: .settings, group: "General", title: "Language", words: "english dutch nederlands engels translation vertaling"),
        .init(tab: .settings, group: "General", title: "Open at login", words: "start startup boot automatic opstarten automatisch inloggen aanzetten"),
        .init(tab: .settings, group: "General", title: "Icon in the menu bar", words: "menubar status bar top background menubalk bovenin achtergrond"),
        .init(tab: .settings, group: "General", title: "Notifications", words: "alerts messages sound berichten meldingen seintje waarschuwing"),
        .init(tab: .settings, group: "Your icons", title: "All icons are in place: %d", row: "Your icons", words: "lost gone missing check put back kwijt weg verdwenen controleren terugzetten"),
        .init(tab: .settings, group: "Your icons", title: "Apps that a theme has no icon for", words: "missing pack matching fill ontbreken pakket bijpassend aanvullen"),
        .init(tab: .settings, group: "Your icons", title: "New apps, when you use a theme", words: "installed install join automatic style geïnstalleerd nieuwe meedoen automatisch stijl vanzelf"),
        .init(tab: .settings, group: "Your icons", title: "Put icons back after updates", words: "reapply automatic again restore automatisch opnieuw herstellen bijwerken"),
        .init(tab: .settings, group: "Your icons", title: "You still see an old icon", words: "restart dock refresh cache wrong herstart vernieuwen verkeerd"),
        .init(tab: .settings, group: "Your icons", title: "Changing apps is not allowed", words: "permission access app management system settings privacy toestemming toegang rechten appbeheer systeeminstellingen"),
        .init(tab: .settings, group: "Backup", title: "Back to how it was", words: "restore everything original reset undo remove uninstall herstellen origineel alles ongedaan verwijderen"),
        .init(tab: .settings, group: "Icons that change by themselves", title: "Change by themselves", words: "automatic follow wallpaper light dark automatisch volgen meegaan achtergrond wallpaper licht donker"),
        .init(tab: .settings, group: "Icons that change by themselves", title: "Theme when light", row: "Change by themselves", words: "day automatic dag automatisch"),
        .init(tab: .settings, group: "Icons that change by themselves", title: "Theme when dark", row: "Change by themselves", words: "night automatic nacht automatisch"),
        .init(tab: .settings, group: "Icons that change by themselves", title: "Put the theme of now on your Mac", row: "Change by themselves", words: "try apply proberen toepassen"),
        .init(tab: .settings, group: "Backup", title: "Keep everything in one file", words: "backup save export copy new mac reservekopie bewaren opslaan exporteren nieuwe mac"),
        .init(tab: .settings, group: "Backup", title: "Put a backup back", words: "restore import open load herstellen importeren openen laden terugzetten"),
        .init(tab: .settings, group: "The family", title: "All apps in one place", row: "The family", words: "nuviko velieko curviko widiko dockiko catelixs"),
        .init(tab: .settings, group: "The family", title: "More apps in the same style", row: "The family", words: "nuviko velieko curviko widiko dockiko catelixs"),
        .init(tab: .settings, group: "Privacy", title: "Your images and settings", words: "files folder data finder tracking internet bestanden map gegevens volgen"),
        .init(tab: .settings, group: "About", title: "Help with everything", words: "guide manual question support uitleg handleiding vraag hulp"),
        .init(tab: .settings, group: "About", title: "How it works", words: "tour show around start rondleiding uitleg beginnen"),
        .init(tab: .settings, group: "About", title: "Version", words: "update beta number bijwerken nummer versie"),
        .init(tab: .settings, group: "About", title: "New versions", words: "update check download bijwerken controleren"),
        .init(tab: .settings, group: "About", title: "Check once a day", words: "update automatic check automatisch bijwerken controleren"),
        .init(tab: .settings, group: "About", title: "Ikooniko is free and stays free", words: "donate donation coffee ko-fi support money doneren koffie steunen geld gratis"),
        .init(tab: .settings, group: "For developers", title: "Developer Mode", words: "technical errors history log tests technisch fouten geschiedenis logboek ontwikkelaar"),
        .init(tab: .look, group: "App style", title: "Start with a theme", words: "window colours skin frost light dark venster kleuren thema uiterlijk"),
        .init(tab: .look, group: "App style", title: "Surprise me", words: "random new look willekeurig verras nieuw"),
        .init(tab: .look, group: "App style", title: "Same look as %@", row: "Start with a theme", words: "nuviko velieko widiko family copy take over familie overnemen zelfde"),
        .init(tab: .look, group: "Make it your own", title: "Colour of buttons", words: "accent color tint accentkleur knoppen kleur"),
        .init(tab: .look, group: "Make it your own", title: "Background", words: "window color wallpaper venster kleur achtergrond"),
        .init(tab: .look, group: "Make it your own", title: "Corners", words: "round radius square rond hoekig afgerond"),
        .init(tab: .look, group: "Make it your own", title: "Panels", words: "transparency transparent opacity see-through glass doorzichtig transparantie glas dekking"),
        .init(tab: .look, group: "Make it your own", title: "Pictures", words: "size large small themes grootte groter kleiner voorbeelden"),
        .init(tab: .look, group: "Make it your own", title: "Letters", words: "font text type lettertype tekst"),
        .init(tab: .look, group: "Make it your own", title: "Effect", words: "animation stars snow moving animatie sterren sneeuw bewegen"),
        .init(tab: .look, group: "Make it your own", title: "Names below the pictures", words: "titles labels text titels namen tekst")
    ]
}

extension Studio {
    /// To the setting itself: the right page, at the right place, lit up for a moment.
    func show(_ setting: Setting) {
        tab = setting.tab
        search = ""
        if setting.isInMore { opened.insert("settings") }
        spot = L(setting.spot)
        spotEnd?.cancel()
        let end = DispatchWorkItem { [weak self] in self?.spot = nil }
        spotEnd = end
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5, execute: end)
    }
}

extension Pack {
    /// By name in both languages, maker or description.
    func fits(_ wanted: Wanted) -> Bool { wanted.fits(Wanted.both(name) + [author] + Wanted.both(about)) }
}

private struct SpotKey: EnvironmentKey { static let defaultValue: String? = nil }
extension EnvironmentValues {
    /// The name of the row that lights up.
    var spot: String? {
        get { self[SpotKey.self] }
        set { self[SpotKey.self] = newValue }
    }
}

/// Lights up when it is the one someone looked for.
struct Spot: ViewModifier {
    let title: String
    @Environment(\.spot) private var spot
    @Environment(\.style) private var style

    func body(content: Content) -> some View {
        content
            .background(RoundedRectangle(cornerRadius: 7).fill(style.accentColor.opacity(spot == title ? 0.35 : 0)).padding(.horizontal, -7).padding(.vertical, -4).animation(.easeInOut(duration: 0.3), value: spot))
            .id("spot:" + title)
    }
}

/// A page with settings: the search field above it, and what it finds in the place of the page.
struct Searchable<Content: View>: View {
    @ObservedObject var studio: Studio
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                Picker(L("Settings"), selection: $studio.tab) {
                    Text(L("General")).tag(Tab.settings)
                    Text(Tab.look.title).tag(Tab.look)
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize().explained(L("The settings of Ikooniko, or how its window looks."))
                SearchField(text: $studio.search, prompt: L("Search all settings"))
            }
            .frame(maxWidth: 560).padding(.horizontal, 24)
            if Wanted(studio.search).isEmpty {
                ScrollViewReader { reader in
                    ScrollView { content }
                        .environment(\.spot, studio.spot)
                        .onAppear { go(reader) }
                        .onChange(of: studio.spot) { go(reader) }
                }
            } else { results }
        }
    }

    private func go(_ reader: ScrollViewProxy) {
        guard let spot = studio.spot else { return }
        // The page is only just there.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { reader.scrollTo("spot:" + spot, anchor: .center) }
    }

    private var results: some View {
        let found = Setting.find(studio.search)
        return ScrollView {
            VStack(spacing: 6) {
                if found.isEmpty {
                    Image(systemName: "magnifyingglass").font(.system(size: 26)).foregroundColor(.quiet).padding(.top, 60)
                    Text(L("Nothing found for “%@”", studio.search)).familyHeading(15)
                    Button(L("Show everything")) { studio.search = "" }
                }
                ForEach(found) { Result(setting: $0, studio: studio) }
            }
            .frame(maxWidth: 560).frame(maxWidth: .infinity).padding(.vertical, 4)
        }
    }

    private struct Result: View {
        let setting: Setting
        @ObservedObject var studio: Studio
        @Environment(\.style) private var style
        @Local private var isHovered = false

        /// Without the place for a number or a name.
        private var title: String { L(setting.title).replacingOccurrences(of: ": %d", with: "").replacingOccurrences(of: "%@", with: "…") }

        var body: some View {
            Button { studio.show(setting) } label: {
                HStack(spacing: 10) {
                    Image(systemName: setting.tab.symbol).foregroundColor(style.accentColor).frame(width: 20)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(title)
                        Text(setting.tab.title + (L(setting.group) == setting.tab.title ? "" : " › " + L(setting.group))).font(.system(size: 11)).foregroundColor(.quiet)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.system(size: 11)).foregroundColor(.quiet)
                }
                .padding(.horizontal, 12).frame(minHeight: 44)
                .background(style.shape(0.6).fill(isHovered ? style.accentColor.opacity(0.22) : Color(nsColor: style.box)))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).onHover { isHovered = $0 }
        }
    }
}
