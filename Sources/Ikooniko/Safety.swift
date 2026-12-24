import AppKit

/// Files of Ikooniko itself that must survive a crash or a full disk: next to each one is a copy of the last start that went well.
enum Kept {
    /// Something was damaged or gone, and the copy took its place.
    nonisolated(unsafe) static var isRepaired = false

    static func previous(_ file: URL) -> URL { file.deletingLastPathComponent().appendingPathComponent(file.deletingPathExtension().lastPathComponent + "-previous.json") }

    /// Nil when there is nothing that can be read. `wasDamaged` also when the copy could be used.
    static func read<Value: Decodable>(_ type: Value.Type, _ file: URL) -> (value: Value?, wasDamaged: Bool) {
        let older = previous(file), files = FileManager.default
        func decode(_ place: URL) throws -> Value { try JSONDecoder().decode(Value.self, from: Data(contentsOf: place)) }
        guard files.fileExists(atPath: file.path) || files.fileExists(atPath: older.path) else { return (nil, false) }
        do {
            let value = try decode(file)
            try? Data(contentsOf: file).write(to: older, options: .atomic)
            return (value, false)
        } catch {
            NSLog("%@ could not be read: %@", file.lastPathComponent, "\(error)")
            let name = file.deletingPathExtension().lastPathComponent + "-damaged-"
            try? files.copyItem(at: file, to: file.deletingLastPathComponent().appendingPathComponent(name + "\(Int(Date().timeIntervalSince1970)).json"))
            // The last few are enough.
            let old = ((try? files.contentsOfDirectory(atPath: file.deletingLastPathComponent().path)) ?? []).filter { $0.hasPrefix(name) }.sorted().dropLast(5)
            for file in old.map({ older.deletingLastPathComponent().appendingPathComponent($0) }) { try? files.removeItem(at: file) }
            let value = try? decode(older)
            if value != nil {
                isRepaired = true
                // In its place, so the next start is an ordinary one.
                try? Data(contentsOf: older).write(to: file, options: .atomic)
            }
            return (value, true)
        }
    }
}

/// Folders for work in between that a crash or a power cut left behind.
enum Leftovers {
    static func clean(_ place: URL = FileManager.default.temporaryDirectory, olderThan seconds: Double = 3600) {
        let files = FileManager.default
        for url in (try? files.contentsOfDirectory(at: place, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [] where url.lastPathComponent.hasPrefix("Ikooniko-") {
            guard let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate, Date().timeIntervalSince(date) > seconds else { continue }
            // An update that stopped halfway can still have its disk image open.
            let disk = url.appendingPathComponent("disk")
            if files.fileExists(atPath: disk.path) {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
                process.arguments = ["detach", disk.path, "-force", "-quiet"]
                (process.standardOutput, process.standardError) = (FileHandle.nullDevice, FileHandle.nullDevice)
                if (try? process.run()) != nil { process.waitUntilExit() }
            }
            try? files.removeItem(at: url)
        }
    }
}

/// Draws an SVG, PDF or icon file of someone else. Two kilobytes can ask for a billion shapes, and drawing cannot be stopped halfway.
/// So a second Ikooniko does it, without a window: when that takes too long or crashes, only the picture is refused.
enum Drawing {
    static let flag = "--draw"
    private static let largest = 50_000_000, seconds = 6, largestMemory = 1_500_000_000

    static func image(_ file: URL) -> CGImage? {
        guard let size = (try? file.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])), size.isRegularFile == true, (1..<largest).contains(size.fileSize ?? 0), let input = try? FileHandle(forReadingFrom: file) else { return nil }
        let process = Process(), output = Pipe()
        process.executableURL = program
        process.arguments = [flag]
        // Only the file itself goes in and only a picture comes out: the other one never gets a path.
        (process.standardInput, process.standardOutput, process.standardError) = (input, output, FileHandle.nullDevice)
        guard (try? process.run()) != nil else { return nil }
        // It stops by itself; this is for when it does not work but waits.
        let stop = DispatchWorkItem { if process.isRunning { kill(process.processIdentifier, SIGKILL) } }
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + Double(seconds * 2), execute: stop)
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        stop.cancel()
        guard process.terminationStatus == 0, let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    private static var program: URL? {
        #if DEBUG
        // The tests run in a program of Swift itself; Ikooniko is next to them.
        if Bundle.main.executableURL?.lastPathComponent != AppInfo.name { return Bundle(for: Updates.self).bundleURL.deletingLastPathComponent().appendingPathComponent(AppInfo.name) }
        #endif
        return Bundle.main.executableURL
    }

    private static func memory() -> UInt64 {
        var info = task_vm_info_data_t(), count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) } }
        return result == KERN_SUCCESS ? info.phys_footprint : 0
    }

    /// The second Ikooniko: a drawing comes in, a picture of at most 1024 pixels goes out.
    static func work() -> Never {
        // Also when the first one is gone: macOS ends it after this much work.
        var most = rlimit(rlim_cur: rlim_t(seconds), rlim_max: rlim_t(seconds))
        setrlimit(RLIMIT_CPU, &most)
        // A picture in a drawing can be very much larger than the drawing itself.
        Thread.detachNewThread { while true { if memory() > largestMemory { exit(1) }; usleep(10_000) } }
        guard let data = try? FileHandle.standardInput.readToEnd(), let image = NSImage(data: data), image.size.width > 0, image.size.height > 0 else { exit(1) }
        let scale = 1024 / max(image.size.width, image.size.height)
        guard let drawn = Bitmap.draw(max(1, Int(image.size.width * scale)), max(1, Int(image.size.height * scale)), { image.draw(in: $0) }), let picture = Bitmap.png(drawn),
              (try? FileHandle.standardOutput.write(contentsOf: picture)) != nil else { exit(1) }
        exit(0)
    }
}
