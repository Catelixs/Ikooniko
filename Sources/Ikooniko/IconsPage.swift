import SwiftUI

/// The apps or the folders on the left, what you can do with them on the right.
struct IconsPage: View {
    let isFolders: Bool
    @ObservedObject var studio: Studio
    @ObservedObject var library: Library

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(spacing: 12) {
                filter
                ScrollView { grid.padding(.bottom, 8) }.tourSpot(.list)
                if !isFolders { DockPreview(studio: studio, library: library).tourSpot(.dock) }
            }
            DesignPanel(studio: studio, library: library).frame(width: 320).tourSpot(.side)
        }
        .pageEdges()
    }

    /// In a small window the words go, not the buttons. On top of an empty row, so the window does not measure both of them
    /// again and again: that took longer than all the rest while someone drags a slider.
    private var filter: some View { Color.clear.frame(height: 30).overlay { ViewThatFits(in: .horizontal) { filter(isShort: false); filter(isShort: true) } } }

    private func filter(isShort: Bool) -> some View {
        HStack(spacing: 6) {
            SearchField(text: $studio.query).frame(minWidth: 90, idealWidth: 90, maxWidth: 210)
            ForEach(isFolders ? [.all, .changed] : Studio.Filter.allCases, id: \.self) { item in Chip(title: item.title, icon: item.icon, isOn: studio.filter == item || isFolders && item == .all && studio.filter == .dock, isShort: isShort, help: item.about) { studio.filter = item } }
            Spacer(minLength: 0)
            Button { studio.askTargets() } label: { let title = isFolders ? L("Add folders") : L("Add apps")
                if isShort { Image(systemName: "plus").accessibilityLabel(title) } else { Label(title, systemImage: "plus") }
            }
            .fixedSize().explained(isFolders ? L("Choose folders that are not in the list yet.") : L("Choose apps that are not in the list yet."))
        }
        .frame(height: 30)
    }

    @ViewBuilder private var grid: some View {
        let shown = studio.shown
        if shown.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: studio.query.isEmpty ? "paintbrush" : "magnifyingglass").font(.system(size: 26)).foregroundColor(.quiet)
                Text(studio.query.isEmpty ? L("Nothing was changed yet") : L("Nothing found for “%@”", studio.query)).font(.system(size: 14, weight: .semibold))
                Button(L("Show everything")) { studio.query = ""; studio.filter = .all }
            }
            .frame(maxWidth: .infinity).padding(.top, 70)
        } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 8)], spacing: 8) {
                ForEach(shown) { target in
                    Cell(target: target, design: studio.design(for: target), isSelected: studio.selection.contains(target.path), isDraft: studio.drafts[target.path] != nil, isApplied: library.applied[target.path] != nil, place: studio.placeLabel(target))
                        .contextMenu { TargetMenu(target: target, studio: studio, library: library) }
                }
            }
            if studio.hiddenCount > 0 || studio.showsProtected && !isFolders {
                Button(studio.showsProtected ? L("Hide the apps of macOS") : L("Show the apps of macOS (%d)", studio.hiddenCount)) { studio.showsProtected.toggle() }
                    .buttonStyle(.link).font(.system(size: 12)).padding(.top, 10)
                    .help(L("Apple does not let anyone change these icons"))
            }
        }
    }
}

private struct Cell: View {
    let target: Target
    let design: Design
    let isSelected: Bool
    let isDraft: Bool
    let isApplied: Bool
    /// Only when another folder has the same name.
    var place: String?
    @Environment(\.style) private var style
    @Local private var isHovered = false
    @Local private var isTargeted = false

