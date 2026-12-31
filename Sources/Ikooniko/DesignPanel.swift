import SwiftUI

/// The chosen icon: a large preview, the settings in four pages, and one button that puts it on the Mac.
struct DesignPanel: View {
    @ObservedObject var studio: Studio
    @ObservedObject var library: Library
    @Environment(\.style) private var style

    var body: some View {
        VStack(spacing: 12) {
            if let target = studio.changeable.first ?? studio.selected.first {
                // The Icon Creator has a large one of its own.
                if !target.isCreator { Preview(target: target, count: studio.changeable.count, studio: studio, library: library) }
                if target.isProtected {
                    Panel {
                        Label(target.isFolder ? L("Locked by iCloud") : L("Protected by macOS"), systemImage: "lock.fill").font(.system(size: 13, weight: .semibold))
                        Note(target.isFolder ? target.lockedReason : L("This app is on the sealed part of macOS. No app can change its icon there, also not with a password."))
                        if target.isFolder { Note(L("Folders inside it can get another icon. Click Add folders to choose one.")) }
                        ExportMenu { studio.export(target, as: $0) }
                    }
                    Spacer()
                } else {
                    Picker(L("Settings"), selection: $studio.page) { ForEach(Studio.Page.allCases, id: \.self) { Text($0.title).tag($0) } }.pickerStyle(.segmented).labelsHidden().explained(L("Choose which part of the icon you change."))
                    ScrollView {
                        VStack(spacing: 12) {
                            switch studio.page {
                            case .styles: StylesPage(target: target, studio: studio, library: library)
                            case .picture: PicturePage(target: target, studio: studio, library: library)
                            case .shape: ShapePage(target: target, studio: studio)
                            case .badge: BadgePage(studio: studio)
                            }
                        }
                        .padding(.bottom, 4)
                    }
                    .scrollIndicators(.never)
                    if !target.isCreator {
                        if studio.changeable.contains(where: { studio.drafts[$0.path] != nil && IconFile.needsPassword($0.path) }) { Note(L("macOS asks for your password for this, because the app belongs to the administrator.")) }
                        buttons
                    }
                }
            } else {
                Spacer()
                Text(L("Choose an app or folder")).foregroundColor(.quiet)
                Spacer()
            }
        }
    }

    private var buttons: some View {
        let targets = studio.changeable, drafts = targets.filter { studio.drafts[$0.path] != nil }, applied = targets.filter { library.applied[$0.path] != nil }
        return HStack(spacing: 8) {
            Button { studio.restore(targets) } label: { Text(L("Original")).frame(maxWidth: .infinity) }.disabled(studio.isBusy || (applied.isEmpty && drafts.isEmpty))
                .explained(L("Back to the icon it had before Ikooniko"))
            Button { studio.apply(drafts) } label: { Text(drafts.count > 1 ? L("Apply to %d", drafts.count) : L("Apply")).frame(maxWidth: .infinity) }
                .buttonStyle(FamilyButton(isMain: !studio.offersAll)).disabled(studio.isBusy || drafts.isEmpty).keyboardShortcut(.return, modifiers: .command)
                .explained(L("Puts the new icon on your Mac. With Original you always get the old one back."))
        }
        .controlSize(.large)
    }
}

/// Drag the picture in it to its place, or drop another one.
private struct Preview: View {
    let target: Target
    let count: Int
    @ObservedObject var studio: Studio
    @ObservedObject var library: Library
    @Environment(\.style) private var style
    @Local private var isTargeted = false
    private let side = 148.0

    var body: some View {
        let design = studio.design(for: target), isChanged = design != .standard(isFolder: target.isFolder)
        VStack(spacing: 6) {
            HStack(alignment: .bottom, spacing: 12) {
                if isChanged {
                    VStack(spacing: 4) {
                        Image(nsImage: Pictures.icon(.standard(isFolder: target.isFolder), for: target, points: 64)).resizable().frame(width: 48, height: 48)
                        Text(L("Before")).font(.system(size: 11)).foregroundColor(.quiet)
                    }
                    .frame(width: 56)
                }
                DraggableIcon(target: target, design: design, side: side, drawn: side, studio: studio)
                if isChanged {
                    VStack(spacing: 4) {
                        Image(nsImage: Pictures.icon(design, for: target, points: 32)).resizable().frame(width: 32, height: 32)
                        Text(L("Small")).font(.system(size: 11)).foregroundColor(.quiet)
                    }
                    .frame(width: 56)
                }
            }
            Text(count > 1 ? L("%d selected", count) : target.name).familyHeading(16).lineLimit(1)
            // Two folders can have one name.
            if count == 1, target.isFolder {
                Button { NSWorkspace.shared.activateFileViewerSelecting([target.url]) } label: { Text(target.place).font(.system(size: 11)).foregroundColor(.quiet).lineLimit(1).truncationMode(.middle).padding(.horizontal, 12) }
                    .buttonStyle(.plain).help(L("Show in Finder") + "\n" + target.path).accessibilityLabel(L("Show in Finder") + ": " + target.place)
            }
        }
        .padding(.vertical, 12).frame(maxWidth: .infinity)
        .background(style.shape().fill(Color(nsColor: style.box)))
        .overlay(style.shape().strokeBorder(isTargeted ? style.accentColor : Color(nsColor: style.border), lineWidth: isTargeted ? 3 : 1))
        .onDrop(of: target.isProtected ? [] : Drop.types, isTargeted: $isTargeted) { Drop.handle($0) }
    }
}

