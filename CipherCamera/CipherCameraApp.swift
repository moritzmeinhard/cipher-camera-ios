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
                case .keyChoice:
                    keyChoice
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
                    let context = model.stage == .keyChoice ? Report(status: .unknown) : model.report
                    let hint = Decoder.keyHint(for: model.input, report: context)
                    let restored: KeyInputDraft? = model.confirmedReading.map { reading in
                        let block: Int?
                        if case .bifid(let period) = reading.id { block = period } else { block = nil }
                        return KeyInputDraft(value: "", method: Decoder.ManualGroup(reading.id), period: block)
                    }
                    Sheet(title: "Mit Schlüssel entschlüsseln") {
                        KeyForm(source: model.input, initial: hint?.group, allowsMethodPicker: true,
                                draft: model.keyDraft ?? restored) { reading, draft in
                            panel = nil
                            model.confirm(reading, using: draft)
                        }
                    }
                case .history:
                    HistoryGallery(history: model.history, recheck: { data, region in
                        panel = nil
                        model.photo(data, region: region)
                    }, resume: { data, saved in
                        panel = nil
                        model.restore(saved, photo: data)
                    })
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

    private var keyChoice: some View {
        VStack(spacing: 0) {
            HStack {
                RoundAction(icon: "chevron.left", label: "Zurück zur Aufnahme") { model.reset() }
                Spacer()
                Text("Analyse").font(.headline)
                Spacer()
                Color.clear.frame(width: 44, height: 44)
            }.padding(.horizontal, 20)
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Image(systemName: "key").font(.title)
                    Text("Ist ein Schlüssel bekannt?").font(.largeTitle.bold()).accessibilityIdentifier("key-choice")
                    Text("Mit einem bekannten Schlüssel prüft Cipher passende Verfahren. Ohne Schlüssel startet die normale Analyse.")
                        .foregroundStyle(Color.quiet)
                    if Decoder.canUseKeyword(model.input) {
                        PrimaryAction(title: "Schlüssel eingeben", icon: "key") { panel = .key }
                            .accessibilityIdentifier("choose-key")
                    } else {
                        Text("Für die hinterlegten Schlüsselverfahren werden Buchstaben im Ausgangstext benötigt.")
                            .foregroundStyle(Color.quiet)
                    }
                    Button("Kein Schlüssel vorhanden") { model.continueWithoutKey() }
                        .frame(maxWidth: .infinity, minHeight: 44).accessibilityIdentifier("no-key")
                    Button("Erkannten Text korrigieren", systemImage: "pencil") { panel = .edit }
                        .frame(minHeight: 44).accessibilityIdentifier("key-choice-edit")
                }.frame(maxWidth: .infinity, alignment: .leading).padding(24)
            }.defaultScrollAnchor(.center)
        }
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
