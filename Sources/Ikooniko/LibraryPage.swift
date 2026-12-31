import SwiftUI
import UniformTypeIdentifiers

/// A search field in the style of the theme. ⌘F goes to it.
struct SearchField: View {
    @Binding var text: String
    var prompt = L("Search")
    @Environment(\.style) private var style
    @FocusState private var isSearching: Bool

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "magnifyingglass").foregroundColor(style.quiet)
            TextField(prompt, text: Binding(get: { text }, set: { if text != $0 { text = $0 } })).textFieldStyle(.plain).focused($isSearching).onExitCommand { text = "" }
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundColor(style.quiet) }.buttonStyle(.plain).help(L("Clear search")).accessibilityLabel(L("Clear search"))
            }
        }
        .padding(.horizontal, 9).frame(height: 30)
        .background(Capsule().fill(Color(nsColor: style.box)))
        .overlay(Capsule().strokeBorder(isSearching ? style.accentColor : Color(nsColor: style.border), lineWidth: isSearching ? 2 : 1))
        .background(Button("") { isSearching = true }.keyboardShortcut("f").opacity(0).accessibilityHidden(true))
    }
}

extension Studio {
    /// Something to show a saved icon on: one with the original icon in it is shown on an app of your own.
    func example(for design: Design) -> Target {
        guard design.content == .original else { return .creator }
        return dock.lazy.compactMap(target).first { !$0.isProtected } ?? apps.first { !$0.isProtected } ?? .creator
    }

    /// The one next to it is chosen then, as in Finder.
    func remove(style: SavedStyle) {
        let index = library.styles.firstIndex { $0.id == style.id } ?? 0
        library.removeStyle(style.id)
        if libraryChoice == style.id { libraryChoice = library.styles.isEmpty ? nil : library.styles[min(index, library.styles.count - 1)].id }
    }

    func askIcons() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = Images.types
        panel.allowsMultipleSelection = true
        panel.message = L("Choose images for your library")
        if panel.runModal() == .OK { tab = .library; drop(panel.urls) }
    }
}

/// Someone's own icons: favourites, categories, and everything you can do with one.
struct LibraryPage: View {
    @ObservedObject var studio: Studio
    @ObservedObject var library: Library
    @Environment(\.style) private var style
    @Local private var query = ""
    @Local private var onlyFavourites = false
    /// Nil: all of them.
    @Local private var category: String?

