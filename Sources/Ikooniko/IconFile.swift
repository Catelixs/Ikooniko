import AppKit
import CryptoKit

/// Changes the icon of an app or folder the way Finder does it (Get Info, paste an icon): a hidden file called
/// "Icon" with a return behind it, and one bit in the Finder information. The app itself is not touched,
/// so its signature stays valid and everything can be put back.
enum IconFile {
    static let name = "Icon\r"
    static let attribute = "com.apple.FinderInfo"
    static var backups: URL { AppInfo.support.appendingPathComponent("Backups", isDirectory: true) }

    enum Problem: LocalizedError, Equatable {
        case notAllowed(String), cancelled, failed([String])
        var errorDescription: String? {
            switch self {
            case .notAllowed(let name): return L("macOS did not let Ikooniko change %@.", name)
            case .cancelled: return L("Nothing was changed: the password was not given.")
            case .failed(let names): return L("This did not work for: %@", names.joined(separator: ", "))
            }
        }
    }

    static func key(_ path: String) -> String { SHA256.hash(data: Data(path.utf8)).prefix(16).map { String(format: "%02x", $0) }.joined() }

    // MARK: Looking

    static func information(_ path: String) -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: 32)
        let length = getxattr(path, attribute, &bytes, 32, 0, 0)
        return length == 32 ? bytes : [UInt8](repeating: 0, count: 32)
    }

    static func isSet(_ path: String) -> Bool { information(path)[8] & 0x04 != 0 }

    /// Belongs to someone else, such as an app from the App Store: then macOS wants a password.
    /// Looks at the owner, not at whether writing works: without permission in System Settings macOS calls your own
    /// apps "not writable" too, and a password does not help against that.
    static func needsPassword(_ path: String) -> Bool {
        var info = stat()
        guard stat(path, &info) == 0 else { return false }
        if info.st_uid == geteuid() || info.st_mode & S_IWOTH != 0 { return false }
        // Many apps belong to the group of administrators, but often only the owner may write.
        return info.st_mode & S_IWGRP == 0 || !groups.contains(info.st_gid)
    }

    private static let groups: Set<gid_t> = {
        var list = [gid_t](repeating: 0, count: 256)
        let count = getgroups(256, &list)
        return Set(list.prefix(Int(max(0, count))) + [getegid()])
    }()

    /// iCloud puts a rule on Desktop and Documents when it keeps them in sync: nobody may change their Finder information,
    /// and without that a folder cannot have an icon. Your own rule, so it is respected.
    static func isLocked(_ path: String) -> Bool {
        guard let list = acl_get_file(path, ACL_TYPE_EXTENDED) else { return false }
        defer { acl_free(UnsafeMutableRawPointer(list)) }
        var entry: acl_entry_t?, next = ACL_FIRST_ENTRY.rawValue
        while acl_get_entry(list, Int32(next), &entry) == 0, let rule = entry {
            next = ACL_NEXT_ENTRY.rawValue
            var tag = ACL_UNDEFINED_TAG, rights: acl_permset_t?
            guard acl_get_tag_type(rule, &tag) == 0, tag == ACL_EXTENDED_DENY, acl_get_permset(rule, &rights) == 0, let rights else { continue }
            if acl_get_perm_np(rights, ACL_WRITE_EXTATTRIBUTES) == 1 { return true }
        }
        return false
    }

    /// Your own app, but macOS stops the change: Ikooniko has no permission in System Settings yet.
    static func isBlocked(_ path: String) -> Bool { !needsPassword(path) && FileManager.default.fileExists(atPath: path) && access(path, W_OK) != 0 }

    /// Whether macOS now stops Ikooniko from changing apps, seen from the apps that are yours.
    static var lacksPermission: Bool {
        guard !AppInfo.isTest else { return false }
        let apps = (try? FileManager.default.contentsOfDirectory(atPath: "/Applications")) ?? []
        return apps.contains { $0.hasSuffix(".app") && isBlocked("/Applications/" + $0) }
    }

    // MARK: Changing

    /// `images` from small to large.
    static func image(_ images: [CGImage]) -> NSImage {
        let icon = NSImage(size: NSSize(width: 512, height: 512))
        for image in images {
            let rep = NSBitmapImageRep(cgImage: image)
            // 1024 pixels is the sharp version of 512.
            rep.size = image.width == 1024 ? NSSize(width: 512, height: 512) : NSSize(width: image.width, height: image.height)
            icon.addRepresentation(rep)
        }
        return icon
    }

    static func set(_ image: NSImage, _ path: String) throws {
        let icon = URL(fileURLWithPath: path).appendingPathComponent(name).path, wasThere = FileManager.default.fileExists(atPath: icon)
        guard NSWorkspace.shared.setIcon(image, forFile: path, options: []), isSet(path) else {
            // macOS can stop halfway; do not leave half an icon behind.
            if !wasThere { unlink(icon) }
            throw Problem.notAllowed(title(path))
        }
        refresh(path)
    }

    /// Back to how it was: usually no icon of its own, sometimes one that someone gave it before.
    static func restore(_ path: String) throws {
        guard NSWorkspace.shared.setIcon(nil, forFile: path, options: []), !isSet(path) else { throw Problem.notAllowed(title(path)) }
        if let old = backup(path) {
            let icon = URL(fileURLWithPath: path).appendingPathComponent(name)
            // Left there when Ikooniko stopped in the middle of this.
            try? FileManager.default.removeItem(at: icon)
            try FileManager.default.copyItem(at: old, to: icon)
            var bytes = information(path)
            bytes[8] |= 0x04
            guard setxattr(path, attribute, bytes, 32, 0, 0) == 0 else { throw Problem.notAllowed(title(path)) }
        }
        refresh(path)
    }

    /// Someone may have given it an icon before Ikooniko did.
    static func keepBackup(_ path: String) throws {
        let place = backups.appendingPathComponent(key(path), isDirectory: true), icon = URL(fileURLWithPath: path).appendingPathComponent(name)
        try? FileManager.default.removeItem(at: place)
        guard isSet(path), FileManager.default.fileExists(atPath: icon.path) else { return }
        try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: icon, to: place.appendingPathComponent(name))
    }

    static func backup(_ path: String) -> URL? {
        let file = backups.appendingPathComponent(key(path), isDirectory: true).appendingPathComponent(name)
        return FileManager.default.fileExists(atPath: file.path) ? file : nil
    }

    /// The icon from before Ikooniko is on it again. The picture is in the second part of the file; the first part is always empty.
    static func isBack(_ path: String) -> Bool {
        func picture(_ file: URL) -> Data? { try? Data(contentsOf: file.appendingPathComponent("..namedfork/rsrc")) }
        guard isSet(path), let old = backup(path).flatMap(picture), !old.isEmpty else { return false }
        return picture(URL(fileURLWithPath: path).appendingPathComponent(name)) == old
    }

    static func dropBackup(_ path: String) { try? FileManager.default.removeItem(at: backups.appendingPathComponent(key(path), isDirectory: true)) }

    private static func title(_ path: String) -> String { FileManager.default.displayName(atPath: path) }

    /// Finder and the Dock look again when the date changes.
    private static func refresh(_ path: String) {
        utimes(path, nil)
        NSWorkspace.shared.noteFileSystemChanged(path)
    }

    /// Tells the other apps of the family, such as Dockiko, to look at the icons again. Every app can hear this, so never which ones.
    static let changed = Notification.Name("io.github.catelixs.ikooniko.icons")
    static func announce() {
        guard !AppInfo.isTest else { return }
        DistributedNotificationCenter.default().postNotificationName(changed, object: nil, userInfo: nil, deliverImmediately: true)
    }

    // MARK: With a password

    /// One thing to do as administrator. Without an icon it goes back to how it was.
    struct Job {
        let path: String
        let icon: NSImage?
    }

    /// The commands for all jobs together, with only tools of macOS itself. What fails is reported by its number.
    static func script(_ jobs: [Job], in work: URL) throws -> String {
        func quote(_ text: String) -> String { "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'" }
        let file = "$'/Icon\\r'"
        return try jobs.enumerated().map { index, job in
            var bytes = information(job.path), source: String?
            if let icon = job.icon {
                // Made on a folder of our own first, then copied.
                let place = work.appendingPathComponent("\(index)", isDirectory: true)
                try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
                guard NSWorkspace.shared.setIcon(icon, forFile: place.path, options: []) else { throw Problem.notAllowed(title(job.path)) }
                source = place.path
            } else { source = backup(job.path)?.deletingLastPathComponent().path }
            if source == nil { bytes[8] &= ~0x04 } else { bytes[8] |= 0x04 }
            let place = quote(job.path), hex = bytes.map { String(format: "%02x", $0) }.joined()
            // rm first: as administrator, cp would follow a link that someone put there in place of the icon file.
            let first = source.map { "/bin/rm -f \(place)\(file) && /bin/cp -f \(quote($0))\(file) \(place)\(file) && /usr/bin/chflags hidden \(place)\(file)" } ?? "/bin/rm -f \(place)\(file)"
            let second = bytes.contains { $0 != 0 } ? "/usr/bin/xattr -wx \(attribute) \(hex) \(place)" : "{ /usr/bin/xattr -d \(attribute) \(place) || /usr/bin/true; }"
            return "{ \(first) && \(second) && /usr/bin/touch \(place); } >/dev/null 2>&1 || echo failed:\(index)"
        }.joined(separator: "\n")
    }

    /// The numbers of the jobs that did not work.
    static func failures(_ output: String) -> Set<Int> {
        Set(output.split(whereSeparator: \.isNewline).filter { $0.hasPrefix("failed:") }.compactMap { Int($0.dropFirst(7)) })
    }

    /// macOS itself asks for the password, once for everything; Ikooniko never sees it.
    static func runAsAdministrator(_ jobs: [Job]) throws -> Set<Int> {
        let work = FileManager.default.temporaryDirectory.appendingPathComponent("Ikooniko-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: work) }
        func literal(_ text: String) -> String { "\"" + text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\"" }
        let prompt = L("Ikooniko wants to change the icons of apps that belong to the administrator.")
        var error: NSDictionary?
        let result = NSAppleScript(source: "do shell script \(literal(try script(jobs, in: work))) with prompt \(literal(prompt)) with administrator privileges")?.executeAndReturnError(&error)
        if let error {
            if error[NSAppleScript.errorNumber] as? Int == -128 { throw Problem.cancelled }
            NSLog("Icons could not be changed: %@", error)
            throw Problem.failed(jobs.map { title($0.path) })
        }
        for job in jobs { NSWorkspace.shared.noteFileSystemChanged(job.path) }
        return failures(result?.stringValue ?? "")
    }
}
