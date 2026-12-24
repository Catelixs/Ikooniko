import AppKit

/// A sign for a folder that says what is in it, found by its name. In Dutch and English, whatever the language of the window is.
enum FolderNames {
    /// The first one that fits wins, so what is more precise comes first. `=`: only the whole word, `^`: only where a word begins.
    static let signs: [(symbol: String, words: [String])] = [
        ("arrow.down", ["download", "opgehaald"]), ("desktopcomputer", ["desktop", "bureaublad"]), ("camera.viewfinder", ["screenshot", "schermafbeelding", "schermfoto"]), ("camera.fill", ["camera", "fotografie", "photography", "lightroom"]),
        ("paintbrush.fill", ["design", "ontwerp", "=art", "=kunst", "tekening", "drawing", "illustrat", "figma", "photoshop", "creati"]),
        ("photo.fill", ["photo", "foto", "picture", "afbeelding", "image", "plaatjes", "wallpaper", "achtergrond"]),
        ("music.note", ["music", "muziek", "song", "playlist", "album", "spotify", "=audio", "=beats"]), ("mic.fill", ["podcast", "opname", "recording", "=voice"]),
        ("film", ["movie", "film", "video", "=reels", "premiere", "youtube", "capcut"]),
        ("gamecontroller.fill", ["game", "gaming", "spelletje", "=spel", "=spellen", "steam", "minecraft", "roblox", "nintendo", "playstation"]),
        ("graduationcap.fill", ["school", "studie", "study", "college", "universi", "huiswerk", "homework", "=les", "lessen", "examen", "=exam", "=exams", "opleiding", "=mbo", "=hbo", "thesis", "scriptie"]),
        ("eurosign", ["finan", "geld", "money", "belasting", "=tax", "=taxes", "=bank", "budget", "salaris", "salary", "boekhoud"]),
        ("doc.text.fill", ["factu", "invoice", "receipt", "bonnen", "bonnetje", "contract", "offerte", "=quotes", "polis"]),
        ("briefcase.fill", ["=werk", "=work", "zakelijk", "business", "bedrijf", "company", "=kantoor", "=office", "=stage", "=job"]), ("person.2.fill", ["klant", "client", "customer", "familie", "family", "=team", "vrienden", "friends"]),
        ("chevron.left.forwardslash.chevron.right", ["=code", "coding", "develop", "programm", "github", "=repo", "=repos", "=src", "^script", "website", "=dev", "xcode"]),
        ("square.grid.2x2.fill", ["=apps", "=app", "applicati", "programma", "software"]), ("hammer.fill", ["project", "bouw", "=build", "=diy", "klus"]),
        ("airplane", ["reis", "reizen", "travel", "vakantie", "holiday", "vacation", "=trip", "=trips"]), ("fork.knife", ["=recept", "=recepten", "recipe", "=koken", "cooking", "=eten", "=food"]),
        ("dumbbell.fill", ["fitness", "=gym", "^sport", "training", "workout"]), ("cross.case.fill", ["gezond", "health", "medisch", "medical", "^zorg", "=dokter"]), ("pawprint.fill", ["=hond", "=kat", "=dog", "=cat", "huisdier", "=pet", "=pets", "dieren"]),
        ("car.fill", ["=auto", "=car", "=cars", "voertuig", "rijbewijs"]), ("house.fill", ["=huis", "=home", "=thuis", "woning", "=house", "hypotheek", "mortgage"]), ("gift.fill", ["cadeau", "=gift", "=gifts", "verjaardag", "birthday", "kerst", "christmas"]),
        ("book.fill", ["=boek", "boeken", "=book", "=books", "e-boek", "=ebook", "=ebooks", "=lezen", "reading", "=pdf", "=pdfs"]), ("note.text", ["notitie", "=notes", "=note", "aantekening"]), ("person.crop.rectangle.fill", ["=cv", "resume", "sollicit", "paspoort", "passport", "=identiteit"]),
        ("externaldrive.fill", ["backup", "reservekopie", "=kopie"]), ("archivebox.fill", ["archief", "archive", "=oud", "=old"]), ("textformat", ["=font", "=fonts", "lettertype"]), ("star.fill", ["favoriet", "favorite", "favourite", "belangrijk", "important"]),
        ("lock.fill", ["priv", "geheim", "secret", "wachtwoord", "password"]), ("trash.fill", ["=trash", "prullenbak", "rommel", "=junk", "=temp", "=tmp"]), ("cloud.fill", ["cloud", "dropbox", "onedrive", "=drive"]),
        ("globe", ["=public", "publiek", "=sites", "=web", "internet"]), ("envelope.fill", ["=mail", "=email", "e-mail", "brieven", "=letters"]), ("calendar", ["agenda", "calendar", "planning", "=events"]), ("doc.fill", ["document", "=docs", "bestanden", "=files", "papier"])
    ]

    static func symbol(for name: String) -> String? {
        let clean = name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en")).lowercased()
        let words = Set(clean.split { !$0.isLetter }.map(String.init))
        func fits(_ word: String) -> Bool {
            let rest = String(word.dropFirst())
            return word.hasPrefix("=") ? words.contains(rest) : word.hasPrefix("^") ? words.contains { $0.hasPrefix(rest) } : clean.contains(word)
        }
        return signs.first { $0.words.contains(where: fits) }?.symbol
    }
}

/// Colours that run over several icons, such as a rainbow through the Dock.
enum Spread {
    enum Kind: Equatable { case rainbow, between(String, String) }