/// An icon in which everything can be clicked, dragged to its place, and made larger at the corner.
struct DraggableIcon: View {
    let target: Target
    let design: Design
    /// How large it is, and how large it is drawn: that stays the same while the window gets another size.
    let side: Double
    let drawn: Double
    @ObservedObject var studio: Studio
    @Environment(\.style) private var style
    @Local private var start: Start?
    @Local private var isInside = false

    /// How it was when the mouse went down.
    private struct Start {
        var x = 0.0, y = 0.0, size = 1.0
        /// How far the corner is from the middle; nil when it is moved.
        var corner: Double?
        var hasMoved = false
    }

    var body: some View {
        let isPicking = studio.page == .picture && !target.isProtected, item = studio.openLayer.flatMap { design.layers.indices.contains($0) ? $0 : nil }
        let place = design.place(of: item), canMove = !target.isProtected && place != nil
        Image(nsImage: Pictures.icon(design, for: target, points: drawn)).resizable().interpolation(.high).frame(width: side, height: side)
            .overlay { if isPicking, let place, isInside || start != nil || !design.layers.isEmpty { frame(place, item) } }
            .contentShape(Rectangle())
            .onHover { isInside = $0 }
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                let from = icon(drag.startLocation)
                if start == nil {
                    guard !target.isProtected else { return }
                    var item = item
                    let onCorner = isPicking && place.map { hypot(corner($0, item).x - drag.startLocation.x, corner($0, item).y - drag.startLocation.y) < 11 } == true
                    // What is chosen already may lie under something else and still be dragged.
                    if isPicking, !onCorner, place?.contains(from) != true, let other = design.item(at: from) { item = other; studio.layer = other }
                    guard let place = design.place(of: item) else { return }
                    let size: Double
                    if let item { size = design.layers[item].size } else { size = design.size }
                    start = Start(x: item.map { design.layers[$0].x } ?? design.x, y: item.map { design.layers[$0].y } ?? design.y, size: size, corner: onCorner ? max(1, hypot(from.x - place.middle.x, from.y - place.middle.y)) : nil)
                }
                guard canMove || start != nil, var now = start, now.hasMoved || hypot(drag.translation.width, drag.translation.height) >= 2 else { return }
                now.hasMoved = true
                start = now
                let item = studio.openLayer.flatMap { design.layers.indices.contains($0) ? $0 : nil }
                guard let place = design.place(of: item) else { return }
                if let corner = now.corner {
                    let at = icon(drag.location), range = item == nil ? design.sizes : Layer.sizeRange
                    let size = min(max(now.size * hypot(at.x - place.middle.x, at.y - place.middle.y) / corner, range.lowerBound), range.upperBound)
                    studio.change(group: "size") {
                        guard let item else { $0.size = size; return }
                        if $0.layers.indices.contains(item) { $0.layers[item].size = size }
                    }
                    return
                }
                let step = place.step(drag.translation.width / side * 1024, -drag.translation.height / side * 1024), x = snap(now.x + step.x), y = snap(now.y + step.y)
                studio.change(group: "move") {
                    guard let item else { ($0.x, $0.y) = (x, y); return }
                    if $0.layers.indices.contains(item) { ($0.layers[item].x, $0.layers[item].y) = (x, y) }
                }
            }.onEnded { drag in
                // Only a click: that is for what is on top there.
                if isPicking, let start, !start.hasMoved, start.corner == nil, let other = design.item(at: icon(drag.startLocation)) { studio.layer = other }
                start = nil
            })
            .help(canMove ? L("Drag the picture to its place") : "")
            .accessibilityLabel(L("Preview of %@", target.isCreator ? L("New icon") : target.name))
    }

    /// From the window to the icon of 1024, where up is up.
    private func icon(_ point: CGPoint) -> CGPoint { CGPoint(x: point.x / side * 1024, y: 1024 - point.y / side * 1024) }

    /// The lower right corner, but never outside the preview.
    private func corner(_ place: Renderer.Place, _ item: Int?) -> CGPoint {
        let k = side / 1024, step = Renderer.turned(place.size.width / 2, place.size.height / 2, by: place.turn * .pi / 180)
        func inside(_ value: Double) -> Double { min(max(value, 7), side - 7) }
        return CGPoint(x: inside((place.middle.x + step.x) * k), y: inside((1024 - place.middle.y + step.y) * k))
    }

    private func frame(_ place: Renderer.Place, _ item: Int?) -> some View {
        let k = side / 1024, corner = corner(place, item)
        return ZStack {
            Rectangle().strokeBorder(Color.white.opacity(0.9), lineWidth: 2.5).overlay(Rectangle().strokeBorder(style.accentColor, lineWidth: 1.5))
                .frame(width: max(8, place.size.width * k) + 6, height: max(8, place.size.height * k) + 6).rotationEffect(.degrees(place.turn))
                .position(x: place.middle.x * k, y: (1024 - place.middle.y) * k)
            Circle().fill(style.accentColor).overlay(Circle().strokeBorder(.white, lineWidth: 1.5)).frame(width: 12, height: 12).position(corner)
        }
        .frame(width: side, height: side).allowsHitTesting(false).accessibilityHidden(true)
    }

    /// The middle is a little sticky.
    private func snap(_ value: Double) -> Double { abs(value) < 0.02 ? 0 : min(max(value, Design.moveRange.lowerBound), Design.moveRange.upperBound) }
}

