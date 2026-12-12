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
                        if draft.utf8.count > Decoder.limit {
                            Text("Maximal 4.096 UTF-8-Bytes").foregroundStyle(Color.signal)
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
    @ObservedObject var model: Session
    var body: some View {
        Sheet(title: "Cipher Camera") {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Klassische Rätselcodes").font(.title2.bold())
                    Text(
                        "Fotografiere gut lesbaren Text möglichst gerade. Die App prüft alle unterstützten Verfahren lokal. Fehler bei O und 0 oder I und 1 kannst du über „Ändern“ korrigieren."
                    )
                    if model.stage == .capture { DemoAction(model: model) }
                    Text("Automatische Prüfung").font(.headline)
                    Text(
                        "Cäsar mit ROT13, Atbash, Affine, Rail Fence mit 2 bis 6 Zeilen, Bacon mit 26 Buchstaben und Polybius mit I/J."
                    )
                    Text(
                        "Morse und A1Z26 mit getrennten Zeichen, Tap Code mit Punktgruppen, Hex und Standard-Base64 mit lesbarem UTF-8-Text. Nutze / für Wortgrenzen."
                    )
                    Text("Grenzen").font(.headline)
                    Text(
                        "Deutsche und englische Sprachmuster liefern Hinweise. Eine Lesart ist eine Interpretation und kein Beweis. Keine moderne Kryptografie oder verschachtelten Verfahren."
                    )
                    Text("Ohne Verlauf").font(.headline)
                    Text(
                        "Die App speichert keine Fotos oder Texte dauerhaft. Bei einer neuen Aufnahme wird die aktuelle Auswertung verworfen. Der Systemfotopicker kann Bilder aus iCloud beziehen. Für den Offlinebetrieb wähle lokale Fotos."
                    )
                }.frame(maxWidth: .infinity, alignment: .leading).padding(22)
            }
        }
    }
}

struct DemoAction: View {
    @ObservedObject var model: Session
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        PrimaryAction(title: "Beispielfoto scannen", icon: "viewfinder") {
            dismiss()
            model.photo(model.example, example: true)
        }
    }
}

struct Shifts: View {
    let list: [Reading]
    var body: some View {
        Sheet(title: "Cäsar manuell prüfen") {
            List(list) { item in
                VStack(alignment: .leading, spacing: 8) {
                    Text(item.id.name).font(.subheadline.monospaced()).foregroundStyle(Color.signal)
                    Text(item.text).textSelection(.enabled)
                }.padding(.vertical, 8)
            }.listStyle(.plain)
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
