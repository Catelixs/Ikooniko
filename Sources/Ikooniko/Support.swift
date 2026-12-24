import AppKit
import CoreImage
import SwiftUI
import UniformTypeIdentifiers

/// The Command Line Tools miss the macro behind `@State`; this name avoids it.
typealias Local<Value> = SwiftUI.State<Value>

enum AppInfo {
    static let name = "Ikooniko"
    static let bundleID = "io.github.catelixs.ikooniko"
    static let repository = "catelixs/Ikooniko"
    /// Without a page on GitHub its links would go nowhere.
    static let isOnGitHub = true
    static var releasesPage: URL { URL(string: "https://github.com/\(repository)/releases/latest")! }
    /// True when it runs from the disk image, or from the hidden place macOS uses for downloads that were not moved yet.
    static var isRunningFromDownload: Bool { let path = Bundle.main.bundlePath; return path.hasPrefix("/Volumes/") || path.contains("/AppTranslocation/") }
    static var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0" }
    #if DEBUG
    static var isTest: Bool { ProcessInfo.processInfo.environment["IKOONIKO_HOME"] != nil || ProcessInfo.processInfo.processName.contains("xctest") || NSClassFromString("XCTestCase") != nil }
    #else
    static let isTest = false
    #endif

    private static let started = fileNumber
    private static var fileNumber: UInt64? { (try? FileManager.default.attributesOfItem(atPath: Bundle.main.executablePath ?? ""))?[.systemFileNumber] as? UInt64 }
    static func rememberStart() { _ = started }
    /// The app was replaced or thrown away while it runs. macOS then no longer knows who is asking, and refuses everything.
    static var wasReplaced: Bool { started != fileNumber }

    /// Tests set IKOONIKO_HOME, so they never touch the user's own icons. Only in debug builds.
    static let support: URL = {
        #if DEBUG
        if let test = ProcessInfo.processInfo.environment["IKOONIKO_HOME"] { return URL(fileURLWithPath: test, isDirectory: true) }
        // A test that forgot its own folder stops here, before it reads someone's real icons.
        precondition(!ProcessInfo.processInfo.processName.contains("testing-helper") && !isTest, "Set IKOONIKO_HOME first")
        #endif
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Ikooniko", isDirectory: true)
    }()
}

extension KeyedDecodingContainer {
    /// A missing or damaged value becomes the usual one, so old and hand-written files keep working.
    func value<T: Decodable>(_ key: Key, _ fallback: T) -> T {
        ((try? decodeIfPresent(T.self, forKey: key)) ?? nil) ?? fallback
    }
}

extension KeyedDecodingContainer {
    /// The first of a list; the rest is not even read, because a file can have millions.
    func list<T: Decodable>(_ key: Key, _ type: T.Type, most: Int) -> [T] {
        guard var items = try? nestedUnkeyedContainer(forKey: key) else { return [] }
        var found: [T] = []
        while !items.isAtEnd, found.count < most, items.currentIndex < most * 4 { guard let item = try? items.decode(Lenient<T>.self) else { break }; if let value = item.value { found.append(value) } }
        return found
    }
}

extension String {
    /// So many letters at most. One letter can have a million accents on it, so those are counted too.
    func cut(_ most: Int) -> String { String(String(String.UnicodeScalarView(unicodeScalars.prefix(most * 16))).prefix(most)) }
}

/// One item of a list. When it cannot be read, the others still can.
struct Lenient<Value: Decodable>: Decodable {
    let value: Value?
    init(from decoder: Decoder) { value = (decoder.userInfo[Budget.key] as? Budget)?.isSpent() == true ? nil : try? Value(from: decoder) }
}

/// How many items a file of someone else may have in all its lists together: five hundred themes of three thousand icons are too many.
final class Budget {
    static let key = CodingUserInfoKey(rawValue: "budget")!
    private var left = 100_000
    var isOver: Bool { left < 0 }

    func isSpent() -> Bool { if left >= 0 { left -= 1 }; return isOver }
    var decoder: JSONDecoder { let decoder = JSONDecoder(); decoder.userInfo[Self.key] = self; return decoder }
}

/// Fetches a file, but not one without an end: it stops when there is more than expected, or when it takes too long.
enum Download {
    enum Problem: Error { case refused }
    private final class Watch: NSObject, URLSessionTaskDelegate {
        nonisolated(unsafe) var task: URLSessionTask?
        func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) { self.task = task }
    }

    @MainActor static func file(_ request: URLRequest, most: Int64, seconds: Double = 3600, _ progress: @escaping (Int64) -> Void = { _ in }) async throws -> URL {
        let watch = Watch(), end = Date().addingTimeInterval(seconds)
        let timer = Timer(timeInterval: 0.2, repeats: true) { _ in
            guard let task = watch.task else { return }
            progress(task.countOfBytesReceived)
            if task.countOfBytesReceived > most || Date() > end { task.cancel() }
        }
        RunLoop.main.add(timer, forMode: .common)
        defer { timer.invalidate() }
        let (file, response) = try await URLSession.shared.download(for: request, delegate: watch)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw Problem.refused }
        return file
    }
}

