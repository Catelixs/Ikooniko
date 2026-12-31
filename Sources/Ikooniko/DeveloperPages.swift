import SwiftUI
import UniformTypeIdentifiers

private func copy(_ text: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType: .string)
}

/// The technical details of one app or folder.
struct InspectorPage: View {
    @ObservedObject var studio: Studio
    @ObservedObject var library: Library
    @Environment(\.style) private var style
    @Local private var query = ""
    @Local private var chosen: String?
    @Local private var facts: [Inspector.Fact] = []
    @Local private var signature: String?
    @Local private var isChecking = false

    var body: some View {
        let list = studio.targets.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) || $0.bundleID?.localizedCaseInsensitiveContains(query) == true }
        HStack(alignment: .top, spacing: 16) {
            VStack(spacing: 10) {
                SearchField(text: $query)
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(list) { target in
                            Button { chosen = target.path } label: {
                                HStack(spacing: 8) {
                                    Image(nsImage: Pictures.icon(studio.design(for: target), for: target, points: 32)).resizable().frame(width: 24, height: 24)
                                    Text(target.name).lineLimit(1)
                                    Spacer(minLength: 0)
                                    if target.isProtected { Image(systemName: "lock.fill").font(.system(size: 10)).foregroundColor(.quiet) }
                                }
                                .padding(.horizontal, 8).frame(height: 32)
                                .background(RoundedRectangle(cornerRadius: 8).fill(chosen == target.path ? style.accentColor.opacity(0.25) : .clear)).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain).accessibilityAddTraits(chosen == target.path ? .isSelected : [])
                        }
                    }
                }
            }
            .frame(width: 260)
            ScrollView {
                if let target = chosen.flatMap(studio.target) {
                    VStack(spacing: 14) {
                        Panel {
                            Text(target.name).familyHeading(17)
                            ForEach(facts) { fact in line(fact.name, fact.value) }
                            if !target.isFolder {
                                if let signature { line(L("Signature"), signature) } else {
                                    Row(L("Signature"), help: L("Checks whether the signature of the app is still good. Changes nothing.")) { Button(isChecking ? L("Checking…") : L("Check")) { check(target) }.disabled(isChecking) }
                                }
                            }
                        }
                        HStack {
                            Button(L("Copy")) { copy(([target.name] + facts.map { "\($0.name): \($0.value)" } + (signature.map { [L("Signature") + ": " + $0] } ?? [])).joined(separator: "\n")) }
                            Button(L("Show in Finder")) { NSWorkspace.shared.activateFileViewerSelecting([target.url]) }
                            Spacer()
                        }
                        .controlSize(.large)
                    }
                    .padding(.bottom, 8)
                } else { Text(L("Choose an app or folder")).foregroundColor(.quiet).frame(maxWidth: .infinity).padding(.top, 90) }
            }
        }
        .pageEdges()
        .onAppear { if chosen == nil { chosen = studio.apps.first { !$0.isProtected }?.path } }
        .onChange(of: chosen) { _, path in
            facts = path.flatMap(studio.target).map(Inspector.facts) ?? []
            signature = nil
        }
        .onReceive(library.$applied) { _ in DispatchQueue.main.async { facts = chosen.flatMap(studio.target).map(Inspector.facts) ?? [] } }
    }

    private func line(_ name: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(name).foregroundColor(.quiet).frame(width: 190, alignment: .leading)
            Text(value).textSelection(.enabled).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func check(_ target: Target) {
        isChecking = true
        Task {
            let result = await Task.detached { Inspector.signature(target.path) }.value
            isChecking = false
            if chosen == target.path { signature = result }
        }
    }
}

/// What Ikooniko changed and what went wrong.
struct HistoryPage: View {
    @ObservedObject private var log = Log.shared
    @Environment(\.style) private var style
    @Local private var onlyErrors = false

