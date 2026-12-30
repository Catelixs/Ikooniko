import AppKit
import UniformTypeIdentifiers
import UserNotifications

/// Everything of Ikooniko in one file, for another Mac or to be safe: settings, the library, themes and which icon goes where.
/// A zip like a theme, and just as little trusted when it is read.
struct Backup: Codable {
    static let type = "ikobackup", manifest = "backup.json", format = 1

    struct Icon: Codable {
        /// With "~" for the home folder, so it also fits another account.
        var path: String
        var bundleID: String?
        var isFolder = false
        var design: Design

        init(path: String, bundleID: String?, isFolder: Bool, design: Design) { (self.path, self.bundleID, self.isFolder, self.design) = (path, bundleID, isFolder, design) }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            path = try c.decode(String.self, forKey: .path).cut(1024); design = try c.decode(Design.self, forKey: .design)
            bundleID = c.value(.bundleID, String?.none)?.cut(255); isFolder = c.value(.isFolder, false)
        }
    }

    var format = Backup.format
    var settings = Preferences()
    var icons: [Icon] = []
    var folders: [String] = []
    var apps: [String] = []
    var colours: [String] = []
    var images: [String] = []
    var styles: [SavedStyle] = []
    var packs: [Pack] = []

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        format = try c.decode(Int.self, forKey: .format)
        settings = c.value(.settings, settings)
        icons = c.list(.icons, Icon.self, most: 5000)
        folders = c.list(.folders, String.self, most: 5000); apps = c.list(.apps, String.self, most: 5000); images = c.list(.images, String.self, most: 60)
        colours = c.value(.colours, colours).filter { $0.range(of: "^#[0-9A-F]{6}$", options: .regularExpression) != nil }
        styles = c.list(.styles, SavedStyle.self, most: 5000)
        packs = c.list(.packs, Pack.self, most: 500)
    }

    static func short(_ path: String) -> String { (path as NSString).abbreviatingWithTildeInPath }
    static func long(_ path: String) -> String { ((path as NSString).expandingTildeInPath as NSString).standardizingPath }

    static func write(to file: URL) throws {
        let library = Library.shared
        try PackFile.zip(to: file) { content in
            // One missing picture must not stop the whole backup.
            func place(_ design: Design) -> Design? { try? PackFile.place(design, content) }
            var backup = Backup()
            backup.settings = AppSettings.shared.values
            backup.icons = library.applied.sorted { $0.key < $1.key }.compactMap { path, item in place(item.design).map { Icon(path: short(path), bundleID: item.bundleID, isFolder: item.isFolder, design: $0) } }
            (backup.folders, backup.apps, backup.colours) = (library.folders.map(short), library.apps.map(short), library.colours)
            backup.images = library.images.compactMap { try? PackFile.place(image: $0, content) }
            backup.styles = library.styles.compactMap { style in place(style.design).map { var new = style; new.design = $0; return new } }
            backup.packs = library.packs.compactMap { pack in try? PackFile.mapped(pack) { try PackFile.place($0, content) } }
            try JSONEncoder.tidy.encode(backup).write(to: content.appendingPathComponent(manifest))
        }
    }

    static func read(_ file: URL) throws -> Backup {
        try PackFile.unzip(file, with: manifest) { root in
            let budget = Budget()
            guard let json = PackFile.inside(manifest, root), PackFile.weigh(json) < PackFile.largestText, let data = try? Data(contentsOf: json), var backup = try? budget.decoder.decode(Backup.self, from: data) else { throw Problem.unreadable }
            guard !budget.isOver else { throw PackFile.Problem.tooLarge }
            guard backup.format <= format else { throw PackFile.Problem.newer }
            let pictures = PackFile.Pictures(root)
            backup.icons = backup.icons.compactMap { icon in PackFile.bring(icon.design, pictures).map { var new = icon; new.design = $0; new.path = long(icon.path); return new } }
            backup.styles = backup.styles.compactMap { style in PackFile.bring(style.design, pictures).map { var new = style; new.design = $0; return new } }
            backup.images = backup.images.compactMap(pictures.mine)
            backup.packs = backup.packs.compactMap { pack in try? PackFile.mapped(pack) { guard let mine = PackFile.bring($0, pictures) else { throw Problem.unreadable }; return mine } }
            guard !pictures.isLate else { throw PackFile.Problem.tooLarge }
            // A pack from the internet keeps its name, so it stays the same one; other names that belong to Ikooniko are not for a file.
            for index in backup.packs.indices where PackFile.isOurs(backup.packs[index].id) && !OnlinePacks.isKnown(backup.packs[index].id) { backup.packs[index].id = UUID().uuidString }
            func here(_ paths: [String], _ isRight: (String) -> Bool) -> [String] {
                paths.map(long).filter { path in
                    var isFolder: ObjCBool = false
                    return FileManager.default.fileExists(atPath: path, isDirectory: &isFolder) && isFolder.boolValue && isRight(path) && !path.lowercased().hasPrefix("/system/")
                }
            }
            backup.folders = here(backup.folders) { !$0.hasSuffix(".app") }
            backup.apps = here(backup.apps) { $0.hasSuffix(".app") }
            return backup
        }
    }

    enum Problem: LocalizedError {
        case unreadable
        var errorDescription: String? { L("This is not a backup that Ikooniko can read.") }
    }
}