    static func colour(_ kind: Kind, _ index: Int, of count: Int) -> String {
        switch kind {
        case .rainbow: return NSColor(colorSpace: .sRGB, hue: Double(index) / Double(max(count, 1)), saturation: 0.62, brightness: 0.96, alpha: 1).hex
        case .between(let from, let to):
            let part = count < 2 ? 0 : Double(index) / Double(count - 1)
            return (NSColor(hex: from).blended(withFraction: part, of: NSColor(hex: to)) ?? NSColor(hex: from)).hex
        }
    }

    /// The same icon in another colour, the way this icon has its colour.
    static func tint(_ design: Design, _ hex: String) -> Design {
        let base = NSColor(hex: hex)
        func mixed(_ part: Double, _ other: NSColor) -> String { (base.blended(withFraction: part, of: other) ?? base).hex }
        var new = design
        if design.base == .folder {
            if design.fill == .none { new.fill = .solid }
        } else if design.fill == .none {
            if design.filter == .duotone, design.content != .symbol, design.content != .text {
                (new.dark, new.light, new.match) = (mixed(0.72, .black), mixed(0.72, .white), "")
                return new
            }
            new.choose(fill: .gradient)
        }
        (new.colour, new.colour2, new.colour3, new.match) = (hex, mixed(0.3, .black), "", "")
        return new
    }
}

extension Studio {
    // MARK: A style from one icon to another

    func copyStyle(_ target: Target? = nil) { if let target = target ?? changeable.first { copied = design(for: target) } }
    func pasteStyle(_ targets: [Target]? = nil) {
        guard let copied else { return NSSound.beep() }
        replace((targets ?? changeable).map { ($0, copied) })
    }

    // MARK: Signs on folders

    /// A sign that fits the name, for every folder whose name is known. Returns how many that were.
    @discardableResult func addSigns(to targets: [Target]) -> Int {
        let found = targets.filter { $0.isFolder && !$0.isProtected }.compactMap { target -> (Target, Design)? in
            guard let symbol = FolderNames.symbol(for: target.url.lastPathComponent) ?? FolderNames.symbol(for: target.name) else { return nil }
            var new = design(for: target)
            // Someone's own picture is worth more than a sign.
            guard new.content != .image, new.content != .text else { return nil }
            new.choose(base: .folder)
            new.choose(content: .symbol)
            new.symbol = symbol
            return (target, new)
        }
        replace(found)
        if found.isEmpty { library.message = L("No sign fits the name. You can choose one yourself under Picture.") }
        return found.count
    }

    // MARK: Colours over several icons

    /// From left to right in the Dock, and then in the order of the list.
    var inOrder: [Target] {
        func places(_ paths: [String]) -> [String: Int] { Dictionary(zip(paths, 0...), uniquingKeysWith: min) }
        let inDock = places(dock), inList = places(shown.map(\.path))
        func place(_ target: Target) -> (Int, Int) { (inDock[target.path] ?? Int.max, inList[target.path] ?? Int.max) }
        return changeable.sorted { place($0) < place($1) }
    }

    func spread(_ kind: Spread.Kind) {
        let targets = inOrder
        replace(targets.enumerated().map { ($1, Spread.tint(design(for: $1), Spread.colour(kind, $0, of: targets.count))) }, group: "spread")
    }

    // MARK: Layers

    func add(layer: Layer) {
        guard current.layers.count < Layer.most else { return }
        change { if $0.layers.count < Layer.most { $0.layers.append(layer) } }
        self.layer = current.layers.count - 1
    }
    func removeLayer(_ index: Int) {
        layer = nil
        change { if $0.layers.indices.contains(index) { $0.layers.remove(at: index) } }
    }
    func copyLayer(_ index: Int) {
        guard current.layers.indices.contains(index) else { return }
        var new = current.layers[index]
        (new.x, new.y) = (min(new.x + 0.06, Design.moveRange.upperBound), max(new.y - 0.06, Design.moveRange.lowerBound))
        add(layer: new)
    }
    /// One place to the front (1) or to the back (-1). Nil is the picture of the icon itself.
    func moveLayer(_ item: Int?, _ step: Int) {
        var first = current
        let place = first.move(item, step)
        guard first != current else { return }
        change { $0.move(item, step) }
        layer = place
    }
    /// The picture of the icon goes; the layers stay.
    func removePicture() {
        layer = nil
        change { $0.choose(content: .none) }
    }
    /// An empty icon gets it as its picture, otherwise it comes on top.
    func add(_ kind: Layer.Kind) {
        guard current.content == .none else { return add(layer: Layer { $0.kind = kind }) }
        layer = nil
        change { $0.choose(content: kind == .symbol ? .symbol : .text) }
    }
    func addImage() { if current.content == .none { layer = nil; askImage() } else { askLayerImage() } }
    func cover(with index: Int) {
        change { $0.cover(with: index) }
        layer = nil
    }
    /// One of your images, for what is open now.
    func pick(image name: String) {
        guard let index = openLayer, current.layers.indices.contains(index) else { return choose(image: name) }
        change { if $0.layers.indices.contains(index) { ($0.layers[index].kind, $0.layers[index].image) = (.image, name) } }
    }
    func askLayerImage(_ index: Int? = nil) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = Images.types
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let chosen = selection
        reading({ Images.add(url) }) { [self] image in
            guard let image else { library.message = L("“%@” is not an image that Ikooniko can read.", url.lastPathComponent); return }
            library.addImage(image.name)
            // Something else was chosen meanwhile: the picture is kept, but it does not go on the wrong icon.
            guard selection == chosen else { return }
            if let index { change { if $0.layers.indices.contains(index), $0.layers[index].kind == .image { $0.layers[index].image = image.name } } } else { add(layer: Layer { $0.kind = .image; $0.image = image.name; $0.size = 0.45 }) }
        }
    }
}
