import SwiftUI

/// The first time: a short walk through the window, that can be skipped at any moment. Nothing changes on the Mac.
final class Tour: ObservableObject {
    static let shared = Tour()

    /// A place in the window the tour points at.
    enum Spot: Hashable { case parts, list, dock, side, page }

    enum Step: CaseIterable {
        case welcome, parts, list, change, dock, creator, packs, ready

        var tab: Tab { self == .packs ? .themes : self == .creator ? .creator : .apps }
        var spot: Spot? {
            switch self {
            case .welcome, .ready: return nil
            case .parts: return .parts
            case .list: return .list
            case .change: return .side
            case .dock: return .dock
            case .packs, .creator: return .page
            }
        }
        var icon: String {
            switch self {
            case .welcome: return "app.gift.fill"
            case .parts: return "sidebar.left"
            case .list: return "square.grid.2x2.fill"
            case .creator: return "paintbrush.pointed.fill"
            case .change: return "slider.horizontal.3"
            case .dock: return "dock.rectangle"
            case .packs: return "swatchpalette.fill"
            case .ready: return "sparkles"
            }
        }
        var title: String {
            switch self {
            case .welcome: return L("Welcome to Ikooniko")
            case .parts: return L("Everything has its own place")
            case .list: return L("Your apps and folders")
            case .creator: return L("Make your own icon")
            case .change: return L("Make it yours")
            case .dock: return L("See it first")
            case .packs: return L("Everything at once")
            case .ready: return L("Ready!")
            }
        }
        var text: String {
            switch self {
            case .welcome: return L("Give your apps and folders the icons you like. Shall I show you around? It takes less than a minute.")
            case .parts: return L("Start with your apps or your folders. In the Library you keep your own icons. Orange numbers are changes that are not on your Mac yet.")
            case .creator: return L("Here you make an icon from nothing: background, shape, image, symbol or text. Keep it in your library, use it on an app or folder, or export it.")
            case .list: return L("Click an app or folder. Hold ⌘ to choose more than one. You can also drop an image straight on an icon. A lock means that macOS does not allow a change.")
            case .change: return L("Choose a style, a colour or your own image, and change every detail. Drag the picture in the preview to its place.")
            case .dock: return L("Here you see your own Dock with the new icons. Nothing changes on your Mac until you click Apply.")
            case .packs: return L("A theme restyles your whole Mac. Make one of your own icons, and share it as one file.")
            case .ready: return L("With Original you always get an icon back. The first time you change an app, macOS can ask whether Ikooniko may do that. After an update of an app, Ikooniko puts your icon back.")
            }
        }
    }

    @Published private(set) var step: Step?

    func start() { go(to: .welcome) }
    func next() { move(1) }
    func back() { move(-1) }

    private func move(_ by: Int) {
        guard let step, let now = Step.allCases.firstIndex(of: step) else { return }
        let new = now + by
        if Step.allCases.indices.contains(new) { go(to: Step.allCases[new]) } else if by > 0 { finish() }
    }

    private func go(to new: Step) {
        Studio.shared.tab = new.tab
        step = new
    }

    func finish() {
        step = nil
        Studio.shared.tab = .apps
        AppSettings.shared.change { $0.knowsBasics = true }
    }

    /// Keys in the window. True when it did something with it.
    func handle(_ event: NSEvent) -> Bool {
        guard step != nil, event.modifierFlags.intersection([.command, .control, .option]).isEmpty else { return false }
        switch event.keyCode {
        case 53: finish()
        case 123: back()
        case 124, 36, 76: next()
        default: break
        }
        // Nothing below the tour may react.
        return true
    }
}

// MARK: - Pointing at places

struct TourSpots: PreferenceKey {
    static var defaultValue: [Tour.Spot: Anchor<CGRect>] = [:]
    static func reduce(value: inout [Tour.Spot: Anchor<CGRect>], nextValue: () -> [Tour.Spot: Anchor<CGRect>]) { value.merge(nextValue()) { $1 } }
}

