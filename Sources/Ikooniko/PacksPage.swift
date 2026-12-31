import SwiftUI

/// Complete looks, ready-made and your own.
struct PacksPage: View {
    @ObservedObject var studio: Studio
    @ObservedObject var library: Library
    @ObservedObject private var backdrop = Backdrop.shared
    @Environment(\.style) private var style
    @Local private var isMaking = false

    private var chosen: Pack? { (library.packs + backdrop.packs + Looks.packs).first { $0.id == studio.packID } }

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(spacing: 12) {
                SearchField(text: $studio.search, prompt: L("Search themes")).frame(maxWidth: 260).frame(maxWidth: .infinity, alignment: .leading)
                ScrollViewReader { place in ScrollView { list { studio.showPacks() }.padding(.bottom, 8) }
                    .onAppear { goToPacks(place) }.onChange(of: studio.spot) { goToPacks(place) }
                }
            }
            side.frame(width: 300)
        }
        .pageEdges()
        .onAppear { if chosen == nil { studio.packID = (library.packs.first ?? Looks.packs[0]).id } }
        .sheet(isPresented: $isMaking) { MakePack(studio: studio, library: library).familyLook(style.family) }
        // The panel on the right is about something that was found.
        .onChange(of: studio.search) {
            let wanted = Wanted(studio.search), found = (library.packs + backdrop.packs + Looks.packs).filter { $0.fits(wanted) }
            if !wanted.isEmpty, let first = found.first, !found.contains(where: { $0.id == studio.packID }) { studio.packID = first.id }
        }
        .background { Color.clear.sheet(item: $studio.changing) { EditPack(pack: $0, studio: studio, library: library).familyLook(style.family) } }
        .sheet(item: $studio.question) { FillSheet(question: $0, studio: studio).familyLook(style.family) }
    }

    private func goToPacks(_ place: ScrollViewProxy) {
        guard studio.spot == Studio.packs else { return }
        studio.spot = nil
        // They are only just there.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { withAnimation { place.scrollTo(Studio.packs, anchor: .top) } }
    }

    /// `showPacks`: goes to the packs of others, below all the themes.
    @ViewBuilder private func list(_ showPacks: @escaping () -> Void) -> some View {
        let wanted = Wanted(studio.search)
        if wanted.isEmpty { everything(showPacks) } else {
            let packs = (library.packs + backdrop.packs + Looks.packs).filter { $0.fits(wanted) }, online = OnlinePacks.all.filter { wanted.fits([$0.name, $0.author] + Wanted.both($0.about)) }
            VStack(alignment: .leading, spacing: 12) {
                if packs.isEmpty, online.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "magnifyingglass").font(.system(size: 26)).foregroundColor(.quiet)
                        Text(L("Nothing found for “%@”", studio.search)).familyHeading(15)
                        Button(L("Show everything")) { studio.search = "" }
                    }
                    .frame(maxWidth: .infinity).padding(.top, 70)
                }
                if !packs.isEmpty { LazyVGrid(columns: columns, alignment: .leading, spacing: 14) { ForEach(packs) { card($0) } } }
                if !online.isEmpty { OnlineSection(studio: studio, library: library, sources: online) }
            }
        }
    }

    private func everything(_ showPacks: @escaping () -> Void) -> some View {
        LazyVStack(alignment: .leading, spacing: 12) {
            Heading(L("Your themes"))
            LazyVGrid(columns: columns, alignment: .leading, spacing: 14) {
                Button { isMaking = true } label: {
                    VStack(spacing: 6) {
                        style.shape(0.75).fill(style.accentColor.opacity(0.16))
                            .overlay(style.shape(0.75).strokeBorder(style.accentColor, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
                            .overlay(Image(systemName: "plus").font(.system(size: 22, weight: .medium)).foregroundColor(style.accentColor))
                            .aspectRatio(1.6, contentMode: .fit)
                        Text(L("Make a theme of my icons")).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).explained(L("Keeps all icons you changed together, as one theme."))
                ForEach(library.packs) { card($0) }
            }
            if !backdrop.packs.isEmpty {
                Heading(title: L("Goes with your wallpaper")) { ScreenMenu() }.padding(.top, 6)
                LazyVGrid(columns: columns, alignment: .leading, spacing: 14) { ForEach(backdrop.packs) { card($0) } }
            }
            // What works right away comes first; what has to be downloaded is one click further.
            Heading(title: L("For your whole Mac")) {
                Button(action: showPacks) { Label(L("Whole icon packs"), systemImage: "arrow.down") }.controlSize(.small)
                    .explained(L("Goes to the packs of others that you can download."))
            }
            .padding(.top, 6)
            LazyVGrid(columns: columns, alignment: .leading, spacing: 14) { ForEach(Looks.packs) { card($0) } }
            OnlineSection(studio: studio, library: library, canClose: true).padding(.top, 6).id(OnlineSection.id)
        }
    }

    private var columns: [GridItem] { [GridItem(.adaptive(minimum: max(150, style.pictures)), spacing: 14)] }

    private func card(_ pack: Pack) -> some View {
        Card(title: L(pack.name), isSelected: pack.id == studio.packID, choose: { studio.packID = pack.id }) { Collage(pack: pack, studio: studio, count: 6) }
    }

    @ViewBuilder private var side: some View {
        if let pack = chosen {
            let matches = studio.matches(pack), isMine = library.packs.contains { $0.id == pack.id }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Panel {
                        Text(L(pack.name)).familyHeading(18)
                        if isMine, !pack.author.isEmpty { Note(L("Made by %@", pack.author)) }
                        if isMine, !pack.license.isEmpty { Note(L("Licence: %@", pack.license)).help(OnlineSection.meaning(pack.license)) }
                        if let source = OnlinePacks.all.first(where: { $0.id == pack.id }) {
                            Link(L("The page of the maker"), destination: source.page).buttonStyle(.link).font(.system(size: 12))
                            Note(L("The logos in it belong to the makers of the apps."))
                        }
                        if !pack.about.isEmpty { Text(pack.about).fixedSize(horizontal: false, vertical: true) }
                        Collage(pack: pack, studio: studio, count: 16).frame(height: 230).clipShape(style.shape(0.75))
                        Note(L("Fits %d apps and folders on your Mac.", matches.count))
                    }
                    Button { studio.start(pack, appliesNow: false) } label: { Label(L("Try it first"), systemImage: "eye").frame(maxWidth: .infinity) }.buttonStyle(.familyMain).disabled(matches.isEmpty).explained(L("Shows it in the window first. Nothing changes on your Mac until you click Apply."))
                    Button { studio.start(pack, appliesNow: true) } label: { Label(L("Apply right away"), systemImage: "checkmark").frame(maxWidth: .infinity) }.disabled(matches.isEmpty || studio.isBusy).explained(L("Puts it on your Mac at once. With Original you always get the old icon back."))
                    Note(L("With Try it first you see everything before anything changes, and you can leave icons out."))
                    if isMine {
                        if !pack.id.hasPrefix(OnlinePacks.prefix) { Button { studio.changing = pack } label: { Label(L("Change or update…"), systemImage: "pencil").frame(maxWidth: .infinity) }.explained(L("Gives it another name, or puts your icons of now in it.")) }
                        HStack {
                            Button { studio.export(pack) } label: { Label(L("Share…"), systemImage: "square.and.arrow.up").frame(maxWidth: .infinity) }.explained(L("Makes a file that someone else can open in Ikooniko."))
                            Button { library.removePack(pack.id); studio.packID = Looks.packs[0].id } label: { Label(L("Remove"), systemImage: "trash").frame(maxWidth: .infinity) }.explained(L("Takes the theme out of the list. Icons on your Mac stay, and with Undo you get it back."))
                        }
                    }
                }
                .controlSize(.large).padding(.bottom, 8)
            }
            .scrollIndicators(.never)
        }
    }
}

