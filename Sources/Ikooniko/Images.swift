import AppKit
import CryptoKit
import UniformTypeIdentifiers

/// Pictures people brought in, each stored once as a PNG of at most 1024 pixels.
enum Images {
    static var folder: URL { AppInfo.support.appendingPathComponent("Images", isDirectory: true) }
    static let types: [UTType] = [.png, .jpeg, .heic, .tiff, .gif, .webP, .bmp, .icns, .svg, .pdf, .image]
    private static let cache: NSCache<NSString, CGImage> = { let cache = NSCache<NSString, CGImage>(); cache.totalCostLimit = 60_000_000; return cache }()
    private static let thumbs = NSCache<NSString, NSImage>()

    static func forget() { cache.removeAllObjects(); thumbs.removeAllObjects() }

    static func small(_ file: URL, _ pixels: Int) -> CGImage? {
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: pixels]
        return CGImageSourceCreateWithURL(file as CFURL, nil).flatMap { CGImageSourceCreateThumbnailAtIndex($0, 0, options as CFDictionary) }
    }

    /// For lists.
    static func thumb(_ name: String) -> NSImage? {
        if let known = thumbs.object(forKey: name as NSString) { return known }
        guard let image = url(name).flatMap({ small($0, 112) }) else { return nil }
        let thumb = NSImage(cgImage: image, size: .zero)
        thumbs.setObject(thumb, forKey: name as NSString)
        return thumb
    }

    static func isName(_ name: String) -> Bool { name.range(of: "^[0-9a-f]{40}\\.png$", options: .regularExpression) != nil }
    static func url(_ name: String) -> URL? { isName(name) ? folder.appendingPathComponent(name) : nil }

    static func load(_ name: String) -> CGImage? {
        if let known = cache.object(forKey: name as NSString) { return known }
        guard let url = url(name), let source = CGImageSourceCreateWithURL(url as CFURL, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        cache.setObject(image, forKey: name as NSString, cost: image.width * image.height * 4)
        return image
    }

    /// Drawings have no pixels of their own, and an icon file holds many sizes: AppKit picks the best.
    static func isDrawing(_ file: URL) -> Bool { UTType(filenameExtension: file.pathExtension).map { type in [.svg, .pdf, .icns].contains { type.conforms(to: $0) } } ?? false }

    static func add(_ file: URL) -> (name: String, isCutOut: Bool)? {
        if isDrawing(file) { return Drawing.image(file).flatMap(store) }
        guard let size = (try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize, size < largest else { return nil }
        return (try? Data(contentsOf: file, options: .mappedIfSafe)).flatMap(add)
    }

    /// A photo of the best cameras fits; what is larger only makes the window stand still.
    private static let largest = 300_000_000, mostPixels = 250_000_000

    static func add(_ data: Data) -> (name: String, isCutOut: Bool)? {
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 1024]
        guard data.count < largest, let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let about = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        guard let width = about?[kCGImagePropertyPixelWidth] as? Int, let height = about?[kCGImagePropertyPixelHeight] as? Int, width > 0, height > 0, width <= mostPixels / height, let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return store(image)
    }

    private static func store(_ image: CGImage) -> (name: String, isCutOut: Bool)? {
        guard let trimmed = trim(image), let data = Bitmap.png(trimmed.image) else { return nil }
        let name = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined().prefix(40) + ".png"
        let file = folder.appendingPathComponent(String(name))
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if !FileManager.default.fileExists(atPath: file.path) { try data.write(to: file, options: .atomic) } else {
                // Recent again, so it is not cleaned up just now.
                try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: file.path)
            }
        } catch { return nil }
        return (String(name), trimmed.isCutOut)
    }

    static func isCutOut(_ image: CGImage) -> Bool {
        guard let small = Bitmap.context(32, 32) else { return false }
        small.draw(image, in: CGRect(x: 0, y: 0, width: 32, height: 32))
        guard let data = small.data?.bindMemory(to: UInt8.self, capacity: 4096) else { return false }
        return (0..<1024).filter { data[$0 * 4 + 3] < 128 }.count > 10
    }

    /// Cuts off empty edges, so a picture with a margin becomes as large as one without. Nil when there is nothing to see.
    private static func trim(_ image: CGImage) -> (image: CGImage, isCutOut: Bool)? {
        let width = image.width, height = image.height
        guard let context = Bitmap.context(width, height) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let data = context.data?.bindMemory(to: UInt8.self, capacity: width * height * 4), let clean = context.makeImage() else { return nil }
        var (left, right, top, bottom) = (width, -1, height, -1), clear = 0
        for y in 0..<height {
            for x in 0..<width {
                let alpha = data[(y * width + x) * 4 + 3]
                if alpha < 128 { clear += 1 }
                // Soft shadows do not count.
                if alpha > 100 { left = min(left, x); right = max(right, x); top = min(top, y); bottom = max(bottom, y) }
            }
        }
        guard right >= left, bottom >= top else { return nil }
        let isCutOut = Double(clear) > Double(width * height) * 0.01
        guard isCutOut, let part = clean.cropping(to: CGRect(x: left, y: top, width: right - left + 1, height: bottom - top + 1)) else { return (clean, isCutOut) }
        return (part, true)
    }

    /// Removes pictures nothing uses any more. Recent ones stay: they may still be on their way to an icon.
    static func prune(keeping used: Set<String>) {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        for file in files where isName(file.lastPathComponent) && !used.contains(file.lastPathComponent) {
            let date = (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? Date()
            if Date().timeIntervalSince(date) > 86_400 { try? FileManager.default.removeItem(at: file) }
        }
    }
}