extension Design {
    /// Where a layer is on the icon, or without a number the picture itself. What covers the folder is as large as the folder.
    func place(of item: Int?) -> Renderer.Place? {
        if let item { return layers.indices.contains(item) ? layers[item].design(on: base).place(of: nil) : nil }
        guard content != .none, var place = Renderer.place(self) else { return nil }
        if content == .symbol || content == .text { let part = Renderer.part(self); place.size = CGSize(width: place.size.width * part.width, height: place.size.height * part.height) }
        if coversFolder { (place.middle, place.size, place.turn) = (CGPoint(x: Renderer.folderBody.midX, y: Renderer.folderBody.midY), Renderer.folderBody.size, 0) }
        // Icons of apps have an empty edge.
        if content == .original, base == .tile { place.size = CGSize(width: place.size.width * 0.82, height: place.size.height * 0.82) }
        // The rest is cut off.
        if content == .image, base == .tile, shape != .free { (place.size.width, place.size.height) = (min(place.size.width, 824 * max(size, 0.1)), min(place.size.height, 824 * max(size, 0.1))) }
        return place
    }

    /// What is on top at a point. Nil inside: the picture itself. Nil outside: nothing there.
    func item(at point: CGPoint) -> Int?? {
        for item in order.reversed() where place(of: item)?.contains(point) == true { return .some(item) }
        return nil
    }
}

extension Studio {
    /// A setting of the selection for a control.
    func bind<T: Equatable>(_ path: WritableKeyPath<Design, T>) -> Binding<T> {
        Binding(get: { self.current[keyPath: path] }, set: { new in
            // A control that goes away sometimes writes its old value once more; that is not a change.
            guard self.current[keyPath: path] != new else { return }
            self.change(group: "\(path)") { $0[keyPath: path] = new }
        })
    }

    /// The same for one of the layers.
    func bind<T: Equatable>(layer index: Int, _ path: WritableKeyPath<Layer, T>) -> Binding<T> {
        func now() -> Layer { current.layers.indices.contains(index) ? current.layers[index] : Layer() }
        return Binding(get: { now()[keyPath: path] }, set: { new in
            guard now()[keyPath: path] != new else { return }
            self.change(group: "\(index)\(path)") { if $0.layers.indices.contains(index) { $0.layers[index][keyPath: path] = new } }
        })
    }
}

// MARK: - Styles