/// Your own icons in the style of a pack.
private struct Collage: View {
    let pack: Pack
    @ObservedObject var studio: Studio
    let count: Int

    var body: some View {
        let wide = count > 6 ? 4 : 3, points = count > 6 ? 58.0 : 44.0
        // First what the pack has its own icon for, then your Dock and a few folders.
        let own = studio.targets.filter { target in !target.isProtected && pack.icons.contains { $0.fits(target) } }
        let usual = studio.dock.compactMap(studio.target).filter { !$0.isProtected }
        let others = (usual + studio.apps.filter { !$0.isProtected && !usual.contains($0) }).prefix(count - (count > 6 ? 4 : 2)) + studio.folders.filter { !$0.isProtected }.prefix(count > 6 ? 4 : 2)
        let list = pack.apps == nil && pack.folders == nil ? own : own + others.filter { !own.contains($0) }
        ZStack {
            LinearGradient(colors: [Color.primary.opacity(0.05), Color.primary.opacity(0.13)], startPoint: .top, endPoint: .bottom)
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(points), spacing: 4), count: wide), spacing: 2) {
                ForEach(list.prefix(count)) { target in
                    if let design = pack.design(for: target) { Image(nsImage: Pictures.icon(design, for: target, points: 64)).resizable().interpolation(.high).frame(width: points, height: points) }
                }
            }
            if list.isEmpty { Image(systemName: "shippingbox").font(.system(size: 26)).foregroundColor(.quiet) }
        }
    }
}