    var body: some View {
        Button {
            let keys = NSEvent.modifierFlags
            Studio.shared.choose(target, adding: keys.contains(.command), range: keys.contains(.shift))
        } label: {
            VStack(spacing: 4) {
                Image(nsImage: Pictures.icon(design, for: target, points: 64)).resizable().frame(width: 64, height: 64).opacity(target.isProtected ? 0.45 : 1)
                    .overlay(alignment: .topTrailing) {
                        if target.isProtected { Image(systemName: "lock.fill").font(.system(size: 10)).foregroundColor(.quiet) }
                        else if isDraft { Circle().fill(style.accentColor).frame(width: 9, height: 9) }
                        else if isApplied { Image(systemName: "checkmark.circle.fill").font(.system(size: 12)).symbolRenderingMode(.palette).foregroundStyle(style.onAccent, style.accentColor) }
                    }
                let weight: Font.Weight = isSelected ? .semibold : .regular
                if let place {
                    // As high as two lines of a name.
                    ZStack(alignment: .top) {
                        Text(" ").lineLimit(2, reservesSpace: true).font(.system(size: 11)).hidden()
                        VStack(spacing: 0) {
                            Text(target.name).font(.system(size: 11, weight: weight)).lineLimit(1)
                            Text(place).font(.system(size: 10)).foregroundColor(.quiet).lineLimit(1).truncationMode(.head)
                        }
                    }
                    .frame(maxWidth: .infinity)
                } else { Text(target.name).font(.system(size: 11, weight: weight)).lineLimit(2, reservesSpace: true).multilineTextAlignment(.center).frame(maxWidth: .infinity) }
            }
            .padding(.horizontal, 6).padding(.vertical, 8)
            .background(style.shape(0.75).fill(isSelected ? style.accentColor.opacity(0.22) : Color.primary.opacity(isHovered ? 0.06 : 0)))
            .overlay(style.shape(0.75).strokeBorder(style.accentColor, lineWidth: isTargeted ? 3 : isSelected ? 1.5 : 0))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { isHovered = $0 }
        .onDrop(of: target.isProtected ? [] : Drop.types, isTargeted: $isTargeted) { Drop.handle($0, on: target) }
        .help(target.isProtected ? target.lockedReason : (isDraft ? L("%@: not on your Mac yet", target.name) : target.name) + (target.isFolder ? "\n" + target.place : ""))
        .accessibilityLabel(place.map { target.name + ", " + $0 } ?? target.name).accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct TargetMenu: View {
    let target: Target
    let studio: Studio
    let library: Library

    var body: some View {
        if studio.drafts[target.path] != nil { Button(L("Apply")) { studio.apply([target]) } }
        if library.applied[target.path] != nil { Button(L("Restore original")) { studio.restore([target]) } }
        if !target.isProtected, !studio.earlier(target).isEmpty { Button(L("Previous icon")) { studio.choose(target); studio.goBack([target]) } }
        if studio.design(for: target) != .standard(isFolder: target.isFolder) { Button(L("Keep in your library")) { studio.libraryChoice = library.addStyle(target.name, studio.design(for: target)) } }
        if !target.isProtected {
            Button(L("Copy style")) { studio.copyStyle(target) }
            if studio.copied != nil { Button(L("Paste style")) { studio.pasteStyle(studio.selection.contains(target.path) ? nil : [target]) } }
        }
        if target.isFolder { Button(L("Choose the folders inside too")) { studio.addSubfolders(of: target) } }
        ExportMenu { studio.export(target, as: $0) }
        Button(L("Show in Finder")) { NSWorkspace.shared.activateFileViewerSelecting([target.url]) }
        if library.folders.contains(target.path) || library.apps.contains(target.path), library.applied[target.path] == nil { Button(L("Remove from this list")) { studio.remove(target) } }
    }
}

/// Your own Dock with the new icons, before anything changes.
private struct DockPreview: View {
    @ObservedObject var studio: Studio
    @ObservedObject var library: Library
    @Environment(\.style) private var style

    var body: some View {
        let items = studio.dock.compactMap(studio.target)
        if !items.isEmpty {
            GeometryReader { space in
                let size = min(46, (space.size.width - 44) / Double(items.count) - 4)
                HStack(spacing: 4) {
                    ForEach(items) { item in
                        Button { studio.choose(item) } label: { Image(nsImage: Pictures.icon(studio.design(for: item), for: item, points: 64)).resizable().interpolation(.high).frame(width: size, height: size) }
                            .buttonStyle(.plain).help(item.name).accessibilityLabel(item.name)
                    }
                }
                .padding(.horizontal, 9).padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color(nsColor: style.box)))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color(nsColor: style.border), lineWidth: 1))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(height: 62).accessibilityElement(children: .contain).accessibilityLabel(L("Your Dock"))
        }
    }
}