    private var shown: [SavedStyle] {
        library.styles.filter { item in
            (!onlyFavourites || item.isFavourite) && (category == nil || item.category == category)
                && (query.isEmpty || item.name.localizedCaseInsensitiveContains(query) || item.category.localizedCaseInsensitiveContains(query))
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(spacing: 12) {
                HStack(spacing: 6) {
                    SearchField(text: $query).frame(minWidth: 90, maxWidth: 260)
                    Spacer(minLength: 0)
                    Button { studio.askIcons() } label: { Label(L("Add images"), systemImage: "plus") }.fixedSize().explained(L("Puts images from your Mac in your library. The files stay where they are."))
                }
                if !library.styles.isEmpty {
                    ScrollView(.horizontal) {
                        HStack(spacing: 6) {
                            Chip(title: L("All"), icon: "square.grid.2x2", isOn: !onlyFavourites && category == nil, help: L("Shows everything in the list.")) { (onlyFavourites, category) = (false, nil) }
                            Chip(title: L("Favourites"), icon: "star", isOn: onlyFavourites, help: L("Shows only the icons with a star.")) { (onlyFavourites, category) = (true, nil) }
                            ForEach(library.categories, id: \.self) { name in Chip(title: name, icon: "tag", isOn: category == name, help: L("Shows only the icons of this category.")) { (onlyFavourites, category) = (false, name) } }
                        }
                    }
                    .scrollIndicators(.never)
                }
                if library.styles.isEmpty { empty } else if shown.isEmpty { Text(L("Nothing here yet")).foregroundColor(style.quiet).frame(maxWidth: .infinity, maxHeight: .infinity) } else {
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 112), spacing: 10)], spacing: 10) { ForEach(shown) { cell($0) } }.padding(.bottom, 8)
                    }
                }
            }
            if let item = library.styles.first(where: { $0.id == studio.libraryChoice }) { LibraryDetail(item: item, studio: studio, library: library).id(item.id).frame(width: 280) }
        }
        .pageEdges()
        .onAppear { if !library.styles.contains(where: { $0.id == studio.libraryChoice }) { studio.libraryChoice = library.styles.first?.id } }
        // A category can go when its last icon leaves it.
        .onReceive(library.$styles) { all in if let category, !all.contains(where: { $0.category == category }) { self.category = nil } }
    }

    private var empty: some View {
        VStack(spacing: 12) {
            Image(systemName: "books.vertical").font(.system(size: 34)).foregroundColor(style.quiet)
            Text(L("Your library is still empty")).familyHeading(16)
            Text(L("Drag images to this window, or make an icon yourself. Everything you keep here is one click away for every app and folder.")).foregroundColor(style.quiet).multilineTextAlignment(.center).frame(maxWidth: 380)
            HStack {
                Button(L("Add images")) { studio.askIcons() }
                Button(L("Make an icon")) { studio.tab = .creator }.buttonStyle(.familyMain)
            }
            .controlSize(.large)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func cell(_ item: SavedStyle) -> some View {
        let isChosen = item.id == studio.libraryChoice
        return Button { studio.libraryChoice = item.id } label: {
            VStack(spacing: 4) {
                Image(nsImage: Pictures.icon(item.design, for: studio.example(for: item.design), points: 72)).resizable().frame(width: 72, height: 72)
                Text(item.name).font(.system(size: 12, weight: isChosen ? .semibold : .regular)).lineLimit(1)
            }
            .padding(8).frame(maxWidth: .infinity)
            .background(style.shape(0.75).fill(isChosen ? style.accentColor.opacity(0.22) : Color(nsColor: style.box)))
            .overlay(style.shape(0.75).strokeBorder(isChosen ? style.accentColor : Color(nsColor: style.border), lineWidth: isChosen ? 1.5 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel(item.name).accessibilityAddTraits(isChosen ? .isSelected : [])
        .overlay(alignment: .topTrailing) {
            Button { library.changeStyle(item.id) { $0.isFavourite.toggle() } } label: {
                Image(systemName: item.isFavourite ? "star.fill" : "star").font(.system(size: 12)).foregroundColor(item.isFavourite ? .yellow : .quiet).frame(width: 26, height: 26).contentShape(Rectangle())
            }
            .buttonStyle(.plain).explained(L("Marks it as a favourite, so it comes first.")).accessibilityLabel(L("Favourite")).accessibilityAddTraits(item.isFavourite ? .isSelected : [])
        }
        .contextMenu {
            Button(L("Use on…")) { studio.placing = item.design }
            Button(L("Edit in the Icon Creator")) { studio.edit(item) }
            Button(L("Remove")) { studio.remove(style: item) }
        }
    }
}

private struct LibraryDetail: View {
    let item: SavedStyle
    @ObservedObject var studio: Studio
    @ObservedObject var library: Library
    @Environment(\.style) private var style
    @Local private var name = ""
    @Local private var category = ""

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                Panel {
                    Image(nsImage: Pictures.icon(item.design, for: studio.example(for: item.design), points: 148)).resizable().frame(width: 148, height: 148).frame(maxWidth: .infinity)
                    TextField(L("Name"), text: $name).textFieldStyle(.roundedBorder).onSubmit(rename).onChange(of: name) { rename() }
                    HStack {
                        TextField(L("Category"), text: $category).textFieldStyle(.roundedBorder).onSubmit(sort)
                        let others = library.categories.filter { $0 != item.category }
                        if category.trimmingCharacters(in: .whitespaces) != item.category { Button(L("Save"), action: sort) } else if !others.isEmpty {
                            Menu { ForEach(others, id: \.self) { other in Button(other) { category = other; sort() } } } label: { Image(systemName: "tag") }.menuStyle(.borderlessButton).fixedSize().help(L("Category")).accessibilityLabel(L("Category"))
                        }
                    }
                }
                Button { studio.placing = item.design } label: { Label(L("Use on…"), systemImage: "arrow.right.circle").frame(maxWidth: .infinity) }.buttonStyle(.familyMain).explained(L("Choose which apps and folders get this icon."))
                Button { studio.edit(item) } label: { Label(L("Edit in the Icon Creator"), systemImage: "paintbrush.pointed").frame(maxWidth: .infinity) }.explained(L("Opens it in the Icon Creator. It only changes when you save it."))
                ExportMenu { studio.export(item.design, for: studio.example(for: item.design), named: item.name, as: $0) }
                HStack {
                    Button { studio.share(item) } label: { Label(L("Share…"), systemImage: "square.and.arrow.up").frame(maxWidth: .infinity) }.explained(L("Makes a file that someone else can open in Ikooniko."))
                    Button { studio.remove(style: item) } label: { Label(L("Remove"), systemImage: "trash").frame(maxWidth: .infinity) }.explained(L("Takes it out of your library. With Undo you get it back."))
                }
            }
            .controlSize(.large).padding(.bottom, 8)
        }
        .scrollIndicators(.never)
        .onAppear { (name, category) = (item.name, item.category) }
    }

    private func rename() {
        let clean = String(name.trimmingCharacters(in: .whitespaces).prefix(80))
        if !clean.isEmpty { library.changeStyle(item.id) { $0.name = clean } }
    }

    private func sort() {
        let clean = String(category.trimmingCharacters(in: .whitespaces).prefix(40))
        category = clean
        library.changeStyle(item.id) { $0.category = clean }
    }
}

struct ExportMenu: View {
    let export: (UTType) -> Void

    var body: some View {
        Menu {
            Button(L("Image (PNG)…")) { export(.png) }
            Button(L("Icon with all sizes (ICNS)…")) { export(.icns) }
        } label: { Label(L("Export"), systemImage: "square.and.arrow.down").frame(maxWidth: .infinity) }.explained(L("Saves the icon as an image or as an icon file, to use somewhere else."))
    }
}

/// Which apps and folders get an icon.
struct PlaceSheet: View {
    let design: Design
    @ObservedObject var studio: Studio
    @Environment(\.style) private var style
    @Environment(\.dismiss) private var dismiss
    @Local private var query = ""
    @Local private var chosen: [String] = []

    var body: some View {
        let list = (studio.apps + studio.folders).filter { !$0.isProtected && (query.isEmpty || $0.name.localizedCaseInsensitiveContains(query)) }
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(nsImage: Pictures.icon(design, for: studio.example(for: design), points: 48)).resizable().frame(width: 48, height: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("What gets this icon?")).familyHeading(18)
                    Note(L("Click one or more apps and folders."))
                }
            }
            SearchField(text: $query)
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 6)], spacing: 6) {
                    ForEach(list) { target in
                        let isOn = chosen.contains(target.path)
                        Button { if isOn { chosen.removeAll { $0 == target.path } } else { chosen.append(target.path) } } label: {
                            VStack(spacing: 3) {
                                Image(nsImage: Pictures.icon(isOn ? design : studio.design(for: target), for: target, points: 64)).resizable().frame(width: 52, height: 52)
                                Text(target.name).font(.system(size: 11)).lineLimit(1)
                            }
                            .padding(6).frame(maxWidth: .infinity)
                            .background(style.shape(0.6).fill(isOn ? style.accentColor.opacity(0.25) : .clear)).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).help(target.isFolder ? target.name + "\n" + target.place : target.name).accessibilityLabel(target.name).accessibilityAddTraits(isOn ? .isSelected : [])
                    }
                }
            }
            .frame(height: 340)
            HStack {
                Button(L("Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button(L("Apply right away")) { put(); studio.apply(chosen.compactMap(studio.target)) }.disabled(chosen.isEmpty || studio.isBusy).explained(L("Puts it on your Mac at once. With Original you always get the old icon back."))
                Button(L("Try it first")) { put() }.buttonStyle(.familyMain).keyboardShortcut(.defaultAction).disabled(chosen.isEmpty).explained(L("Shows it in the window first. Nothing changes on your Mac until you click Apply."))
            }
            .controlSize(.large)
        }
        .padding(22).frame(width: 560)
    }

    private func put() {
        studio.put(design, on: chosen.compactMap(studio.target))
        dismiss()
    }
}