/// Whole packs of others. Nothing is fetched until someone clicks.
private struct OnlineSection: View {
    static let id = Studio.packs
    @ObservedObject var studio: Studio
    @ObservedObject var library: Library
    var sources = OnlinePacks.all
    /// Not while someone searches: then what was found is always there.
    var canClose = false
    @ObservedObject private var online = OnlinePacks.shared
    @ObservedObject private var examples = PackExamples.shared
    @ObservedObject private var network = NuvikoOnline.shared

    /// A licence in plain words. Empty for one that Ikooniko does not know.
    static func meaning(_ license: String) -> String {
        license == "GPL-3.0" ? L("The licence is GPL-3.0: you may use, change and share it for free. Whoever shares it, keeps the same licence and the name of the maker.") : ""
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if canClose {
                More(Self.id, studio, title: L("Whole icon packs, free to download"), help: L("Shows or hides the packs of others. Nothing is downloaded until you click Download."), isForced: online.busy != nil) { packs }
            } else {
                Heading(L("Whole icon packs, free to download"))
                packs
            }
        }
    }

    @ViewBuilder private var packs: some View {
        Group {
            Note(L("Made by others, and free to use. The pack comes from GitHub in one piece; your Mac itself looks which icons fit your apps, so nobody sees what you have."))
            OfflineNotice(.other(en: "Getting an icon pack works again once you are online.", nl: "Een icoonpakket ophalen lukt weer zodra je online bent."), dutch: NuvikoFamily.isDutch)
            ForEach(sources) { source in
                Panel {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 12) { about(source); Spacer(minLength: 8); buttons(source) }
                        VStack(alignment: .leading, spacing: 8) { about(source); HStack(spacing: 12) { buttons(source) } }
                    }
                    examples(source)
                }
            }
        }
    }

    private func about(_ source: OnlinePacks.Source) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(source.name).familyHeading(14)
            Note(L(source.about))
            Text(L("By %@", source.author) + " · " + L("Free to use and share") + " · \(source.megabytes) MB").font(.system(size: 11)).foregroundColor(.quiet)
                .help(Self.meaning(source.license))
            Link(L("The page of the maker"), destination: source.page).buttonStyle(.link).font(.system(size: 11)).help(source.page.absoluteString)
        }
        .frame(minWidth: 200, alignment: .leading)
    }

    @ViewBuilder private func buttons(_ source: OnlinePacks.Source) -> some View {
        if online.busy == source.id {
            if let part = online.part {
                ProgressView(value: part).frame(width: 90)
                Button(L("Cancel")) { online.cancel() }
            } else { ProgressView().controlSize(.small); Text(L("Unpacking…")).foregroundColor(.quiet) }
        } else {
            if library.packs.contains(where: { $0.id == source.id }) {
                Button { studio.packID = source.id } label: { Label(L("Show"), systemImage: "checkmark") }.fixedSize().explained(L("Shows this pack on the right."))
            } else {
                if examples.pictures[source.id] == nil {
                    Button { examples.get(source) } label: { Text(L("Examples")) }.disabled(examples.busy != nil || !network.isOnline).fixedSize()
                        .help(L("Gets a few small pictures from GitHub, the same ones for everybody."))
                }
                Button { online.get(source) } label: { Label(L("Download"), systemImage: "arrow.down.circle") }.disabled(online.busy != nil || !network.isOnline).fixedSize()
                    .explained(L("Gets the whole pack from GitHub. Your icons stay as they are until you choose it."))
            }
        }
    }

    @ViewBuilder private func examples(_ source: OnlinePacks.Source) -> some View {
        if examples.busy == source.id { ProgressView().controlSize(.small).frame(height: 40) } else if let pictures = examples.pictures[source.id], !library.packs.contains(where: { $0.id == source.id }) {
            HStack(spacing: 8) { ForEach(pictures.indices, id: \.self) { Image(nsImage: pictures[$0]).resizable().interpolation(.high).scaledToFit().frame(maxWidth: 40, maxHeight: 40) } }
                .accessibilityElement().accessibilityLabel(L("Examples") + ": " + source.name)
        }
    }
}

