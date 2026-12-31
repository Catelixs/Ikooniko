import SwiftUI

/// Everything that is on the icon, in one list. What is on top in the list, is on top on the icon.
struct LayersPanel: View {
    @ObservedObject var studio: Studio
    let isFolder: Bool
    @Environment(\.style) private var style

    var body: some View {
        let design = studio.current, order = design.order, open = studio.openLayer.flatMap { design.layers.indices.contains($0) ? $0 : nil }, isFull = design.content != .none && design.layers.count >= Layer.most
        Panel(spacing: 6) {
            Text(L("On this icon"))
            ForEach(Array(order.enumerated().reversed()), id: \.offset) { place, item in row(item, design, isOpen: item == open, isFront: place == order.count - 1, isBack: place == 0) }
            Button { studio.page = .shape } label: {
                HStack(spacing: 8) {
                    Image(systemName: design.base == .folder ? "folder.fill" : "app.fill").foregroundColor(design.fill == .none ? .quiet : Color(hex: design.colour)).frame(width: 24, height: 24)
                    Text(design.base == .folder ? L("The folder itself") : L("Background and shape")).font(.system(size: 12))
                    Spacer()
                    Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundColor(.quiet).padding(.trailing, 4)
                }
                .padding(.horizontal, 8).padding(.vertical, 4).contentShape(Rectangle())
            }
            .buttonStyle(.plain).help(L("Colour, shape and pattern"))
            HStack(spacing: 6) {
                add(L("Photo"), "photo") { studio.addImage() }
                add(L("Symbol"), "star") { studio.add(.symbol) }
                add(L("Text"), "textformat") { studio.add(.text) }
            }
            .controlSize(.small).disabled(isFull).padding(.top, 2)
            Note(order.isEmpty ? L("Nothing on it yet. Add an image, a symbol or a text.") : L("Click something here or on the icon. Then drag it to its place, or make it larger with the dot at its corner."))
        }
    }

    private func add(_ title: String, _ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Label(title, systemImage: symbol).lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity) }.help(L("Add: %@", title)).accessibilityLabel(L("Add: %@", title))
    }

    private func row(_ item: Int?, _ design: Design, isOpen: Bool, isFront: Bool, isBack: Bool) -> some View {
        let shown = item.map { design.layers[$0].design(on: design.base) } ?? design
        return HStack(spacing: 6) {
            Button { studio.layer = item } label: {
                HStack(spacing: 8) {
                    Group {
                        switch shown.content {
                        case .symbol: Image(systemName: shown.symbol)
                        case .image: if let thumb = Images.thumb(shown.image) { Image(nsImage: thumb).resizable().scaledToFit() } else { Image(systemName: "photo") }
                        case .original: Image(systemName: "app.dashed")
                        case .text, .none: Image(systemName: "textformat")
                        }
                    }
                    .frame(width: 24, height: 24)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(shown.content == .text ? shown.text : shown.content == .original ? L("Original icon") : shown.content.title).font(.system(size: 12, weight: isOpen ? .semibold : .regular)).lineLimit(1)
                        if item == nil, design.coversFolder { Text(L("Whole folder")).font(.system(size: 10)).foregroundColor(.quiet) }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityAddTraits(isOpen ? .isSelected : [])
            if isOpen {
                small("chevron.up", L("To the front")) { studio.moveLayer(item, 1) }.disabled(isFront)
                small("chevron.down", L("To the back")) { studio.moveLayer(item, -1) }.disabled(isBack)
                if let item { small("plus.square.on.square", L("Double it")) { studio.copyLayer(item) }.disabled(design.layers.count >= Layer.most) }
            }
            small("trash", L("Remove")) { if let item { studio.removeLayer(item) } else { studio.removePicture() } }
        }
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(style.shape(0.5).fill(isOpen ? style.accentColor.opacity(0.22) : Color.primary.opacity(0.05)))
    }

    private func small(_ symbol: String, _ title: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).font(.system(size: 11, weight: .medium)).frame(width: 18, height: 20).contentShape(Rectangle()) }.buttonStyle(.plain).help(title).accessibilityLabel(title)
    }
}

/// Of the layer that is open.
struct LayerSettings: View {
    let index: Int
    let layer: Layer
    @ObservedObject var studio: Studio
    @Local private var symbolsOpen = false

