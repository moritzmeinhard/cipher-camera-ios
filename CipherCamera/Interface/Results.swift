import SwiftUI

struct Results: View {
    @ObservedObject var model: Session
    @Binding var panel: Panel?
    @State private var saveError = false
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                RoundAction(icon: "chevron.left", label: "Zurück zur Aufnahme") { model.reset() }
                Spacer()
                Text("Auswertung").font(.headline)
                Spacer()
                RoundAction(icon: "clock", label: "Verlauf") { panel = .history }
            }.padding(.horizontal, 20).padding(.top, 5).padding(.bottom, 10)
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if let confirmed = model.confirmedReading {
                        reading(confirmed, confirmed: true)
                        if model.savedID != nil {
                            Label("Im Verlauf gespeichert", systemImage: "checkmark")
                                .font(.subheadline).foregroundStyle(Color.quiet).accessibilityIdentifier("confirmed-saved")
                        } else if model.original != nil {
                            Button("Erneut im Verlauf speichern", systemImage: "tray.and.arrow.down") {
                                model.saveConfirmed()
                            }.frame(minHeight: 44)
                        }
                    } else if let best = model.report.suggestions.first {
                        reading(best)
                        if let data = model.original, model.report.status == .plausible {
                            Button {
                                do {
                                    model.savedID = try model.history.save(
                                        photo: data, plaintext: best.text, method: best.id.name, source: model.input
                                    )
                                } catch { saveError = true }
                            } label: {
                                Label(model.savedID == nil ? "Im Verlauf speichern" : "Im Verlauf gespeichert",
                                      systemImage: model.savedID == nil ? "tray.and.arrow.down" : "checkmark")
                                    .frame(minHeight: 44)
                            }.disabled(model.savedID != nil).accessibilityIdentifier("save-scan")
                        }
                    } else {
                        empty
                        ForEach(model.report.unresolved) { option in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(option.id.category + "  /  " + option.id.name)
                                    .font(.subheadline.monospaced()).foregroundStyle(Color.quiet)
                                Text(option.text).font(.title2.weight(.medium)).textSelection(.enabled)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    if Decoder.canUseKeyword(model.input) {
                        Divider()
                        if model.confirmedReading != nil {
                            checkButton("Schlüssel oder Verfahren ändern", panel: .key, id: "key-check")
                        } else if let hint = Decoder.keyHint(for: model.input, report: model.report) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(hint.explanation).font(.subheadline).foregroundStyle(Color.quiet)
                                    .accessibilityIdentifier("key-hint")
                                checkButton("Schlüssel eingeben", panel: .key, id: "key-check")
                            }
                        } else {
                            checkButton("Mit Schlüssel entschlüsseln", panel: .key, id: "key-check")
                        }
                    }
                    Divider()
                    source
                    ForEach(model.report.suggestions.dropFirst()) { option in
                        Divider()
                        Text("Ähnliche Lesart").foregroundStyle(Color.quiet)
                        reading(option)
                    }
                    if let title = manualTitle {
                        Divider()
                        checkButton(title, panel: .manual, id: "manual-check")
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24).padding(.vertical, 22)
            }
            PrimaryAction(title: "Neue Aufnahme", icon: "viewfinder") { model.reset() }
                .padding(.horizontal, 22).padding(.vertical, 12).accessibilityIdentifier("again")
        }.alert("Scan konnte nicht gespeichert werden", isPresented: $saveError) {
            Button("OK", role: .cancel) {}
        }.alert("Lesart übernommen, Verlauf nicht gespeichert", isPresented: $model.historySaveFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Du kannst die Speicherung in der Übersicht erneut versuchen.")
        }
    }

    private func checkButton(_ title: String, panel target: Panel, id: String) -> some View {
        Button {
            panel = target
        } label: {
            HStack {
                Text(title)
                Spacer()
                Image(systemName: "chevron.right").font(.footnote)
            }.frame(minHeight: 44)
        }.accessibilityIdentifier(id)
    }

    private var manualTitle: String? {
        guard model.confirmedReading == nil, !model.input.isEmpty, model.input.utf8.count <= Decoder.limit else { return nil }
        if let method = model.report.suggestions.first?.id {
            let group = Decoder.ManualGroup(method)
            return model.report.status == .plausible && group.hasVariants ? group.rawValue + " manuell prüfen" : nil
        }
        return "Verfahren manuell prüfen"
    }

    private func reading(_ item: Reading, confirmed: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Label(
                confirmed ? "Bestätigte Lesart" : model.report.status == .format ? "Nur das Format passt" :
                    (model.scanNeedsReview ? "Mögliche Lesart · OCR bitte prüfen" : "Plausible Lesart"),
                systemImage: "text.viewfinder"
            )
            .font(.subheadline.weight(.medium)).foregroundStyle(.white)
            Text(item.text).font(.system(.largeTitle, design: .default, weight: .semibold))
                .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("answer")
            VStack(alignment: .leading, spacing: 8) {
                Text(item.id.category + "  /  " + item.id.name)
                    .font(.subheadline.monospaced().weight(.medium))
                Text(item.id.step).foregroundStyle(Color.quiet)
                if confirmed {
                    Text("Mit eingegebenem Schlüssel berechnet. Die Lesart wurde von dir übernommen.")
                        .foregroundStyle(Color.quiet)
                } else if model.report.status == .plausible {
                    Text(item.reason).foregroundStyle(Color.quiet)
                }
            }.font(.subheadline).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var source: some View {
        VStack(alignment: .leading, spacing: 12) {
            DisclosureGroup("Ausgangstext") {
                VStack(alignment: .leading, spacing: 12) {
                    Text(model.input.isEmpty ? "Kein Text erkannt" : model.input)
                        .font(.body.monospaced()).textSelection(.enabled).accessibilityIdentifier("source-text")
                    Button {
                        panel = .edit
                    } label: {
                        Label("Ändern", systemImage: "pencil").font(.subheadline.weight(.medium)).frame(minHeight: 44)
                    }.accessibilityIdentifier("edit")
                    if model.original != nil, model.raw != model.input {
                        DisclosureGroup("Unveränderte OCR-Auslese") {
                            Text(model.raw.isEmpty ? "Kein Text erkannt" : model.raw).font(.body.monospaced())
                                .textSelection(.enabled)
                        }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(.top, 12)
            }.accessibilityIdentifier("source-disclosure")
            if let data = model.original, let photo = UIImage(data: data) {
                if model.scanNeedsReview {
                    Label("Die Texterkennung ist an manchen Stellen unsicher. Vergleiche den Text mit dem Foto.",
                          systemImage: "viewfinder").font(.subheadline).foregroundStyle(Color.quiet)
                }
                Button {
                    panel = .image
                } label: {
                    HStack(spacing: 14) {
                        Image(uiImage: photo).resizable().scaledToFill()
                            .frame(width: 74, height: 60).clipped()
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Originalfoto").font(.subheadline)
                            if let region = model.photoRegion {
                                Text(region.rect == PhotoRegion.full ? "Gedreht geprüft" : "Ausschnitt geprüft")
                                    .font(.caption).foregroundStyle(Color.quiet)
                            }
                        }
                        Spacer()
                        Image(systemName: "arrow.up.left.and.arrow.down.right").font(.subheadline)
                    }.padding(.vertical, 6)
                }.accessibilityIdentifier("original")
            }
        }
    }

    private var empty: some View {
        let message: (String, String) =
            switch model.report.status {
            case .empty: ("Kein Text erkannt", "Prüfe Schärfe und Licht oder gib den Text über „Ändern“ ein.")
            case .short:
                (
                    "Zu wenig Anhaltspunkte",
                    "Für eine verlässliche Auswahl fehlt Text. Ergänze weitere Zeichen und prüfe die Trennzeichen."
                )
            case .tooLong: ("Text zu lang", "Kürze die Eingabe auf höchstens 4.096 UTF-8-Bytes.")
            case .readable:
                (
                    "Schon lesbar",
                    "Der Ausgangstext enthält vertraute Wörter oder Buchstabenfolgen. Eine andere Lesart überzeugt nicht."
                )
            case .ambiguous:
                (
                    "Mehrdeutiger Code",
                    "Mehrere Lesarten passen ähnlich gut. Prüfe Abstände, Zeichen und den Kontext des Rätsels."
                )
            default:
                (
                    "Kein plausibler Treffer",
                    "Prüfe die Zeichen und Wortabstände. Die App erkennt eine begrenzte Auswahl klassischer Rätselcodes."
                )
            }
        return VStack(alignment: .leading, spacing: 14) {
            Image(systemName: "text.magnifyingglass").font(.title).foregroundStyle(.white)
            Text(message.0).font(.largeTitle.bold())
            Text(message.1).foregroundStyle(Color.quiet)
        }
    }
}
