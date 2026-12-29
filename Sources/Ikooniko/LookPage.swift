import SwiftUI

/// The other apps of the family on this Mac, to take their look over. Only reads their settings.
struct Relative {
    let name: String, theme: UITheme, look: UILook, appearance: UIAppearance

    private struct Settings: Decodable { let uiTheme: UITheme; let uiAppearance: UIAppearance?; let uiLook: UILook? }

    static func all() -> [Relative] {
        guard !AppInfo.isTest else { return [] }
        return ["Nuviko", "Velieko", "Widiko"].compactMap { name in
            let file = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/\(name)/settings.json")
            guard let data = try? Data(contentsOf: file), let settings = try? JSONDecoder().decode(Settings.self, from: data) else { return nil }
            return Relative(name: name, theme: settings.uiTheme, look: settings.uiLook ?? UILook(), appearance: settings.uiAppearance ?? .system)
        }
    }
}

// MARK: - Look

struct LookPage: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var studio: Studio
    @Environment(\.style) private var style
    private let family = Relative.all()

    private func bind<T>(_ path: WritableKeyPath<UILook, T>) -> Binding<T> {
        Binding(get: { settings.values.uiLook[keyPath: path] }, set: { new in settings.change { $0.uiLook[keyPath: path] = new } })
    }

    var body: some View {
        Searchable(studio: studio) {
            HStack(alignment: .top, spacing: 24) {
                VStack(spacing: 14) { themes }.frame(maxWidth: .infinity)
                VStack(spacing: 14) { own }.frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 24).padding(.bottom, 6).frame(maxWidth: 1100).frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder private var themes: some View {
        Heading(title: L("Start with a theme")) {
            Picker(L("Light or dark"), selection: Binding(get: { settings.values.uiAppearance }, set: { new in settings.change { $0.uiAppearance = new } })) {
                ForEach(UIAppearance.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden().fixedSize()
        }
        .modifier(Spot(title: L("Start with a theme")))
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
            ForEach(UITheme.allCases, id: \.self) { theme in
                Button { settings.change { $0.uiTheme = theme; $0.uiLook.followTheme() } } label: {
                    VStack(spacing: 5) {
                        ThemeCard(theme: theme, dark: style.dark).frame(height: 84)
                            .clipShape(style.shape(0.75))
                            .overlay(style.shape(0.75).strokeBorder(theme == settings.values.uiTheme ? style.accentColor : Color.primary.opacity(0.15), lineWidth: theme == settings.values.uiTheme ? 3 : 1))
                        Text(theme.title).font(.system(size: 12, weight: theme == settings.values.uiTheme ? .semibold : .regular)).lineLimit(1)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel(theme.title)
            }
        }
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(L("Surprise me")).font(.system(size: 14, weight: .semibold))
                Text(L("A new look with one click")).font(.system(size: 12))
            }
            Spacer()
            if settings.beforeSurprise != nil { pill(L("Back")) { settings.undoSurprise() } }
            pill(L("Try")) { settings.surprise() }
        }
        .foregroundColor(.white).padding(.horizontal, 16).frame(height: 60)
        .background(style.shape().fill(LinearGradient(colors: ["#7A4DFF", "#D0336B", "#C2521D"].map { Color(hex: $0) }, startPoint: .leading, endPoint: .trailing)))
        .modifier(Spot(title: L("Surprise me")))
        if !family.isEmpty {
            Panel {
                ForEach(family, id: \.name) { other in
                    Row(L("Same look as %@", other.name)) {
                        Button(L("Take over")) { settings.change { $0.uiTheme = other.theme; $0.uiLook = other.look; $0.uiAppearance = other.appearance } }
                    }
                }
            }
        }
    }

    private func pill(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 13, weight: .semibold)).padding(.horizontal, 14).frame(height: 30)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.24))).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private var own: some View {
        let look = settings.values.uiLook
        Heading(title: L("Make it your own")) { Button(L("Reset")) { settings.change { $0.uiLook = UILook() } }.controlSize(.small) }
        Panel {
            Text(L("Colour of buttons")).modifier(Spot(title: L("Colour of buttons")))
            HStack(spacing: 4) {
                let themed = Color(nsColor: Style(settings.values.uiTheme, dark: style.dark).accent)
                Swatch(colours: [themed, themed], isSelected: look.accent == UILook.theme, title: L("Colour of the theme")) { bind(\.accent).wrappedValue = UILook.theme }
                Spacer(minLength: 0)
                Swatch(colours: [.orange, .pink, .purple, .teal], isSelected: look.accent == UILook.wallpaper, title: L("Colour of the wallpaper"), symbol: "photo.fill") { bind(\.accent).wrappedValue = UILook.wallpaper }
                Spacer(minLength: 0)
                colours(bind(\.accent))
            }
            Row(L("Background")) {
                Picker(L("Background"), selection: bind(\.background)) { ForEach(UILook.Background.allCases, id: \.self) { Text($0.title).tag($0) } }.pickerStyle(.segmented).fixedSize()
            }
            if look.background == .colour { HStack(spacing: 4) { colours(bind(\.colour)) } }
        }
        Panel {
            Amount(title: L("Corners"), value: bind(\.corners), range: UILook.cornerRange).modifier(Spot(title: L("Corners")))
            Amount(title: L("Panels"), value: bind(\.panels), range: 0...1, percent: true).modifier(Spot(title: L("Panels")))
            Amount(title: L("Pictures"), value: bind(\.pictures), range: UILook.pictureRange).modifier(Spot(title: L("Pictures")))
        }
        Panel {
            MenuRow(L("Letters"), bind(\.letters), UILook.Letters.allCases.map { ($0, $0.title) })
            MenuRow(L("Effect"), bind(\.effect), UILook.Effect.allCases.map { ($0, $0.title) })
            SwitchRow(L("Names below the pictures"), bind(\.showsNames))
        }
    }

    @ViewBuilder private func colours(_ value: Binding<String>) -> some View {
        ForEach(UILook.colours, id: \.self) { hex in
            Swatch(colours: [Color(hex: hex), Color(hex: hex)], isSelected: value.wrappedValue == hex, title: hex) { value.wrappedValue = hex }
            Spacer(minLength: 0)
        }
        ColorPicker(L("Own colour"), selection: Binding(
            get: { value.wrappedValue.hasPrefix("#") ? Color(hex: value.wrappedValue) : style.accentColor },
            set: { value.wrappedValue = NSColor($0).hex }
        ), supportsOpacity: false).labelsHidden().help(L("Own colour"))
    }
}