extension Studio {
    func askBackup() {
        let panel = NSSavePanel()
        if let type = UTType(filenameExtension: Backup.type) { panel.allowedContentTypes = [type] }
        let date = DateFormatter()
        date.locale = Locale(identifier: "en_US_POSIX")
        date.dateFormat = "yyyy-MM-dd"
        panel.nameFieldStringValue = "Ikooniko \(date.string(from: Date())).\(Backup.type)"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try Backup.write(to: url)
            Library.shared.message = L("The backup is saved.")
        } catch { Library.shared.message = error.localizedDescription }
    }

    func askReadBackup() {
        let panel = NSOpenPanel()
        if let type = UTType(filenameExtension: Backup.type) { panel.allowedContentTypes = [type] }
        panel.message = L("Choose a backup of Ikooniko")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        reading({ try Backup.read(url) }) { [self] in
            let count = read($0)
            library.message = count == 0 ? L("The backup was put back.") : L("The backup was put back. Look at your icons and click Apply: %d", count)
        }
    }

    /// Nothing on the Mac changes yet: the icons become changes that wait for Apply. Returns how many.
    @discardableResult func read(_ backup: Backup) -> Int {
        Library.shared.merge(folders: backup.folders, apps: backup.apps, colours: backup.colours, images: backup.images, styles: backup.styles, packs: backup.packs)
        AppSettings.shared.change { now in
            var new = backup.settings
            // About this Mac, not about taste. Notifications need the permission of macOS here first.
            (new.knowsBasics, new.notifies, new.developerMode, new.explainsPassword, new.screen) = (now.knowsBasics, now.notifies, now.developerMode, now.explainsPassword, now.screen)
            now = new
        }
        return draft(backup.icons)
    }
}

/// Messages of macOS, only when someone turned them on.
enum Notices {
    /// Outside an app bundle, such as in tests, asking for this would stop the program.
    private static var center: UNUserNotificationCenter? { AppInfo.isTest || Bundle.main.bundleURL.pathExtension != "app" ? nil : .current() }

    /// Returns whether macOS allows it.
    @MainActor static func ask() async -> Bool { (try? await center?.requestAuthorization(options: [.alert])) ?? false }

    static func openSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") { NSWorkspace.shared.open(url) }
    }

    static func show(back: Int, waiting: Int) {
        guard AppSettings.shared.values.notifies, back + waiting > 0 else { return }
        let content = UNMutableNotificationContent()
        content.title = waiting > 0 ? L("Some icons need you") : L("Your icons are back")
        content.body = waiting > 0 ? L("Open Ikooniko to put them back: %d", waiting) : L("Put back after an update: %d", back)
        center?.add(UNNotificationRequest(identifier: "icons", content: content, trigger: nil))
    }
}
