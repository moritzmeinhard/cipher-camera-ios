import SwiftUI

struct Editor: View {
    @ObservedObject var model: Session
    @State var draft: String
    @FocusState private var active: Bool
    @State private var fullPhoto = false
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(spacing: 0) {
            PanelHeading(title: "Rätseltext", close: "Abbrechen")
            GeometryReader { area in
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        if let data = model.original, let image = UIImage(data: data) {
                            Button {
                                active = false
                                fullPhoto = true
                            } label: {
                                Image(uiImage: image).resizable().scaledToFill()
                                    .frame(
                                        width: max(1, area.size.width - 40),
                                        height: max(78, area.size.height * 0.36)
                                    )
                                    .clipped().contentShape(Rectangle())
                                    .overlay(alignment: .bottomTrailing) {
                                        Image(systemName: "arrow.up.left.and.arrow.down.right").padding(10)
                                            .background(.black)
                                    }
                            }.accessibilityLabel("Vollständiges Originalfoto ansehen")
                                .fullScreenCover(isPresented: $fullPhoto) {
                                    Original(data: data).preferredColorScheme(.dark).tint(.white).privacyCover()
                                }
                        }
                        TextEditor(text: $draft).font(.body.monospaced()).focused($active)
                            .autocorrectionDisabled().textInputAutocapitalization(.never)
                            .accessibilityLabel("Rätseltext").accessibilityIdentifier("draft")
                            .scrollContentBackground(.hidden).padding(10)
                            .background(Color(white: 0.115))
                            .frame(minHeight: max(116, area.size.height * (model.original == nil ? 0.78 : 0.4)))
                        if model.original != nil && draft != model.raw {
                            Button("OCR-Text wiederherstellen") { draft = model.raw }.frame(minHeight: 44)
                        }
                        if !model.photoReadings.isEmpty {
                            Menu("Andere Foto-Auslese wählen") {
                                ForEach(model.photoReadings, id: \.self) { option in
                                    Button(String(option.prefix(66)).replacingOccurrences(of: "\n", with: " ")) {
                                        draft = option
                                    }
                                }
                            }.frame(minHeight: 44)
                        }
                        if draft.utf8.count > Decoder.limit {
                            Text("Maximal 4.096 UTF-8-Bytes").foregroundStyle(.white)
                        }
                    }.frame(minHeight: max(120, area.size.height - 24)).padding(.horizontal, 20).padding(
                        .vertical, 12)
                }.scrollDismissesKeyboard(.interactively)
            }
            PrimaryAction(
                title: model.stage == .result ? "Erneut prüfen" : "Text prüfen", icon: "text.magnifyingglass"
            ) {
                model.evaluate(draft)
                dismiss()
            }
            .disabled(
                draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || draft.utf8.count > Decoder.limit
            )
            .accessibilityIdentifier("submit")
            .padding(.horizontal, 20).padding(.vertical, 12)
        }.onAppear { active = model.original == nil }
            .background(.black)
            .onChange(of: model.stage) { _, value in
                if value == .reading { active = false }
            }
    }
}

struct Guide: View {
    var body: some View {
        Sheet(title: "Cipher") {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Klassische Rätselcodes").font(.title2.bold())
                    Text(
                        "Fotografiere gut lesbaren Text möglichst gerade. Die App prüft den Text lokal. Fehler bei O und 0 oder I und 1 kannst du über „Ändern“ korrigieren."
                    )
                    Text("Automatische Prüfung").font(.headline)
                    Text(
                        "Cäsar mit ROT13, Atbash, Affine, Rail Fence mit 2 bis 6 Zeilen, Bacon mit 26 Buchstaben, Polybius mit I/J, Skytale mit 2 bis 12 Spalten, Rückwärtsschrift und ROT47."
                    )
                    Text(
                        "Bei Morse, Tap Code, A1Z26 und Polybius trennt / die Wörter. Trenne Morsezeichen, Punktgruppen und A1Z26-Zahlen mit Leerzeichen."
                    )
                    Text(
                        "Binär-ASCII liest 7 oder 8 Bits pro Zeichen. Bei Dezimal-ASCII trennst du Zahlen durch Leerzeichen oder Kommas. Hex und Standard-Base64 müssen lesbaren UTF-8-Text ergeben."
                    )
                    Text("Mit Schlüssel entschlüsseln").font(.headline)
                    Text(
                        "Wähle Vigenère oder klassisches Beaufort und gib das Schlüsselwort aus dem Rätsel ein. Nur A–Z zählen für den Schlüssel. Auch mit einem falschen Schlüssel entsteht Text."
                    )
                    Text("Bei der Spaltentransposition kannst du ein Schlüsselwort oder die Reihenfolge der Spalten aus dem Rätsel eingeben. Leerraum wird übersprungen.")
                    Text("Zweiergruppen können auf Playfair hindeuten. Für das Quadrat brauchst du das Schlüsselwort. I und J teilen ein Feld, mögliche Füllbuchstaben bleiben im Ergebnis.")
                    Text("Bifid benötigt zusätzlich die Periode, also die Anzahl der Buchstaben pro Block. „Ganzer Text“ nimmt die gesamte Nachricht als einen Block.")
                    Text("Für Autokey reicht das Startwort. Danach verwendet Cipher die schon entschlüsselten Buchstaben. Gib nur Rätselschlüssel ein. Die App speichert sie nicht im Verlauf.")
                    Text("Grenzen").font(.headline)
                    Text(
                        "Deutsche und englische Sprachmuster liefern Hinweise. Eine Lesart ist eine Interpretation und kein Beweis. Keine moderne Kryptografie oder verschachtelten Verfahren."
                    )
                    Text("Verlauf").font(.headline)
                    Text(
                        "Nur über „Im Verlauf speichern“ bleiben Foto, Klartext und Methode lokal in Cipher. Du kannst gespeicherte Scans wieder öffnen und löschen. Der Systemfotopicker kann Bilder aus iCloud beziehen. Für den Offlinebetrieb wähle lokale Fotos."
                    )
                }.frame(maxWidth: .infinity, alignment: .leading).padding(22)
            }
        }
    }
}