/// A theme as a small window.
private struct ThemeCard: View {
    let theme: UITheme
    let dark: Bool

    var body: some View {
        let style = Style(theme, dark: dark), ink = dark ? Color.white : Color.black
        style.gradient(style.isTranslucent ? style.swatch : nil).overlay(
            Canvas { context, size in
                if style.effect == .stars || style.effect == .snow {
                    for index in 0..<16 {
                        let x = Double((index * 61) % 100) / 100, y = Double((index * 37 + 11) % 100) / 100, d = (style.effect == .snow ? 2 : 1) + Double(index % 3) * 0.5
                        context.fill(Path(ellipseIn: CGRect(x: x * size.width, y: y * size.height, width: d, height: d)), with: .color(.white.opacity(0.85)))
                    }
                }
                func block(_ x: Double, _ y: Double, _ width: Double, _ height: Double, _ colour: Color) {
                    context.fill(Path(roundedRect: CGRect(x: x, y: y, width: width, height: height), cornerRadius: 3), with: .color(colour))
                }
                let inside: Double = size.width - 18, wide: Double = floor(inside * 0.66), top: Double = size.height - 39
                block(9, 10, wide, top, ink.opacity(0.20))
                let rest: Double = wide + 14
                block(rest, 10, size.width - 9 - rest, top, ink.opacity(0.11))
                let small: Double = (inside - 15) / 4
                for index in 0..<4 { block(9 + Double(index) * (small + 5), size.height - 24, small, 15, index == 0 ? style.accentColor : ink.opacity(0.15)) }
            }
        )
    }
}