private struct StylesPage: View {
    let target: Target
    @ObservedObject var studio: Studio
    @ObservedObject var library: Library
    @ObservedObject private var backdrop = Backdrop.shared
    @Environment(\.style) private var style
    @Local private var isNaming = false
    @Local private var name = ""

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 4)

    var body: some View {
        let now = studio.design(for: target)
        if now.base == .folder {
            Panel {
                Text(L("Colour of the folder"))
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 6) {
                    ForEach(Looks.folderColours, id: \.self) { hex in
                        Swatch(colours: [Color(hex: hex), Color(hex: hex)], isSelected: now.fill == .solid && now.colour == hex, title: hex) { studio.change { $0.fill = .solid; $0.colour = hex } }
                    }
                    OwnColours(hex: Binding(get: { now.colour }, set: { new in studio.change { $0.fill = .solid; $0.colour = new } }), choices: Looks.folderColours)
                    ColorPicker(L("Own colour"), selection: Binding(get: { Color(hex: now.colour) }, set: { new in studio.change(group: "folder") { $0.fill = .solid; $0.colour = NSColor(new).hex } }), supportsOpacity: false)
                        .labelsHidden().explained(L("Own colour"))
                }
            }
        }
        Button { studio.askImage() } label: { Label(L("Own image…"), systemImage: "photo").frame(maxWidth: .infinity) }.controlSize(.large).explained(L("You can also drag an image to the icon, or paste it"))
        // A calm row to begin with; the one that is used now is always there.
        let isAll = studio.opened.contains("looks"), few = Looks.all.prefix(8), more = isAll ? [] : Looks.all.dropFirst(8).filter { design($0, now) == now }
        Heading(title: L("Ready-made")) {
            Button(isAll ? L("Show fewer") : L("Show all (%d)", Looks.all.count)) { if isAll { studio.opened.remove("looks") } else { studio.opened.insert("looks") } }.controlSize(.small)
                .explained(isAll ? L("Back to the first few styles.") : L("Every ready-made style in one list."))
        }
        LazyVGrid(columns: columns, spacing: 10) {
            ForEach(isAll ? Looks.all : few + more) { look in tile(L(look.name), design(look, now), now) { use(look) } }
        }
        More("styles", studio, title: L("More ways to change it")) {
            Button { surprise(now) } label: { Label(L("Surprise me"), systemImage: "wand.and.stars").frame(maxWidth: .infinity) }.controlSize(.large).explained(L("A random style. Click again for another one; Undo takes it back."))
            if !backdrop.looks.isEmpty {
                Heading(title: L("Goes with your wallpaper")) { ScreenMenu() }
                if target.isCreator {
                    LazyVGrid(columns: columns, spacing: 10) { ForEach(backdrop.looks) { look in tile(L(look.name), design(look, now), now) { use(look) } } }
                } else {
                    Panel(spacing: 8) {
                        HStack(spacing: 8) {
                            Button { studio.match() } label: { Label(L("Find match"), systemImage: "sparkle.magnifyingglass").frame(maxWidth: .infinity) }
                                .explained(L("Colours that suit your wallpaper. Click again for another idea."))
                            Button { studio.matchAll() } label: { Text(L("Match everything")).frame(maxWidth: .infinity) }.explained(L("All your apps and folders. Icons with a picture of your own stay as they are."))
                        }
                        Note(studio.idea.map { L("Idea %d of %d. Click again for another one.", $0.number, $0.count) } ?? L("Every app gets the colour of your wallpaper that suits it best."))
                        // For this one: in its own colour of the wallpaper.
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                            ForEach(Array(backdrop.ideas(for: target).enumerated()), id: \.offset) { index, idea in tile(name(of: idea), idea, now) { studio.match(idea: index) } }
                        }
                    }
                }
            } else if backdrop.needsQuestion {
                Heading(title: L("Goes with your wallpaper")) { ScreenMenu() }
                Panel {
                    Note(L("Your wallpaper is in a folder that macOS protects. Then macOS first asks whether Ikooniko may look."))
                    Button { backdrop.ask() } label: { Label(L("Find match"), systemImage: "sparkle.magnifyingglass") }
                }
            }
            if !target.isCreator { EarlierPanel(target: target, studio: studio, library: library) { title, design, choose in tile(title, design, now, choose) } }
            if !target.isCreator, !library.styles.isEmpty || now != .standard(isFolder: target.isFolder) {
                Heading(title: L("From your library")) {
                    Button { name = ""; isNaming = true } label: { Label(L("Keep this one"), systemImage: "plus") }.controlSize(.small).disabled(now == .standard(isFolder: target.isFolder)).explained(L("Puts this style in your library, to use it again."))
                        .popover(isPresented: $isNaming, arrowEdge: .bottom) {
                            HStack {
                                TextField(L("Name"), text: $name).frame(width: 160).onSubmit(keep)
                                Button(L("Save"), action: keep).buttonStyle(.familyMain).disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                            }
                            .padding(14)
                        }
                }
                if !library.styles.isEmpty {
                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(library.favouritesFirst.prefix(12)) { saved in
                            tile(saved.name, saved.design, now) { studio.use { _ in saved.design } }
                                .contextMenu {
                                    Button(L("Show in the library")) { studio.libraryChoice = saved.id; studio.tab = .library }
                                    Button(L("Share…")) { studio.share(saved) }
                                    Button(L("Remove")) { library.removeStyle(saved.id) }
                                }
                        }
                    }
                    if library.styles.count > 12 { Button(L("Show all of them (%d)", library.styles.count)) { studio.tab = .library }.buttonStyle(.link).font(.system(size: 12)) }
                }
            }
            if target.isFolder {
                Panel(spacing: 8) {
                    HStack(spacing: 8) {
                        Button { studio.addSigns(to: studio.changeable) } label: { Label(L("Fitting sign"), systemImage: "tag").frame(maxWidth: .infinity) }.explained(L("Puts a sign on the chosen folders that goes with their name."))
                        Button { studio.addSigns(to: studio.folders) } label: { Text(L("All folders")).frame(maxWidth: .infinity) }.explained(L("Does the same for every folder in the list."))
                    }
                    Note(L("Looks at the name of the folder: Music gets a note, School a graduation cap."))
                }
            }
            if studio.changeable.count > 1 { SpreadPanel(studio: studio, isFolders: target.isFolder) }
        }
    }

    /// In the Icon Creator a style only changes the colours and shape, and leaves the picture that someone chose.
    private func design(_ look: Look, _ now: Design) -> Design { target.isCreator ? Looks.restyle(now, as: look) : look.design(isFolder: target.isFolder) }
    private func use(_ look: Look) { if target.isCreator { studio.change { $0 = Looks.restyle($0, as: look) } } else { studio.use(look.design) } }

    private func name(of idea: Design) -> String { Backdrop.ids.firstIndex(of: idea.match).map { L(Backdrop.names[$0]) } ?? "" }

    private func surprise(_ now: Design) {
        guard target.isCreator else { return studio.use(Looks.surprise) }
        studio.change {
            $0 = Looks.restyle($0, as: Look(id: "", name: "", app: Looks.surprise(isFolder: false), folder: Looks.surprise(isFolder: true)))
            if $0.content == .symbol { $0.symbol = Symbols.all.randomElement()! }
        }
    }

    private func keep() {
        let clean = name.trimmingCharacters(in: .whitespaces)
        // The second click of a double click comes here too.
        guard isNaming, !clean.isEmpty else { return }
        library.addStyle(clean, studio.design(for: target))
        isNaming = false
    }

    private func tile(_ title: String, _ design: Design, _ now: Design, _ choose: @escaping () -> Void) -> some View {
        Button(action: choose) {
            VStack(spacing: 2) {
                Image(nsImage: Pictures.icon(design, for: target, points: 58)).resizable().frame(width: 58, height: 58)
                Text(title).font(.system(size: 11, weight: design == now ? .semibold : .regular)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .padding(.vertical, 5).frame(maxWidth: .infinity)
            .background(style.shape(0.6).fill(Color(nsColor: style.box)))
            .overlay(style.shape(0.6).strokeBorder(design == now ? style.accentColor : Color(nsColor: style.border), lineWidth: design == now ? 2.5 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel(title).accessibilityAddTraits(design == now ? .isSelected : [])
    }
}

// MARK: - Picture

private struct PicturePage: View {
    let target: Target
    @ObservedObject var studio: Studio
    @ObservedObject var library: Library
    @Local private var symbolsOpen = false

    var body: some View {
        let design = studio.current, layer = studio.openLayer.flatMap { design.layers.indices.contains($0) ? $0 : nil }
        LayersPanel(studio: studio, isFolder: target.isFolder)
        if let layer { LayerSettings(index: layer, layer: design.layers[layer], studio: studio) } else {
            Panel {
                MenuRow(L("Picture"), help: L("What is on the icon: the original, an image, a symbol, text, or nothing."), Binding(get: { design.content }, set: { new in
                    // Without a picture yet there is nothing to show.
                    if new == .image, studio.current.image.isEmpty { DispatchQueue.main.async { studio.askImage() } } else { studio.change { $0.choose(content: new) } }
                }), Design.Content.allCases.filter { !(target.isFolder && design.base == .folder && $0 == .original) && (!target.isCreator || $0 != .original || design.content == .original) }.map { ($0, $0.title) })
                switch design.content {
                case .image:
                    if design.base == .folder {
                        Picker(L("Place of the image"), selection: Binding(get: { design.fills }, set: { new in studio.change { if $0.fills != new { $0.cover(new) } } })) {
                            Text(L("Whole folder")).tag(true)
                            Text(L("Small on it")).tag(false)
                        }
                        .pickerStyle(.segmented).labelsHidden()
                    }
                    Button { studio.askImage() } label: { Label(L("Another image…"), systemImage: "photo") }.explained(L("Chooses another image from your Mac for this icon."))
                case .symbol:
                    Row(L("Symbol"), help: L("Opens a list with symbols to choose from.")) {
                        Button { symbolsOpen = true } label: { Image(systemName: design.symbol).frame(width: 40) }.accessibilityLabel(L("Choose a symbol"))
                            .popover(isPresented: $symbolsOpen, arrowEdge: .leading) { SymbolPicker(symbol: studio.bind(\.symbol)) }
                    }
                    ColourRow(title: L("Colour"), help: L("The colour of this part of the icon."), hex: studio.bind(\.ink), choices: Palette.ink)
                    MenuRow(L("Thickness"), help: L("How thick the lines of the symbol are."), studio.bind(\.weight), Design.Weight.allCases.map { ($0, $0.title) })
                case .text:
                    Row(L("Emoji or text"), help: L("Type a few letters or an emoji; it appears on the icon right away.")) { EmojiField(text: studio.bind(\.text), most: 12) }
                    // Some names are very long, so this menu has a width of its own.
                    Row(L("Font"), help: L("The letters of the text on the icon.")) { Picker(L("Font"), selection: studio.bind(\.font)) { ForEach(FontList.all(design.font), id: \.0) { Text($0.1).tag($0.0) } }.frame(width: 170) }
                    ColourRow(title: L("Colour of letters"), help: L("The colour of the symbol or the text."), hex: studio.bind(\.ink), choices: Palette.ink)
                case .original: if target.isCreator { Note(L("Every app you use this for keeps its own icon in it.")) }
                case .none: EmptyView()
                }
            }
            if design.content != .none {
                Panel {
                    Amount(title: L("Size"), help: L("How large it is on the icon."), value: studio.bind(\.size), range: design.sizes, percent: true, reset: design.size == design.usualSize ? nil : { studio.change { $0.size = $0.usualSize } })
                    Amount(title: L("Left or right"), help: L("Moves it to the left or right. You can also drag it on the icon."), value: studio.bind(\.x), range: Design.moveRange, percent: true, reset: design.x == 0 ? nil : { studio.change { $0.x = 0 } })
                    Amount(title: L("Up or down"), help: L("Moves it up or down. You can also drag it on the icon."), value: studio.bind(\.y), range: Design.moveRange, percent: true, reset: design.y == 0 ? nil : { studio.change { $0.y = 0 } })
                    Amount(title: L("Turn"), help: L("Turns it around its middle."), value: studio.bind(\.turn), range: Design.turnRange, reset: design.turn == 0 ? nil : { studio.change { $0.turn = 0 } })
                    Amount(title: L("Opacity"), help: L("How solid it is. Lower lets more shine through."), value: studio.bind(\.opacity), range: Design.opacityRange, percent: true, reset: design.opacity == 1 ? nil : { studio.change { $0.opacity = 1 } })
                    if !design.coversFolder { Amount(title: L("Shadow"), help: L("Puts a shadow behind it."), value: studio.bind(\.shadow), range: 0...1, percent: true, reset: design.shadow == 0 ? nil : { studio.change { $0.shadow = 0 } }) }
                    More("picture", studio) {
                        if design.shadow > 0, !design.coversFolder { ColourRow(title: L("Colour of the shadow"), help: L("The colour of that shadow. A bright one gives a glow."), hex: studio.bind(\.shadowColour), choices: ["#000000"] + Palette.ink) }
                        if !design.coversFolder { Amount(title: L("Sticker edge"), help: L("Draws an edge around the picture, as on a sticker."), value: studio.bind(\.outline), range: Design.outlineRange, percent: true, reset: design.outline == 0 ? nil : { studio.change { $0.outline = 0 } }) }
                        if design.outline > 0, !design.coversFolder { ColourRow(title: L("Colour of the edge"), help: L("The colour of the sticker edge."), hex: studio.bind(\.outlineColour), choices: Palette.ink) }
                        SwitchRow(L("Mirror"), help: L("Swaps left and right."), studio.bind(\.flip))
                    }
                }
            }
            if design.content == .original || design.content == .image {
                Panel {
                    MenuRow(L("Colours"), help: L("Keeps the colours of the picture, or changes them all at once."), studio.bind(\.filter), Design.Filter.allCases.map { ($0, $0.title) })
                    if design.filter == .duotone {
                        ColourRow(title: L("Dark parts"), help: L("The colour that the dark parts of the picture get."), hex: studio.bind(\.dark))
                        ColourRow(title: L("Light parts"), help: L("The colour that the light parts of the picture get."), hex: studio.bind(\.light))
                    }
                    if design.filter != .none { Amount(title: L("Strength"), help: L("How much you see of it. Lower is closer to the original."), value: studio.bind(\.strength), range: 0...1, percent: true, reset: design.strength == 1 ? nil : { studio.change { $0.strength = 1 } }) }
                    MenuRow(L("Effect"), help: L("Makes the picture look different, for instance like pixels or a newspaper."), studio.bind(\.effect), Design.Effect.allCases.map { ($0, $0.title) })
                    if design.effect != .none { Amount(title: L("Size of the effect"), help: L("How coarse the effect is."), value: studio.bind(\.effectSize), range: 0...1, percent: true, reset: design.effectSize == 0.3 ? nil : { studio.change { $0.effectSize = 0.3 } }) }
                    More("colours", studio) {
                        Amount(title: L("Brightness"), help: L("Makes the picture lighter or darker."), value: studio.bind(\.brightness), range: Design.brightRange, percent: true, reset: design.brightness == 0 ? nil : { studio.change { $0.brightness = 0 } })
                        Amount(title: L("Vividness"), help: L("Makes the colours softer or stronger."), value: studio.bind(\.saturation), range: Design.strongRange, percent: true, reset: design.saturation == 1 ? nil : { studio.change { $0.saturation = 1 } })
                        Amount(title: L("Contrast"), help: L("Makes the difference between light and dark smaller or larger."), value: studio.bind(\.contrast), range: Design.contrastRange, percent: true, reset: design.contrast == 1 ? nil : { studio.change { $0.contrast = 1 } })
                    }
                }
            }
        }
        if !library.images.isEmpty { YourImages(studio: studio, library: library, chosen: layer.map { design.layers[$0].kind == .image ? design.layers[$0].image : "" } ?? (design.content == .image ? design.image : nil)) }
        Panel {
            Button { studio.findOnline() } label: { Label(L("Find a ready-made icon…"), systemImage: "globe") }.explained(L("Opens a website with icons in your browser."))
            OfflineNotice(.other(en: "Finding icons online works again once you are online.", nl: "Online iconen zoeken lukt weer zodra je online bent."), dutch: NuvikoFamily.isDutch)
            Note(target.isCreator ? L("Opens macosicons.com. Download an icon you like and drag it to Ikooniko.") : L("Opens macosicons.com. The name is already copied: press ⌘V in the search field. Then download an icon and drag it to Ikooniko."))
            Button { studio.showPacks() } label: { Label(L("Get a whole icon pack…"), systemImage: "square.grid.3x3") }.explained(L("Goes to Themes, where you can download packs of others."))
        }
    }
}

enum FontList {
    private static let families = NSFontManager.shared.availableFontFamilies.filter { !$0.hasPrefix(".") }

    /// The four of macOS first, then every font on this Mac. One from someone else's Mac stays in the list too.
    static func all(_ now: String) -> [(String, String)] {
        let usual = [("", L("Round")), ("system", L("Standard")), ("serif", L("Book")), ("mono", L("Typewriter"))]
        let known = usual.contains { $0.0 == now } || Self.families.contains(now)
        return usual + (known ? [] : [(now, now)]) + Self.families.map { ($0, $0) }
    }
}

/// Images someone used before, one click away.
private struct YourImages: View {
    @ObservedObject var studio: Studio
    @ObservedObject var library: Library
    let chosen: String?
    @Environment(\.style) private var style

    var body: some View {
        Panel {
            Text(L("Your images"))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 5), spacing: 6) {
                ForEach(library.images, id: \.self) { name in
                    if let thumb = Images.thumb(name) {
                        Button { studio.pick(image: name) } label: {
                            Image(nsImage: thumb).resizable().scaledToFit().padding(3).frame(width: 48, height: 48)
                                .background(style.shape(0.5).fill(Color.primary.opacity(0.06)))
                                .overlay(style.shape(0.5).strokeBorder(style.accentColor, lineWidth: name == chosen ? 2.5 : 0))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).accessibilityLabel(L("Own image")).accessibilityAddTraits(name == chosen ? .isSelected : [])
                        .contextMenu { Button(L("Remove from this list")) { library.removeImage(name) } }
                    }
                }
            }
        }
    }
}

/// Settings most people never need: out of the way, but one click away.
struct More<Content: View>: View {
    let key: String
    @ObservedObject var studio: Studio
    let title: String?, help: String?
    /// Stays open, because something in it is busy.
    let isForced: Bool
    @ViewBuilder let content: Content
    @Environment(\.style) private var style

    init(_ key: String, _ studio: Studio, title: String? = nil, help: String? = nil, isForced: Bool = false, @ViewBuilder content: () -> Content) {
        (self.key, self.studio, self.title, self.help, self.isForced) = (key, studio, title, help, isForced)
        self.content = content()
    }

    var body: some View {
        let isOpen = isForced || studio.opened.contains(key)
        Button { if isOpen { studio.opened.remove(key) } else { studio.opened.insert(key) } } label: {
            HStack(spacing: 5) {
                Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).rotationEffect(.degrees(isOpen ? 90 : 0))
                if let title { Text(title).familyHeading(14).multilineTextAlignment(.leading) } else { Text(isOpen ? L("Fewer options") : L("More options")).font(.system(size: 12)) }
                Spacer()
            }
            .foregroundColor(title == nil ? .quiet : .primary).contentShape(Rectangle())
        }
        .buttonStyle(.plain).explained(help ?? L("Opens or closes this part. Nothing changes on your icon."))
        if isOpen { content }
    }
}

enum Palette {
    static let ink = ["#FFFFFF", "#1C1C22", "#FF6259", "#FF9F2E", "#FFD43B", "#5CC46A", "#4C8DFF", "#A45CFF", "#FF7DB4"]
}

/// With a button for the emoji window of macOS.
struct EmojiField: View {
    @Binding var text: String
    let most: Int
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 6) {
            TextField("", text: Binding(get: { text }, set: { text = String($0.prefix(most)) })).multilineTextAlignment(.center).frame(width: 90).focused($isFocused)
            Button {
                isFocused = true
                DispatchQueue.main.async { NSApp.orderFrontCharacterPalette(nil) }
            } label: { Image(systemName: "face.smiling") }.help(L("Choose an emoji")).accessibilityLabel(L("Choose an emoji"))
        }
    }
}

