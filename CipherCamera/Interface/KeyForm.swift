import SwiftUI

/// The puzzle key and its output live only for this check, outside the scan and its history.
struct KeyForm: View {
    let source: String
    let group: Decoder.ManualGroup
    @State private var key = ""
    @State private var revealed = false
    @State private var reading: Reading?
    @State private var suggestion: Reading?
    @State private var problem: String?
    @State private var period = ""
    private enum Field { case key, period }
    @FocusState private var focused: Field?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                keyField
                if group == .bifid { periodField }
                if let problem {
                    Text(problem).font(.subheadline).accessibilityIdentifier("key-error")
                } else {
                    Text(reading == nil ? keyHelp : "Du kannst den Schlüssel ändern und erneut entschlüsseln.")
                        .font(.subheadline).foregroundStyle(Color.quiet)
                }
                PrimaryAction(title: "Entschlüsseln", icon: "key", action: apply)
                    .disabled(isEmpty).opacity(isEmpty ? 0.55 : 1)
                    .accessibilityIdentifier("apply-key")
                if let suggestion {
                    VStack(alignment: .leading, spacing: 6) {
                        Label("Methodenhinweis: " + suggestion.id.name, systemImage: "magnifyingglass")
                            .font(.subheadline.weight(.medium)).accessibilityIdentifier("key-method-hint")
                        Text("Mit diesem Schlüssel ergibt dieses Verfahren die deutlich lesbarste Lesart. Das ist kein Nachweis.")
                            .font(.footnote).foregroundStyle(Color.quiet)
                        if reading?.id != suggestion.id {
                            Button("Vorgeschlagene Lesart anzeigen") {
                                reading = suggestion
                                problem = nil
                            }.frame(minHeight: 44).accessibilityIdentifier("apply-key-suggestion")
                        }
                    }
                }
                if let reading {
                    Divider()
                    Text(reading.reason).font(.subheadline.weight(.medium))
                    Text(reading.text).font(.title.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled).accessibilityIdentifier("key-output")
                    Text(reading.id.category + "  /  " + reading.id.name)
                        .font(.subheadline.monospaced()).foregroundStyle(Color.quiet)
                    Text(reading.id.step).font(.subheadline).foregroundStyle(Color.quiet)
                    Text("Die App kann den Schlüssel nicht bestätigen.")
                        .font(.subheadline).foregroundStyle(Color.quiet)
                }
                Divider()
                Text("Ausgangstext").font(.headline)
                Text(source).font(.body.monospaced()).textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(22)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private var keyTitle: String {
        switch group {
        case .columnar: "Wort oder Spaltenfolge"
        case .autokey: "Startwort"
        default: "Schlüsselwort"
        }
    }

    private var keyHelp: String {
        if group == .autokey {
            return "Gib das Startwort aus dem Rätsel ein. Danach läuft der Schlüssel mit dem bereits entschlüsselten Text weiter."
        }
        if group == .bifid {
            return "Gib ein Schlüsselwort von A bis Z und die Periode des Rätsels ein. I und J teilen ein Feld."
        }
        if group == .playfair {
            return "Gib ein Schlüsselwort oder eine kurze Schlüsselphrase mit A bis Z ein. Leerzeichen entfallen, I und J teilen ein Feld."
        }
        if group == .columnar {
            return "Gib ein Wort mit 2 bis 32 Buchstaben oder die Spaltenfolge ein. Bei 3 1 4 2 kommt Spalte 3 zuerst."
        }
        return "Gib das Schlüsselwort aus dem Rätsel ein. Erlaubt sind 1 bis 64 Buchstaben von A bis Z."
    }

    private var isEmpty: Bool { key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private var periodField: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Periode").font(.subheadline.weight(.medium))
            HStack(spacing: 12) {
                TextField("Buchstaben pro Block", text: $period)
                    .keyboardType(.numberPad).focused($focused, equals: .period)
                    .padding(14).background(Color(white: 0.115))
                    .accessibilityLabel("Periode in Buchstaben").accessibilityIdentifier("key-period")
                    .onChange(of: period) { _, _ in
                        reading = nil
                        suggestion = nil
                        problem = nil
                    }
                Button("Ganzer Text") {
                    period = String(source.filter { !$0.isWhitespace }.count)
                    focused = nil
                }
                .frame(minHeight: 44).accessibilityIdentifier("whole-text")
            }
        }
    }

    private var keyField: some View {
        HStack(spacing: 0) {
            Group {
                if revealed {
                    TextField(keyTitle, text: $key)
                } else {
                    SecureField(keyTitle, text: $key)
                }
            }
            .font(.body.monospaced())
            .autocorrectionDisabled().textInputAutocapitalization(.characters)
            .keyboardType(.asciiCapable).submitLabel(group == .bifid ? .next : .go)
            .focused($focused, equals: .key)
            .accessibilityIdentifier("key-input")
            .privacySensitive()
            .onChange(of: key) { _, _ in
                reading = nil
                suggestion = nil
                problem = nil
            }
            .onSubmit {
                if group == .bifid { focused = .period }
                else { apply() }
            }
            if !key.isEmpty {
                RoundAction(icon: "xmark.circle", label: "Schlüssel löschen") {
                    key = ""
                    focused = .key
                }.accessibilityIdentifier("clear-key")
            }
            RoundAction(icon: revealed ? "eye.slash" : "eye",
                        label: revealed ? "Schlüssel verbergen" : "Schlüssel anzeigen") {
                revealed.toggle()
            }
        }
        .padding(.leading, 14).padding(.trailing, 4).padding(.vertical, 4)
        .background(Color(white: 0.115))
    }

    private func apply() {
        focused = nil
        let digits = period.trimmingCharacters(in: .whitespacesAndNewlines)
        let length = digits.utf8.count <= 4 && digits.utf8.allSatisfy { (48...57).contains($0) } ? Int(digits) : nil
        suggestion = Decoder.keyedSuggestion(source, key: key, period: length)
        do {
            reading = try Decoder.keyed(source, group: group, key: key, period: length)
            problem = nil
        } catch {
            reading = nil
            problem = error.localizedDescription
        }
    }
}