struct ManualCheck: View {
    let text: String
    let initial: Decoder.ManualGroup?
    let keysOnly: Bool
    @State private var selected: Decoder.ManualGroup?
    @State private var readings: [Reading] = []
    @State private var loading = false
    @State private var affineFactor = 3

    init(text: String, initial: Decoder.ManualGroup?, keysOnly: Bool = false) {
        self.keysOnly = keysOnly
        self.text = text
        self.initial = initial
        _selected = State(initialValue: initial)
    }

    var body: some View {
        let title = initial.map { $0.rawValue + " manuell prüfen" } ?? "Verfahren manuell prüfen"
        Sheet(title: keysOnly ? "Mit Schlüssel entschlüsseln" : title) {
            if initial == nil || keysOnly {
                Picker("Verfahren", selection: $selected) {
                    if !keysOnly { Text("Verfahren wählen").tag(Decoder.ManualGroup?.none) }
                    ForEach(groups) { group in
                        Text(group.rawValue).tag(Optional(group))
                    }
                }.accessibilityIdentifier(keysOnly ? "key-method" : "manual-method")
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).padding(.horizontal, 22)
            }
            if selected == .affine {
                Picker("Faktor a", selection: $affineFactor) {
                    ForEach(Decoder.affineFactors, id: \.self) { Text(String($0)).tag($0) }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 22)
            }
            if let selected, selected.needsKey {
                KeyForm(source: text, group: selected).id(selected)
            } else if loading {
                Spacer()
                ProgressView()
                Spacer()
            } else if selected != nil && readings.isEmpty {
                ContentUnavailableView("Keine Lesart", systemImage: "text.magnifyingglass",
                                       description: Text("Die Zeichen passen nicht zu diesem Verfahren."))
            } else {
                List(visibleReadings) { item in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(item.id.name).font(.subheadline.monospaced())
                        Text(item.text).textSelection(.enabled)
                        if visibleReadings.count == 1 { Text(item.id.step).foregroundStyle(Color.quiet) }
                    }.padding(.vertical, 8)
                }.listStyle(.plain)
            }
        }.task(id: selected) {
            guard let group = selected, !group.needsKey else {
                readings = []
                loading = false
                return
            }
            loading = true
            let source = text
            let result = await Task.detached(priority: .userInitiated) { Decoder.manual(source, group: group) }.value
            guard !Task.isCancelled else { return }
            readings = result
            loading = false
        }
    }

    private var groups: [Decoder.ManualGroup] {
        let allowsKey = Decoder.canUseKeyword(text)
        return Decoder.ManualGroup.allCases.filter { $0.needsKey ? allowsKey : !keysOnly }
    }

    private var visibleReadings: [Reading] {
        guard selected == .affine else { return readings }
        return readings.filter {
            if case .affine(let factor, _) = $0.id { return factor == affineFactor }
            return false
        }
    }
}

struct Original: View {
    let data: Data
    @State private var zoom: CGFloat = 1
    @GestureState private var magnification: CGFloat = 1
    var body: some View {
        Sheet(title: "Originalfoto") {
            if let image = UIImage(data: data) {
                GeometryReader { geo in
                    let fit = min(geo.size.width / image.size.width, geo.size.height / image.size.height)
                    let scale = min(5, max(1, zoom * magnification))
                    ScrollView([.horizontal, .vertical]) {
                        Image(uiImage: image).resizable()
                            .frame(width: image.size.width * fit * scale, height: image.size.height * fit * scale)
                            .frame(minWidth: geo.size.width, minHeight: geo.size.height)
                            .accessibilityLabel("Originalfoto")
                    }.defaultScrollAnchor(.center)
                        .simultaneousGesture(
                            MagnifyGesture().updating($magnification) { value, state, _ in
                                state = value.magnification
                            }
                            .onEnded { zoom = min(5, max(1, zoom * $0.magnification)) })
                }
                Button(zoom == 1 ? "Vergrößern" : "Ganzes Bild") { zoom = zoom == 1 ? 2.5 : 1 }.frame(
                    minHeight: 44)
            }
        }
    }
}

struct Sheet<Content: View>: View {
    let title: String
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(spacing: 0) {
            PanelHeading(title: title, close: "Fertig")
            content()
        }
        .background(.black)
    }
}

struct PanelHeading: View {
    let title: String
    let close: String
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        HStack {
            Text(title).font(.headline)
            Spacer()
            Button(close) { dismiss() }.frame(minHeight: 44).accessibilityIdentifier("done")
        }.padding(.horizontal, 20).padding(.vertical, 6)
    }
}