struct SymbolPicker: View {
    @Binding var symbol: String
    @Local private var query = ""
    @Environment(\.style) private var style

    var body: some View {
        VStack(spacing: 10) {
            TextField(L("Search, or the name of any SF Symbol"), text: $query)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    if query.isEmpty {
                        ForEach(Symbols.groups, id: \.title) { group in
                            Text(L(group.title)).font(.system(size: 12, weight: .semibold)).foregroundColor(.quiet)
                            grid(group.names)
                        }
                    } else {
                        let exact = NSImage(systemSymbolName: query, accessibilityDescription: nil) == nil || Symbols.all.contains(query) ? [] : [query]
                        let found = exact + Symbols.all.filter { $0.localizedCaseInsensitiveContains(query) }
                        if found.isEmpty { Note(L("Nothing found. Every name from Apple's free app SF Symbols works.")) }
                        grid(found)
                    }
                }
            }
        }
        .padding(14).frame(width: 330, height: 380)
    }

    private func grid(_ names: [String]) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
            ForEach(names, id: \.self) { name in
                Button { symbol = name } label: {
                    Image(systemName: name).font(.system(size: 16)).frame(width: 38, height: 34)
                        .background(RoundedRectangle(cornerRadius: 7).fill(symbol == name ? style.accentColor.opacity(0.35) : Color.primary.opacity(0.06))).contentShape(Rectangle())
                }
                .buttonStyle(.plain).help(name).accessibilityLabel(name)
            }
        }
    }
}