extension View {
    /// Adds to the places inside it, instead of replacing them.
    func tourSpot(_ spot: Tour.Spot) -> some View { transformAnchorPreference(key: TourSpots.self, value: .bounds) { $0[spot] = $1 } }
}

/// Dims the window, except for the place it is about, with a card next to it.
struct TourView: View {
    let spots: [Tour.Spot: Anchor<CGRect>]
    @ObservedObject private var tour = Tour.shared
    @Environment(\.style) private var style
    @Environment(\.accessibilityReduceMotion) private var isStill
    private let width = 380.0

    var body: some View {
        if let step = tour.step {
            GeometryReader { space in
                let light = step.spot.flatMap { spots[$0] }.map { space[$0] }
                ZStack(alignment: .topLeading) {
                    Path { path in
                        path.addRect(CGRect(origin: .zero, size: space.size))
                        if let light { path.addPath(style.shape().path(in: light.insetBy(dx: -4, dy: -4))) }
                    }
                    .fill(Color.black.opacity(light == nil ? 0.62 : 0.55), style: FillStyle(eoFill: true))
                    if let light {
                        style.shape().path(in: light.insetBy(dx: -4, dy: -4)).stroke(style.accentColor, lineWidth: 2)
                    }
                    // Catches every click, also in the light part.
                    Color.white.opacity(0.001).contentShape(Rectangle()).onTapGesture {}
                    card(step).frame(width: width)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: place(light, space.size))
                        .padding(36)
                }
            }
            .transition(.opacity)
            .animation(isStill ? nil : .easeInOut(duration: 0.2), value: step)
        }
    }

    /// On the side with the most room.
    private func place(_ light: CGRect?, _ space: CGSize) -> Alignment {
        guard let light else { return .center }
        if light.minX > width + 60 { return .leading }
        return space.width - light.maxX > width + 60 ? .trailing : .bottom
    }

    private func card(_ step: Tour.Step) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                Image(systemName: step.icon).font(.system(size: 24, weight: .medium)).foregroundColor(style.accentColor).frame(height: 30)
                Spacer()
                if step != .ready { Button(L("Skip")) { tour.finish() }.buttonStyle(.plain).foregroundColor(.secondary).padding(.vertical, 6).padding(.leading, 12).contentShape(Rectangle()) }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(step.title).font(.system(size: 19, weight: .bold)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                Text(step.text).font(.system(size: 13)).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if step == .ready, !AppInfo.isRunningFromDownload { LoginSwitch() }
            buttons(step)
        }
        .padding(20)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color(nsColor: .windowBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.primary.opacity(0.14), lineWidth: 1))
        .shadow(color: .black.opacity(0.35), radius: 24, y: 8)
        .accessibilityElement(children: .contain).accessibilityAddTraits(.isModal)
    }

    private func buttons(_ step: Tour.Step) -> some View {
        HStack(spacing: 8) {
            HStack(spacing: 5) {
                ForEach(Tour.Step.allCases, id: \.self) { Circle().fill($0 == step ? style.accentColor : Color.primary.opacity(0.18)).frame(width: 6, height: 6) }
            }
            .accessibilityHidden(true)
            Spacer()
            if step != .welcome { Button(L("Back")) { tour.back() } }
            Button(step == .welcome ? L("Show me around") : step == .ready ? L("Begin") : L("Next")) { tour.next() }.buttonStyle(.borderedProminent)
        }
        .controlSize(.large)
    }

}

/// Without it nobody puts the icons back after an update.
private struct LoginSwitch: View {
    @Local private var isOn = LoginItem.isOn

    var body: some View {
        Toggle(isOn: Binding(get: { isOn }, set: { on in
            LoginItem.set(on)
            isOn = LoginItem.isOn
        })) {
            VStack(alignment: .leading, spacing: 1) {
                Text(L("Open at login")).font(.system(size: 13, weight: .semibold))
                Text(L("Then your icons also come back after updates.")).font(.system(size: 12)).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch)
        .padding(12).background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.06)))
    }
}
