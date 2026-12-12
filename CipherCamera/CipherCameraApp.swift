import SwiftUI

@main
struct CipherCameraApp: App {
    var body: some Scene {
        WindowGroup { Root().preferredColorScheme(.dark).tint(.white) }
    }
}

enum Panel: String, Identifiable {
    case help, edit, shifts, image
    var id: String { rawValue }
}

struct Root: View {
    @StateObject private var model = Session()
    @State private var panel: Panel?
    @Environment(\.scenePhase) private var phase

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let message = model.problem {
                VStack(alignment: .leading, spacing: 22) {
                    Image(systemName: "exclamationmark.circle").font(.largeTitle).foregroundStyle(Color.signal)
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
                case .help: Guide(model: model)
                case .edit: Editor(model: model, draft: model.input)
                case .shifts: Shifts(list: model.report.rotations)
                case .image:
                    if let data = model.original { Original(data: data) }
                }
            }.preferredColorScheme(.dark).tint(.white).background(.black).privacyCover()
        }
        .onChange(of: phase) { _, value in
            if value == .background { model.camera.stop() }
        }
        .privacyCover()
    }
}

extension Color {
    static let signal = Color(red: 1, green: 0.47, blue: 0.27)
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
