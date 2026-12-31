import SwiftUI

/// The guide in docs/GUIDE.md and docs/UITLEG.md: the same text in the app and on GitHub, so it is only written once.
struct Guide {
    enum Block: Equatable { case text(String), step(Int, String), point(String) }
    struct Section: Identifiable, Equatable { let id: String; let title: String; var blocks: [Block] = [] }

    static func file(dutch: Bool) -> String { dutch ? "UITLEG" : "GUIDE" }
    static func page(dutch: Bool, section: String) -> URL { URL(string: "https://github.com/\(AppInfo.repository)/blob/main/docs/\(file(dutch: dutch)).md#\(section)")! }

    static func read(dutch: Bool) -> [Section] {
        var url = Bundle.main.url(forResource: file(dutch: dutch), withExtension: "md")
        #if DEBUG
        // Without an app around it: straight from the project.
        url = url ?? URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("docs/\(file(dutch: dutch)).md")
        #endif
        return url.flatMap { try? String(contentsOf: $0, encoding: .utf8) }.map(parse) ?? []
    }

    static func parse(_ text: String) -> [Section] {
        var sections: [Section] = [], id = ""
        for line in text.components(separatedBy: .newlines) where !line.isEmpty {
            if let match = line.wholeMatch(of: #/<a id="([a-z]+)"></a>/#) { id = String(match.1) } else if line.hasPrefix("## ") {
                sections.append(Section(id: id, title: String(line.dropFirst(3))))
            } else if !sections.isEmpty {
                let last = sections.count - 1
                if let match = line.wholeMatch(of: #/([0-9]+)\. (.+)/#) { sections[last].blocks.append(.step(Int(match.1) ?? 0, String(match.2))) } else {
                    sections[last].blocks.append(line.hasPrefix("- ") ? .point(String(line.dropFirst(2))) : .text(line))
                }
            }
        }
        return sections
    }
}

/// A window of its own, so it can stay open next to Finder and next to Ikooniko.
final class GuideWindow {
    static let shared = GuideWindow()
    private(set) var window: NSWindow?

    func open(_ section: String = "start") {
        let new = window ?? NSWindow(contentRect: NSRect(x: 0, y: 0, width: 480, height: 640), styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        if window == nil {
            new.isReleasedWhenClosed = false
            new.contentMinSize = NSSize(width: 380, height: 400)
            new.center()
            new.setFrameAutosaveName("Guide")
            window = new
        }
        new.title = L("Guide")
        new.appearance = AppSettings.shared.values.uiAppearance.appearance
        new.contentView = NSHostingView(rootView: GuideView(opened: section))
        new.makeKeyAndOrderFront(nil)
    }
}

struct GuideView: View {
    @Local var opened: String?
    @ObservedObject private var settings = AppSettings.shared
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let style = Style(settings.values, dark: colorScheme == .dark, mood: Backdrop.shared.mood)
        let dutch = NuvikoFamily.isDutch, sections = Guide.read(dutch: dutch)
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(sections) { section in part(section).id(section.id) }
                    if AppInfo.isOnGitHub {
                        Button(L("Read this on GitHub")) { NSWorkspace.shared.open(Guide.page(dutch: dutch, section: opened ?? "start")) }.buttonStyle(.link).padding(.top, 8)
                    }
                }
                .padding(18)
            }
            .background(ThemeBackground(style: style))
            .environment(\.style, style).familyLook(style.family).tint(style.accentColor)
            .onAppear { if let opened { reader.scrollTo(opened, anchor: .top) } }
        }
    }

    private func part(_ section: Guide.Section) -> some View {
        let isOpen = opened == section.id
        return VStack(alignment: .leading, spacing: 10) {
            Button { opened = isOpen ? nil : section.id } label: {
                HStack {
                    Text(section.title).font(.system(size: 14, weight: .semibold)).multilineTextAlignment(.leading)
                    Spacer()
                    Image(systemName: isOpen ? "chevron.down" : "chevron.right").foregroundColor(.quiet)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if isOpen { ForEach(Array(section.blocks.enumerated()), id: \.offset) { row($0.element) } }
        }
        .padding(12).background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.05)))
    }

    @ViewBuilder private func row(_ block: Guide.Block) -> some View {
        switch block {
        case .text(let text): words(text)
        case .step(let number, let text): StepRow(number: number) { words(text) }
        case .point(let text): HStack(alignment: .firstTextBaseline, spacing: 8) { Text("•"); words(text) }
        }
    }

    private func words(_ text: String) -> some View { Text((try? AttributedString(markdown: text)) ?? AttributedString(text)).fixedSize(horizontal: false, vertical: true).textSelection(.enabled) }
}

/// A number in a circle with what to do next to it.
struct StepRow<Content: View>: View {
    let number: Int
    @ViewBuilder let content: Content
    @Environment(\.style) private var style

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(number)").font(.system(size: 12, weight: .bold)).foregroundColor(style.onAccent).frame(width: 22, height: 22).background(Circle().fill(style.accentColor))
            content
        }
    }
}
