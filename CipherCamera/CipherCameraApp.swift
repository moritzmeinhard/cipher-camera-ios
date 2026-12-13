import SwiftUI

@main
struct CipherCameraApp: App {
    var body: some Scene {
        WindowGroup { Root().preferredColorScheme(.dark).tint(.white) }
    }
}

enum Panel: String, Identifiable {
    case help, edit, manual, key, image, history
    var id: String { rawValue }
}

struct Root: View {
    @StateObject private var model = Session()
    @State private var panel: Panel?
    @Environment(\.scenePhase) private var phase

    private var wantsCamera: Bool {
        phase == .active && model.stage == .capture && panel == nil && model.problem == nil
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let message = model.problem {
                VStack(alignment: .leading, spacing: 22) {
                    Image(systemName: "exclamationmark.circle").font(.largeTitle).foregroundStyle(.white)
                    Text("Foto nicht lesbar").font(.title.bold())
                    Text(message).foregroundStyle(Color.quiet)
                    PrimaryAction(title: "Weiter", icon: "chevron.right") { model.problem = nil }
                }.padding(24)
            } else {
                switch model.stage {
                case .capture:
                    Capture(model: model, camera: model.camera, panel: $panel)
                case .reading:
                    VStack(spacing: 24) {
                        ProgressView().controlSize(.large)
                        Text(model.original == nil ? "Text wird geprüft …" : "Foto wird gelesen …")
                        Button("Abbrechen") { model.reset() }.frame(minHeight: 44)
                    }
                case .result:
                    Results(model: model, panel: $panel)
                }
            }
        }
        .fullScreenCover(item: $panel) { item in
            Group {
                switch item {
                case .help: Guide()
                case .edit: Editor(model: model, draft: model.input)
                case .manual:
                    ManualCheck(text: model.input, initial: model.report.suggestions.first.map { Decoder.ManualGroup($0.id) })
                case .key:
                    let hint = Decoder.keyHint(for: model.input, report: model.report)
                    ManualCheck(text: model.input, initial: hint?.group ?? .vigenere, keysOnly: true)
                case .history:
                    HistoryGallery(history: model.history) { data, region in
                        panel = nil
                        model.photo(data, region: region)
                    }
                case .image:
                    if let data = model.original {
                        Original(data: data, current: model.photoRegion) { region in
                            panel = nil
                            model.photo(data, region: region)
                        }
                    }
                }
            }.preferredColorScheme(.dark).tint(.white).background(.black).privacyCover()
        }
        .onChange(of: panel) { old, new in
            if old == .history && new == nil, let savedID = model.savedID,
               !model.history.scans.contains(where: { $0.id == savedID }) {
                model.savedID = nil
            }
        }
        .onChange(of: wantsCamera, initial: true) { _, wants in
            if wants { model.camera.start() }
            else if phase != .inactive || panel != nil || model.stage != .capture || model.problem != nil {
                // A system camera permission prompt temporarily makes the scene inactive.
                model.camera.stop()
            }
        }
        .onChange(of: phase) { _, value in
            if value == .background { model.camera.stop() }
        }
        .privacyCover()
    }
}

extension Color {
    static let quiet = Color(white: 0.71)
}

struct RoundAction: View {
    let icon: String
    let label: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: icon == "info" ? "info.circle" : icon).font(.system(size: 21, weight: .medium))
                .frame(width: 44, height: 44)
        }
        .accessibilityLabel(label)
    }
}

struct PrimaryAction: View {
    let title: String
    let icon: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Label(title, systemImage: icon).font(.headline)
                .padding(.horizontal, 16).padding(.vertical, 16)
                .frame(maxWidth: .infinity).foregroundStyle(.black)
                .background(.white, in: Capsule())
        }
    }
}

private struct PrivacyCover: ViewModifier {
    @Environment(\.scenePhase) private var phase
    func body(content: Content) -> some View {
        content.overlay {
            if phase != .active { Color.black.ignoresSafeArea() }
        }
    }
}

extension View {
    func privacyCover() -> some View { modifier(PrivacyCover()) }
}