// MARK: - Shape

private struct ShapePage: View {
    let target: Target
    @ObservedObject var studio: Studio

    private let colours = ["#FFFFFF", "#1C1C22", "#FF6259", "#FF9F2E", "#FFD43B", "#5CC46A", "#4C8DFF", "#A45CFF", "#FF7DB4"]

    var body: some View {
        let design = studio.current
        Panel {
            Row(L("Kind"), help: L("Whether the icon is a tile, like an app, or a folder.")) {
                Picker(L("Kind"), selection: Binding(get: { design.base }, set: { new in studio.change { $0.choose(base: new) } })) {
                    Text(L("Icon")).tag(Design.Base.tile)
                    Text(L("Folder")).tag(Design.Base.folder)
                }
                .pickerStyle(.segmented).fixedSize()
            }
            if design.base == .tile { MenuRow(L("Shape"), help: L("The outline of the icon."), studio.bind(\.shape), Design.Shape.allCases.map { ($0, $0.title) }) }
            if design.base == .tile, design.shape == .rounded { Amount(title: L("Rounding"), help: L("How round the corners of the icon are."), value: studio.bind(\.corner), range: Design.cornerRange, percent: true, reset: design.corner == 0.13 ? nil : { studio.change { $0.corner = 0.13 } }) }
        }
        Panel {
            MenuRow(design.base == .folder ? L("Colour of the folder") : L("Background"), help: L("What fills it: its own colour, one colour, or a gradient."), Binding(get: { design.fill }, set: { new in studio.change { $0.choose(fill: new) } }), Design.Fill.allCases.map { ($0, $0.title) })
            if design.fill != .none { ColourRow(title: L("Colour"), help: L("The colour of this part of the icon."), hex: studio.bind(\.colour), choices: colours) }
            if design.fill == .gradient {
                ColourRow(title: L("Second colour"), help: L("The colour at the end of the gradient."), hex: studio.bind(\.colour2), choices: colours)
                SwitchRow(L("Third colour"), help: L("Adds a colour in the middle of the gradient."), Binding(get: { !design.colour3.isEmpty }, set: { on in studio.change { $0.colour3 = on ? "#FF7DB4" : "" } }))
                if !design.colour3.isEmpty { ColourRow(title: L("Colour in the middle"), help: L("The colour in the middle of the gradient."), hex: studio.bind(\.colour3), choices: colours) }
                MenuRow(L("Kind of gradient"), help: L("How the colours run: straight, from the middle, or around."), studio.bind(\.blend), Design.Blend.allCases.map { ($0, $0.title) })
                if design.blend != .round { Amount(title: L("Direction"), help: L("Turns the direction in which the colours run."), value: studio.bind(\.angle), range: Design.turnRange, reset: design.angle == 0 ? nil : { studio.change { $0.angle = 0 } }) }
            }
            if design.fill != .none || design.base == .folder {
                MenuRow(L("Pattern"), help: L("Draws dots, stripes or another pattern over the background."), studio.bind(\.pattern), Design.Pattern.allCases.map { ($0, $0.title) })
                if design.pattern != .none {
                    ColourRow(title: L("Colour of the pattern"), help: L("The colour of the dots, stripes or lines."), hex: studio.bind(\.patternColour), choices: colours)
                    Amount(title: L("Strength"), help: L("How clearly you see the pattern."), value: studio.bind(\.patternStrength), range: 0...1, percent: true, reset: design.patternStrength == 0.25 ? nil : { studio.change { $0.patternStrength = 0.25 } })
                    Amount(title: L("Size"), help: L("How large the pattern is."), value: studio.bind(\.patternSize), range: Design.patternRange, percent: true, reset: design.patternSize == 0.1 ? nil : { studio.change { $0.patternSize = 0.1 } })
                }
            }
            if design.fill != .none, design.base == .tile {
                More("background", studio) {
                    Amount(title: L("Opacity"), help: L("How solid it is. Lower lets more shine through."), value: studio.bind(\.fillOpacity), range: 0...1, percent: true, reset: design.fillOpacity == 1 ? nil : { studio.change { $0.fillOpacity = 1 } })
                    Amount(title: L("Shadow below the icon"), help: L("Puts a soft shadow below the whole icon."), value: studio.bind(\.lift), range: 0...1, percent: true, reset: design.lift == 0.3 ? nil : { studio.change { $0.lift = 0.3 } })
                }
            }
        }
        Panel {
            if design.base == .tile, design.shape != .free { Amount(title: L("Relief"), help: L("Makes the icon look thick, with light on its upper edge."), value: studio.bind(\.depth), range: 0...1, percent: true, reset: design.depth == 0 ? nil : { studio.change { $0.depth = 0 } }) }
            Amount(title: L("Gloss"), help: L("Adds a shine on the upper half."), value: studio.bind(\.gloss), range: 0...1, percent: true, reset: design.gloss == 0 ? nil : { studio.change { $0.gloss = 0 } })
            if design.base == .tile, design.shape != .free {
                Amount(title: L("Border"), help: L("Draws a line along the edge of the icon."), value: studio.bind(\.border), range: Design.borderRange, percent: true, reset: design.border == 0 ? nil : { studio.change { $0.border = 0 } })
                if design.border > 0 { ColourRow(title: L("Colour of the border"), help: L("The colour of that line."), hex: studio.bind(\.borderColour), choices: colours) }
            } else if design.base == .tile { Note(L("Choose a shape to add a border.")) }
        }
    }
}

