import AppKit

/// AppKit does not quit while a sheet is open, but macOS has to be able to when it just gave Ikooniko permission.
final class IkoonikoApplication: NSApplication {
    override func terminate(_ sender: Any?) {
        for window in windows { if let sheet = window.attachedSheet { window.endSheet(sheet); sheet.orderOut(nil) } }
        super.terminate(sender)
    }
}

if CommandLine.arguments.dropFirst().first == Drawing.flag { Drawing.work() }

let app = IkoonikoApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
