import AppKit

/// “Another icon in Ikooniko…” in Dockiko: shows the window with that app chosen. It never changes an icon.
/// Any program can send this message, so it only holds a bundle ID, and Ikooniko looks up the app itself.
/// For a group in its Dock there is a message of its own, see DockGroups.swift.
/// Other apps know that this version can do it from `feature` in Nuviko Link; see Nuviko/docs/KOPPELING.md.
final class OpenLink: NSObject {
    static let feature = "open-app"
    static let message = Notification.Name("io.github.catelixs.ikooniko.open-app")
    /// At most one a second.
    static let pause = 1.0

    private let isValid: (String) -> Bool
    private let act: (String) -> Void
    private var last = Date.distantPast

    /// Listens from now on. `name` is another one in the tests, so they never talk to the real Ikooniko.
    init(_ name: Notification.Name = message, isValid: @escaping (String) -> Bool = OpenLink.isID, act: @escaping (String) -> Void) {
        (self.isValid, self.act) = (isValid, act)
        super.init()
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(heard(_:)), name: name, object: nil, suspensionBehavior: .deliverImmediately)
    }
    deinit { DistributedNotificationCenter.default().removeObserver(self) }

    @objc private func heard(_ note: Notification) {
        guard let id = note.object as? String, isValid(id) else { return }
        DispatchQueue.main.async { self.take(id) }
    }

    private func take(_ id: String) {
        guard Date().timeIntervalSince(last) > Self.pause else { return }
        last = Date()
        act(id)
    }

    /// Letters, digits, dots, dashes and, although Apple does not want them, underscores: they do exist.
    static func isID(_ id: String) -> Bool {
        (3...155).contains(id.utf8.count) && id.contains(".") && id.utf8.allSatisfy {
            (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 45 || $0 == 46 || $0 == 95
        }
    }

    /// The app with this ID, when it is in a normal place: not in the Trash, on its way in a temporary folder, or inside another app.
    static func app(_ id: String, find: (String) -> URL? = { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }) -> URL? {
        guard isID(id), let url = find(id)?.resolvingSymlinksInPath(), FileManager.default.fileExists(atPath: url.path) else { return nil }
        let path = url.path
        return path.hasPrefix("/System/") || Moved.isHome(ofApp: path) && !path.contains(".app/") ? url : nil
    }
}

extension Studio {
    /// Chooses an app that another app of the family asked for. Just started, the list of apps is not there yet: then a moment later.
    func show(app url: URL) {
        if apps.isEmpty { whenListed = { [weak self] in self?.drop([url]) } } else { drop([url]) }
    }
}