    var body: some View {
        let entries = log.entries.filter { !onlyErrors || $0.kind == .error }
        VStack(spacing: 12) {
            HStack(spacing: 6) {
                Chip(title: L("All"), icon: "list.bullet", isOn: !onlyErrors) { onlyErrors = false }
                Chip(title: L("Errors"), icon: "exclamationmark.triangle", isOn: onlyErrors) { onlyErrors = true }
                Spacer()
                Button(L("Copy")) { copy(entries.map(\.line).joined(separator: "\n")) }.disabled(entries.isEmpty)
                Button(L("Clear the history")) { log.clear() }.disabled(log.entries.isEmpty)
            }
            .controlSize(.large)
            if entries.isEmpty { Text(L("Nothing here yet")).foregroundColor(.quiet).frame(maxHeight: .infinity) } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 6) {
                        ForEach(entries) { entry in
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Image(systemName: entry.kind == .error ? "exclamationmark.triangle.fill" : entry.kind == .change ? "paintbrush.fill" : "info.circle").foregroundColor(entry.kind == .error ? .orange : style.accentColor).frame(width: 18)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(entry.message)
                                    if !entry.detail.isEmpty { Text(entry.detail).font(.system(size: 11, design: .monospaced)).foregroundColor(.quiet).textSelection(.enabled) }
                                }
                                Spacer(minLength: 8)
                                Text(Log.stamp.string(from: entry.date)).font(.system(size: 11)).monospacedDigit().foregroundColor(.quiet)
                            }
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .background(style.shape(0.6).fill(Color(nsColor: style.box)))
                        }
                    }
                    .padding(.bottom, 8)
                }
            }
        }
        .pageEdges()
    }
}

/// Things to try out, and a report for a question on GitHub.
struct TestsPage: View {
    @ObservedObject var studio: Studio
    @ObservedObject var library: Library
    @Local private var checks: [Inspector.Check] = []
    @Local private var report = ""

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                SettingsGroup(L("Test a theme")) {
                    Note(L("Ikooniko opens the file like someone who receives it, and says what is right and what is not. It is not added to your themes."))
                    Button(L("Choose a theme (.iko)")) { ask() }.controlSize(.large)
                    ForEach(checks) { check in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Image(systemName: check.isGood ? "checkmark.circle.fill" : "exclamationmark.triangle.fill").foregroundColor(check.isGood ? .green : .orange)
                            Text(check.text).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                SettingsGroup(L("Diagnostics")) {
                    Note(L("There are no names of apps, folders or accounts in it. Nothing is sent; you decide what you do with it."))
                    Text(report).font(.system(size: 11, design: .monospaced)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                    HStack {
                        Button(L("Copy")) { copy(report) }
                        Button(L("Refresh")) { report = Inspector.report() }
                    }
                    .controlSize(.large)
                }
                SettingsGroup(L("Tools")) {
                    Row(L("Files of Ikooniko"), help: L("Shows the folder in Finder where Ikooniko keeps everything.")) { Button(L("Show in Finder")) { NSWorkspace.shared.activateFileViewerSelecting([AppInfo.support]) } }
                    Row(L("Draw all icons again"), help: L("Forgets the pictures that were drawn and makes them again. Your icons stay.")) { Button(L("Empty the cache")) { Pictures.rest(); studio.refresh() } }
                    Row(L("Look for icons that are gone"), help: L("Looks for icons that an update removed, and puts them back.")) { Button(L("Check now")) { Task { @MainActor in await library.reapply(quietly: false) } }.disabled(studio.isBusy) }
                }
            }
            .frame(maxWidth: 620).padding(.bottom, 10).frame(maxWidth: .infinity)
        }
        .onAppear { report = Inspector.report() }
    }

    private func ask() {
        let panel = NSOpenPanel()
        if let type = UTType(filenameExtension: PackFile.type) { panel.allowedContentTypes = [type] }
        if panel.runModal() == .OK, let url = panel.url { checks = Inspector.check(url, on: studio.targets) }
    }
}