    var body: some View {
        let design = studio.current
        Panel {
            switch layer.kind {
            case .symbol:
                Row(L("Symbol"), help: L("Opens a list with symbols to choose from.")) {
                    Button { symbolsOpen = true } label: { Image(systemName: layer.symbol).frame(width: 40) }.accessibilityLabel(L("Choose a symbol"))
                        .popover(isPresented: $symbolsOpen, arrowEdge: .leading) { SymbolPicker(symbol: studio.bind(layer: index, \.symbol)) }
                }
                MenuRow(L("Thickness"), help: L("How thick the lines of the symbol are."), studio.bind(layer: index, \.weight), Design.Weight.allCases.map { ($0, $0.title) })
            case .text:
                Row(L("Emoji or text"), help: L("Type a few letters or an emoji; it appears on the icon right away.")) { EmojiField(text: studio.bind(layer: index, \.text), most: 12) }
                Row(L("Font"), help: L("The letters of the text on the icon.")) { Picker(L("Font"), selection: studio.bind(layer: index, \.font)) { ForEach(FontList.all(layer.font), id: \.0) { Text($0.1).tag($0.0) } }.frame(width: 170) }
            case .image:
                if design.base == .folder { Button { studio.cover(with: index) } label: { Label(L("Over the whole folder"), systemImage: "folder.fill") }.explained(L("Stretches the photo over the whole folder, in its shape.")) }
                Button { studio.askLayerImage(index) } label: { Label(L("Another image…"), systemImage: "photo") }.explained(L("Chooses another image from your Mac for this icon."))
            }
            if layer.kind != .image { ColourRow(title: L("Colour"), help: L("The colour of this part of the icon."), hex: studio.bind(layer: index, \.ink), choices: Palette.ink) }
            Amount(title: L("Size"), help: L("How large it is on the icon."), value: studio.bind(layer: index, \.size), range: Layer.sizeRange, percent: true)
            Amount(title: L("Turn"), help: L("Turns it around its middle."), value: studio.bind(layer: index, \.turn), range: Design.turnRange, reset: layer.turn == 0 ? nil : { studio.bind(layer: index, \.turn).wrappedValue = 0 })
            if design.base == .folder || design.shape != .free { SwitchRow(design.base == .folder ? L("Stay inside the folder") : L("Stay inside the shape"), help: L("Cuts off what sticks out over the edge."), studio.bind(layer: index, \.staysInside)) }
            More("layer", studio) {
                Amount(title: L("Left or right"), help: L("Moves it to the left or right. You can also drag it on the icon."), value: studio.bind(layer: index, \.x), range: Design.moveRange, percent: true)
                Amount(title: L("Up or down"), help: L("Moves it up or down. You can also drag it on the icon."), value: studio.bind(layer: index, \.y), range: Design.moveRange, percent: true)
                Amount(title: L("Opacity"), help: L("How solid it is. Lower lets more shine through."), value: studio.bind(layer: index, \.opacity), range: Design.opacityRange, percent: true)
                Amount(title: L("Shadow"), help: L("Puts a shadow behind it."), value: studio.bind(layer: index, \.shadow), range: 0...1, percent: true)
                SwitchRow(L("Mirror"), help: L("Swaps left and right."), studio.bind(layer: index, \.flip))
            }
        }
    }
}

/// Colours that run over everything that is selected.
struct SpreadPanel: View {
    @ObservedObject var studio: Studio
    let isFolders: Bool
    @Local private var from = "#FF6A88"
    @Local private var to = "#5A7BFF"

    var body: some View {
        Panel(spacing: 10) {
            Text(L("Colours over your selection"))
            Button { studio.spread(.rainbow) } label: {
                HStack(spacing: 8) {
                    Capsule().fill(LinearGradient(colors: (0..<7).map { Color(hue: Double($0) / 7, saturation: 0.62, brightness: 0.96) }, startPoint: .leading, endPoint: .trailing)).frame(width: 46, height: 10)
                    Text(L("Rainbow"))
                }
                .frame(maxWidth: .infinity)
            }
            .explained(L("Gives everything you selected its own colour, from red to purple."))
            HStack(spacing: 8) {
                picker(L("From"), $from)
                picker(L("To"), $to)
                Button { studio.spread(.between(from, to)) } label: { Text(L("Spread")).frame(maxWidth: .infinity) }.explained(L("Lets the colours run from the first to the second over your selection."))
            }
            if !isFolders { Note(L("In the order of your Dock, and then of the list. Tip: choose In the Dock above the list and press ⌘A.")) }
        }
    }

    private func picker(_ title: String, _ hex: Binding<String>) -> some View {
        HStack(spacing: 4) {
            Text(title).font(.system(size: 12))
            ColorPicker(title, selection: Binding(get: { Color(hex: hex.wrappedValue) }, set: { hex.wrappedValue = NSColor($0).hex }), supportsOpacity: false).labelsHidden()
        }
    }
}
