import AppKit
import SwiftUI

#if DEBUG
/// `Ikooniko --measure`: how much work everything costs, in milliseconds of processor time. Only drafts, nothing is changed on the Mac.
/// Only says something in a fast build: `swift build -c release --build-path <folder> -Xswiftc -DDEBUG`.
enum Measure {
    /// The main thread is what makes the window stand still; the rest may be busy next to it.
    private static func used() -> (main: Double, all: Double) {
        func time(_ clock: clockid_t) -> Double { Double(clock_gettime_nsec_np(clock)) / 1_000_000 }
        return (time(CLOCK_THREAD_CPUTIME_ID), time(CLOCK_PROCESS_CPUTIME_ID))
    }

    static func start() {
        guard AppInfo.isTest else { print("Set IKOONIKO_HOME first"); return NSApp.terminate(nil) }
        AppSettings.shared.change { $0.staysInMenuBar = true; $0.uiAppearance = .dark }
        Task { @MainActor in
            await run()
            NSApp.terminate(nil)
        }
    }

    @MainActor private static func rest(_ seconds: Double) async { try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000)) }

    /// `times` the same thing, with a pause after each: what one of them costs.
    @MainActor private static func cost(_ name: String, _ times: Int = 1, pause: Double = 0.3, _ body: (Int) -> Void) async {
        let before = used()
        for index in 0..<times { body(index); await rest(pause) }
        let after = used()
        print(String(format: "MEASURE %-34@ %8.1f ms main %8.1f ms all", name as NSString, (after.main - before.main) / Double(times), (after.all - before.all) / Double(times)))
        fflush(stdout)
    }

    @MainActor private static func run() async {
        let studio = Studio.shared, settings = AppSettings.shared
        await rest(3)
        let start = used()
        print(String(format: "MEASURE start, up to three seconds after it: %.0f ms main, %.0f ms all, %d apps", start.main, start.all, studio.apps.count))
        await cost("window comes forward again", 5) { _ in studio.refresh() }
        for tab in Tab.forEveryone + [.look] { await cost("page " + tab.rawValue, 4) { studio.tab = $0 % 2 == 0 ? tab : tab == .settings ? .look : .settings } }
        studio.tab = .apps
        await rest(1)
        await cost("other app chosen", 10) { studio.choose(studio.apps.filter { !$0.isProtected }[$0]) }
        studio.page = .shape
        await cost("slider, one app", 40, pause: 0.03) { step in studio.change(group: "a") { $0.gloss = Double(step + 1) / 50 } }
        await cost("search, one letter", 6) { studio.query = String("safari".prefix($0 + 1)) }
        studio.query = ""
        studio.chooseAllShown()
        await rest(1)
        await cost("slider, all apps", 40, pause: 0.03) { step in studio.change(group: "b") { $0.gloss = Double(step + 2) / 50 } }
        studio.forgetDrafts()
        if let folder = ProcessInfo.processInfo.environment["IKOONIKO_PACKS"], let source = OnlinePacks.all.first(where: { $0.id == "online.numix" }) {
            try? await OnlinePacks.shared.install(source, from: URL(fileURLWithPath: folder).appendingPathComponent(source.id + ".tgz"))
            await rest(2)
            studio.tab = .settings
            await rest(1)
            await cost("page themes with a large pack", 4) { studio.tab = $0 % 2 == 0 ? .themes : .settings }
            studio.tab = .themes
            await cost("large pack chosen", 4) { studio.packID = $0 % 2 == 0 ? source.id : Looks.packs[3].id }
            studio.tab = .apps
            await cost("large pack tried") { _ in if let pack = Follow.pack(source.id) { studio.tryOut(pack) } }
            studio.forgetDrafts()
        }
        // In a window of its own that always counts as in use, so it does not matter whether someone works in another app meanwhile.
        settings.change { $0.uiLook.effect = .none }
        for effect in [UILook.Effect.none, .stars, .snow, .rain, .mist] {
            var style = Style()
            style.effect = effect
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1240, height: 800), styleMask: .titled, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: ThemeBackground(style: style).environment(\.controlActiveState, .key))
            window.orderFrontRegardless()
            await rest(1)
            let before = used()
            await rest(5)
            let after = used()
            print(String(format: "MEASURE effect %@: %.1f %% of one core", effect.rawValue, (after.all - before.all) / 50))
            window.contentView = nil
            window.close()
        }
    }
}
#endif
