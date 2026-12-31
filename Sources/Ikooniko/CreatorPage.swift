import SwiftUI

/// An empty canvas: make an icon that is not for one app, keep it, and use or export it.
struct CreatorPage: View {
    @ObservedObject var studio: Studio
    @ObservedObject var library: Library
    @Environment(\.style) private var style
    @Local private var name = ""
    @Local private var isNaming = false
    @Local private var asksNew = false

    private var saved: SavedStyle? { library.styles.first { $0.id == studio.editing } }

    var body: some View {
        let design = studio.design(for: .creator)
        HStack(alignment: .top, spacing: 16) {
            VStack(spacing: 12) {
                HStack(spacing: 8) {
                    Text(saved?.name ?? L("New icon")).familyHeading(16).lineLimit(1)
                    if studio.isUnsaved { Circle().fill(style.accentColor).frame(width: 8, height: 8).help(L("Not saved yet")).accessibilityLabel(L("Not saved yet")) }
                    Spacer()
                    Button { if studio.isUnsaved { asksNew = true } else { studio.create() } } label: { Label(L("New"), systemImage: "plus") }.explained(L("Starts with an empty icon. Asks first when this one is not saved."))
                    if saved != nil { Button(L("Save as new…")) { ask() }.explained(L("Keeps this as a second icon. The first one stays as it was.")) }
                    Button { if let saved { studio.save(as: saved.name, isNew: false) } else { ask() } } label: { Text(saved == nil ? L("Save…") : L("Save")) }
                        .buttonStyle(.familyMain).keyboardShortcut("s").disabled(saved != nil && !studio.isUnsaved)
                        .explained(L("Keeps this icon in your library, to use it on any app or folder."))
                }
                .controlSize(.large)
                Canvas(design: design, studio: studio)
                Panel {
                    // On top of an empty row, as above the list of apps: the window measures that one instead of both of these.
                    Color.clear.frame(height: 82).overlay {
                        ViewThatFits(in: .horizontal) {
                            sizes([64, 48, 32, 16], design)
                            sizes([64, 32, 16], design)
                        }
                    }
                }
                .padding(.bottom, 4)
            }
            DesignPanel(studio: studio, library: library).frame(width: 320)
        }
        .pageEdges()
        .sheet(isPresented: $isNaming) {
            VStack(alignment: .leading, spacing: 14) {
                Text(L("Keep in your library")).familyHeading(18)
                TextField(L("Name"), text: $name).textFieldStyle(.roundedBorder).onSubmit(keep)
                HStack {
                    Spacer()
                    Button(L("Cancel")) { isNaming = false }.keyboardShortcut(.cancelAction)
                    Button(L("Save"), action: keep).buttonStyle(.familyMain).keyboardShortcut(.defaultAction).disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .controlSize(.large).padding(22).frame(width: 360).familyLook(style.family)
        }
        .alert(L("Start a new icon?"), isPresented: $asksNew) {
            Button(L("Start again")) { studio.create() }
            Button(L("Cancel"), role: .cancel) {}
        } message: { Text(L("This one is not in your library yet. With Undo you can still get it back.")) }
    }

    private func sizes(_ all: [Double], _ design: Design) -> some View {
        HStack(alignment: .bottom, spacing: 18) {
            ForEach(all, id: \.self) { side in
                VStack(spacing: 4) {
                    Image(nsImage: Pictures.icon(design, for: .creator, points: side)).resizable().frame(width: side, height: side)
                    Text("\(Int(side))").font(.system(size: 11)).foregroundColor(.quiet).monospacedDigit().frame(height: 14)
                }
            }
            Spacer(minLength: 0)
            VStack(spacing: 8) {
                Button { studio.placing = design } label: { Label(L("Use on…"), systemImage: "arrow.right.circle").frame(maxWidth: .infinity) }.explained(L("Choose which apps and folders get this icon."))
                ExportMenu { studio.export(design, for: .creator, named: saved?.name ?? L("New icon"), as: $0) }
            }
            .controlSize(.large).frame(width: 170)
        }
    }

    private func ask() { name = ""; isNaming = true }

    private func keep() {
        let clean = String(name.trimmingCharacters(in: .whitespaces).prefix(80))
        // The second click of a double click comes here too.
        guard isNaming, !clean.isEmpty else { return }
        studio.save(as: clean, isNew: true)
        isNaming = false
    }
}

/// The icon, large. Drag the picture in it, or drop another one on it.
private struct Canvas: View {
    let design: Design
    @ObservedObject var studio: Studio
    @Environment(\.style) private var style
    @Local private var isTargeted = false

    var body: some View {
        GeometryReader { space in
            let side = max(120, min(space.size.width, space.size.height) - 28)
            DraggableIcon(target: .creator, design: design, side: side, drawn: 380, studio: studio).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(style.shape().fill(Color(nsColor: style.box)))
        .overlay(style.shape().strokeBorder(isTargeted ? style.accentColor : Color(nsColor: style.border), lineWidth: isTargeted ? 3 : 1))
        .onDrop(of: Drop.types, isTargeted: $isTargeted) { Drop.handle($0, on: .creator) }
    }
}
