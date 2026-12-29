import SwiftUI

/// Something from the library or the themes that was removed or changed, to bring back with one click or ⌘Z.
struct Removed: Equatable {
    enum Item: Equatable { case style(SavedStyle), pack(Pack), changed(Pack) }
    let item: Item
    /// Where it was in the list.
    var index = 0

    /// The page it belongs to.
    var tab: Tab { if case .style = item { return .library } else { return .themes } }
    var text: String {
        switch item {
        case .style(let style): return L("“%@” was removed", style.name)
        case .pack(let pack): return L("“%@” was removed", pack.name)
        case .changed(let pack): return L("“%@” was changed", pack.name)
        }
    }
}

extension Studio {
    /// What undo is about on this page.
    var lastRemoved: Removed? { library.removed.last { $0.tab == tab } }

    /// Undo on the pages of the library and the themes. Shows what came back.
    func bringBack() {
        guard let last = lastRemoved else { return }
        library.bringBack(last)
        switch last.item {
        case .style(let style): libraryChoice = style.id
        case .pack(let pack), .changed(let pack): packID = pack.id
        }
    }

    // MARK: A theme of your own

    /// The theme with the icons of now. What is not on this Mac, or has its original icon, stays as it was in the theme.
    func updated(_ pack: Pack) -> Pack {
        let now = self.pack(named: pack.name, author: "", about: "")
        var new = pack, done = Set<Int>()
        for entry in now.icons {
            guard let index = new.icons.firstIndex(where: { $0.isFor(entry) }) else { new.icons.append(entry); done.insert(new.icons.count - 1); continue }
            // Two folders with one name: the first counts, as it does when the theme is used.
            if done.insert(index).inserted { new.icons[index].design = entry.design }
        }
        if new.license.isEmpty { new.license = now.license }
        // The names of other makers whose pictures are in it now.
        if !now.about.isEmpty, !new.about.contains(now.about) { new.about = [new.about, now.about].filter { !$0.isEmpty }.joined(separator: " · ") }
        return new
    }
}

extension Pack.Entry {
    func isFor(_ other: Pack.Entry) -> Bool {
        if folder != nil || other.folder != nil { return folder == other.folder }
        if let bundleID, let id = other.bundleID { return bundleID.lowercased() == id.lowercased() }
        return bundleID == nil && other.bundleID == nil && appName != nil && appName?.lowercased() == other.appName?.lowercased()
    }
}

/// Another name, maker or description for a theme of your own, and the icons of now.
struct EditPack: View {
    let pack: Pack
    @ObservedObject var studio: Studio
    @ObservedObject var library: Library
    @Environment(\.dismiss) private var dismiss
    @Local private var name = ""
    @Local private var author = ""
    @Local private var about = ""
    @Local private var takesIcons = false
    /// Made once, not again at every letter: nothing else changes while this is open.
    @Local private var updated: Pack?

    var body: some View {
        let clean = name.trimmingCharacters(in: .whitespaces), now = updated ?? pack
        VStack(alignment: .leading, spacing: 14) {
            Text(L("Change this theme")).font(.system(size: 18, weight: .bold))
            TextField(L("Name of the theme"), text: $name)
            TextField(L("Your name (optional)"), text: $author)
            TextField(L("Description (optional)"), text: $about)
            Toggle(L("Update with my icons of now"), isOn: $takesIcons).disabled(now.icons == pack.icons)
            Note(now.icons == pack.icons ? L("Your icons of now are already in it.") : L("Everything you changed goes into the theme, also what is not on your Mac yet. Other icons in the theme stay."))
            HStack {
                Spacer()
                Button(L("Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(L("Save")) {
                    var new = takesIcons ? now : pack
                    // Someone else's name that came with the pictures stays, unless the description was changed here.
                    let words = String(about.trimmingCharacters(in: .whitespaces).prefix(400))
                    if words != pack.about {
                        let makers = takesIcons && now.about != pack.about ? String(now.about.dropFirst(pack.about.isEmpty ? 0 : pack.about.count + 3)) : ""
                        new.about = [words, makers].filter { !$0.isEmpty }.joined(separator: " · ")
                    }
                    (new.name, new.author) = (String(clean.prefix(80)), String(author.trimmingCharacters(in: .whitespaces).prefix(80)))
                    library.changePack(new)
                    dismiss()
                }
                .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction).disabled(clean.isEmpty)
            }
        }
        .textFieldStyle(.roundedBorder).controlSize(.large).padding(22).frame(width: 440)
        .onAppear { (name, author, about, updated) = (pack.name, pack.author, pack.about, studio.updated(pack)) }
    }
}