// MARK: - Badge

private struct BadgePage: View {
    @ObservedObject var studio: Studio
    @Local private var symbolsOpen = false

    var body: some View {
        let design = studio.current
        Panel {
            MenuRow(L("Badge"), help: L("Puts a small round mark in a corner of the icon."), studio.bind(\.badge), Design.Badge.allCases.map { ($0, $0.title) })
            if design.badge == .none { Note(L("A small round mark on the icon, to recognise a project or client for instance.")) }
            if design.badge == .symbol {
                Row(L("Symbol"), help: L("Opens a list with symbols to choose from.")) {
                    Button { symbolsOpen = true } label: { Image(systemName: design.badgeSymbol).frame(width: 40) }.accessibilityLabel(L("Choose a symbol"))
                        .popover(isPresented: $symbolsOpen, arrowEdge: .leading) { SymbolPicker(symbol: studio.bind(\.badgeSymbol)) }
                }
            }
            if design.badge == .text { Row(L("Emoji or text"), help: L("Type a few letters or an emoji; it appears on the icon right away.")) { EmojiField(text: studio.bind(\.badgeText), most: 4) } }
        }
        if design.badge != .none {
            Panel {
                MenuRow(L("Shape"), help: L("The shape behind the sign of the badge."), studio.bind(\.badgePlate), Design.Plate.allCases.map { ($0, $0.title) })
                if design.badgePlate != .none { ColourRow(title: L("Colour"), help: L("The colour of this part of the icon."), hex: studio.bind(\.badgeColour), choices: Palette.ink) }
                ColourRow(title: L("Colour of the sign"), help: L("The colour of the symbol or text in the badge."), hex: studio.bind(\.badgeInk), choices: Palette.ink)
            }
            Panel {
                MenuRow(L("Corner"), help: L("The corner of the icon where the badge is."), studio.bind(\.badgeCorner), Design.Corner.allCases.map { ($0, $0.title) })
                Amount(title: L("Size"), help: L("How large it is on the icon."), value: studio.bind(\.badgeSize), range: Design.badgeRange, percent: true)
            }
        }
    }
}