/// What to do with the apps a pack has no icon for.
private struct FillSheet: View {
    let question: Studio.Question
    @ObservedObject var studio: Studio
    @Environment(\.dismiss) private var dismiss
    @Local private var remembers = false
    @Local private var isDone = false

    var body: some View {
        let fitting = question.fitting, some = question.missing.prefix(6)
        VStack(alignment: .leading, spacing: 14) {
            Text(L("%@ does not have every app", L(question.pack.name))).familyHeading(18)
            Text(L("There is no icon in it for %d of your apps. Shall Ikooniko make a version of those that goes with it?", question.missing.count)).fixedSize(horizontal: false, vertical: true)
            Panel {
                row(L("Now")) { target in Pictures.icon(studio.design(for: target), for: target, points: 52) }(some)
                row(L("Matching")) { target in Pictures.icon(fitting.design(for: target), for: target, points: 52) }(some)
            }
            Note(L("Their own icon gets the shape and background of the pack.") + (question.appliesNow ? "" : " " + L("Nothing changes on your Mac until you click Apply.")))
            Toggle(L("Do this every time (you can change it in Settings)"), isOn: $remembers)
            HStack {
                Button(L("Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button(L("Leave them as they are")) { finish(false) }
                Button(L("Make a matching version")) { finish(true) }.buttonStyle(.familyMain).keyboardShortcut(.defaultAction)
            }
            .controlSize(.large)
        }
        .padding(22).frame(width: 600)
    }

    private func row(_ title: String, _ picture: @escaping (Target) -> NSImage) -> (ArraySlice<Target>) -> AnyView {
        { targets in
            AnyView(HStack(spacing: 8) {
                Text(title).foregroundColor(.quiet).frame(width: 74, alignment: .leading)
                ForEach(targets) { target in Image(nsImage: picture(target)).resizable().frame(width: 52, height: 52).help(target.name).accessibilityLabel(target.name) }
            })
        }
    }

    private func finish(_ fills: Bool) {
        guard !isDone else { return }
        isDone = true
        if remembers { AppSettings.shared.change { $0.fills = fills ? .match : .leave } }
        dismiss()
        studio.use(question.pack, fills: fills, appliesNow: question.appliesNow)
    }
}

private struct MakePack: View {
    @ObservedObject var studio: Studio
    @ObservedObject var library: Library
    @Environment(\.dismiss) private var dismiss
    @Local private var name = ""
    @Local private var author = ""
    @Local private var about = ""
    @Local private var isMade = false

    var body: some View {
        let pack = studio.pack(named: name.trimmingCharacters(in: .whitespaces), author: author, about: about)
        VStack(alignment: .leading, spacing: 14) {
            Text(L("Make a theme of my icons")).familyHeading(18)
            if pack.icons.isEmpty {
                Note(L("Change a few icons first. Everything you changed then goes into the theme."))
            } else {
                Note(L("Icons in the theme: %d. That is everything you changed, also what is not on your Mac yet.", pack.icons.count))
                TextField(L("Name of the theme"), text: $name)
                TextField(L("Your name (optional)"), text: $author)
                TextField(L("Description (optional)"), text: $about)
                Note(L("Sharing it? Only use images you made yourself or that you may share. Original icons of apps are never put in the file."))
            }
            HStack {
                Spacer()
                Button(L("Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(L("Make")) {
                    guard !isMade else { return }
                    isMade = true
                    library.addPack(pack)
                    studio.packID = pack.id
                    dismiss()
                }
                .buttonStyle(.familyMain).keyboardShortcut(.defaultAction).disabled(pack.icons.isEmpty || pack.name.isEmpty)
            }
        }
        .textFieldStyle(.roundedBorder).controlSize(.large).padding(22).frame(width: 440)
    }
}