extension NSColor {
    convenience init(hex: String) {
        var digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        if digits.count == 6 { digits += "FF" }
        let value = digits.count == 8 ? UInt32(digits, radix: 16) ?? 0x808080FF : 0x808080FF
        func part(_ shift: UInt32) -> CGFloat { CGFloat((value >> shift) & 0xFF) / 255 }
        self.init(srgbRed: part(24), green: part(16), blue: part(8), alpha: part(0))
    }

    /// "#RRGGBB"
    var hex: String {
        let c = usingColorSpace(.sRGB) ?? .black
        func byte(_ v: CGFloat) -> Int { Int((min(max(v, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", byte(c.redComponent), byte(c.greenComponent), byte(c.blueComponent))
    }

    var luminance: Double {
        let c = usingColorSpace(.sRGB) ?? .black
        return 0.2126 * c.redComponent + 0.7152 * c.greenComponent + 0.0722 * c.blueComponent
    }
}

extension Color {
    init(hex: String) { self.init(nsColor: NSColor(hex: hex)) }
}

enum Bitmap {
    static let ci = CIContext()

    static func context(_ width: Int, _ height: Int) -> CGContext? {
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        context?.interpolationQuality = .high
        return context
    }

    /// Draws with AppKit, for text, symbols and icons.
    static func draw(_ width: Int, _ height: Int, _ body: (NSRect) -> Void) -> CGImage? {
        guard let context = context(width, height) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        NSGraphicsContext.current?.imageInterpolation = .high
        body(NSRect(x: 0, y: 0, width: width, height: height))
        NSGraphicsContext.restoreGraphicsState()
        return context.makeImage()
    }

    /// A picture, or an icon file with every size that macOS uses.
    static func file(_ type: UTType, _ draw: (Int) -> CGImage?) -> Data? {
        guard type == .icns else { return draw(1024).flatMap(png) }
        // The tool of macOS makes them, with the sharp version of every size.
        let work = FileManager.default.temporaryDirectory.appendingPathComponent("Ikooniko-Icon-\(UUID().uuidString)", isDirectory: true), set = work.appendingPathComponent("icon.iconset", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: work) }
        guard (try? FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)) != nil else { return nil }
        for side in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                guard let data = draw(side * scale).flatMap(png), (try? data.write(to: set.appendingPathComponent("icon_\(side)x\(side)\(scale == 2 ? "@2x" : "").png"))) != nil else { return nil }
            }
        }
        let file = work.appendingPathComponent("icon.icns"), process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
        process.arguments = ["-c", "icns", set.path, "-o", file.path]
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return nil }
        process.waitUntilExit()
        return process.terminationStatus == 0 ? try? Data(contentsOf: file) : nil
    }

    static func png(_ image: CGImage) -> Data? { NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) }
}

/// The colours of the wallpaper, for the look of the window.
struct WallpaperMood {
    let picture: CGImage
    let colour: NSColor?

    init?(_ image: CGImage) {
        let width = 96, height = 60
        guard let small = Bitmap.context(width, height) else { return nil }
        small.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let tiny = small.makeImage() else { return nil }
        let input = CIImage(cgImage: tiny)
        let soft = input.clampedToExtent().applyingGaussianBlur(sigma: 5).applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.5]).cropped(to: input.extent)
        picture = Bitmap.ci.createCGImage(soft, from: input.extent) ?? tiny
        // The most colourful pixels decide; a grey picture has no colour.
        var best: (NSColor, CGFloat)?
        for x in stride(from: 0, to: width, by: 4) {
            for y in stride(from: 0, to: height, by: 4) {
                guard let data = small.data?.bindMemory(to: UInt8.self, capacity: width * height * 4) else { continue }
                let i = (y * width + x) * 4
                let c = NSColor(srgbRed: CGFloat(data[i]) / 255, green: CGFloat(data[i + 1]) / 255, blue: CGFloat(data[i + 2]) / 255, alpha: 1)
                let score = c.saturationComponent * c.brightnessComponent
                if score > (best?.1 ?? 0.2) { best = (c, score) }
            }
        }
        colour = best.map { NSColor(hue: $0.0.hueComponent, saturation: min(max($0.0.saturationComponent, 0.55), 0.82), brightness: max($0.0.brightnessComponent, 0.88), alpha: 1) }
    }
}
