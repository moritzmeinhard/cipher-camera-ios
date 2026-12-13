import SwiftUI

/// Raw keys are kept only in the current session, not in the local history.
struct KeyForm: View {
    let source: String
    let initial: Decoder.ManualGroup?
    let allowsMethodPicker: Bool
    let confirmation: ((Reading, KeyInputDraft) -> Void)?
    @State private var selected: Decoder.ManualGroup?
    @State private var key = ""
    @State private var revealed = false
    @State private var reading: Reading?
    @State private var suggestion: Reading?
    @State private var problem: String?
    @State private var period = ""
    private enum Field { case key, period }
    @FocusState private var focused: Field?

    init(source: String, initial: Decoder.ManualGroup?, allowsMethodPicker: Bool,
         draft: KeyInputDraft? = nil, confirmation: ((Reading, KeyInputDraft) -> Void)? = nil) {
        self.source = source
        self.initial = initial
        self.allowsMethodPicker = allowsMethodPicker
        self.confirmation = confirmation
        _selected = State(initialValue: draft?.method ?? (allowsMethodPicker ? nil : initial))
        _key = State(initialValue: draft?.value ?? "")
        _period = State(initialValue: draft?.period.map(String.init) ?? "")
    }

    private var suggestedGroup: Decoder.ManualGroup? {
        suggestion.map { Decoder.ManualGroup($0.id) } ?? initial
    }

    private var group: Decoder.ManualGroup? { selected ?? suggestedGroup }

    private var orderedMethods: [Decoder.ManualGroup] {
        let keyed = Decoder.ManualGroup.allCases.filter(\.needsKey)
        guard let suggestedGroup else { return keyed }
        return [suggestedGroup] + keyed.filter { $0 != suggestedGroup }
    }

    private var methodPicker: some View {
        Picker("Verfahren", selection: Binding(
            get: { selected },
            set: { value in
                selected = value
                reading = nil
                problem = nil
                focused = nil
            }
        )) {
            if let first = suggestedGroup {
                Text(first.rawValue).tag(Optional(first))
            }
            Text(suggestedGroup.map { "Automatisch · " + $0.rawValue } ?? "Automatisch")
                .tag(Decoder.ManualGroup?.none)
            ForEach(orderedMethods.filter { $0 != suggestedGroup }) { method in
                Text(method.rawValue).tag(Optional(method))
            }
        }.pickerStyle(.menu).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .accessibilityIdentifier("key-method")
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if allowsMethodPicker { methodPicker }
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
                        Text("Der Schlüssel oder der lesbare Text passt zu diesem Verfahren. Das ist kein Nachweis.")
                            .font(.footnote).foregroundStyle(Color.quiet)
                        if reading?.id != suggestion.id {
                            Button("Vorgeschlagene Lesart anzeigen") {
                                selected = Decoder.ManualGroup(suggestion.id)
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
                    if let confirmation {
                        PrimaryAction(title: "Lesart bestätigen", icon: "checkmark") {
                            let method = Decoder.ManualGroup(reading.id)
                            let period: Int?
                            if case .bifid(let size) = reading.id { period = size } else { period = nil }
                            confirmation(reading, KeyInputDraft(value: key, method: method, period: period))
                        }.accessibilityIdentifier("confirm-key-reading")
                    }
                }
                Divider()
                DisclosureGroup("Ausgangstext") {
                    Text(source).font(.body.monospaced()).textSelection(.enabled)
                        .accessibilityIdentifier("key-source-text")
                }.accessibilityIdentifier("key-source-disclosure")
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(22)
        }
        .scrollDismissesKeyboard(.interactively)
        .task(id: key) {
            guard allowsMethodPicker, !isEmpty else { return }
            try? await Task.sleep(for: .milliseconds(180))
            guard !Task.isCancelled else { return }
            suggestion = recommendation()
        }
    }

    private var keyTitle: String {
        switch group {
        case .columnar: "Wort oder Spaltenfolge"
        case .autokey: "Startwort"
        case .none: "Schlüssel eingeben"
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
        if selected == nil && suggestion == nil && initial == nil {
            return "Gib den bekannten Schlüssel ein. Cipher prüft, welches Verfahren passt, und hält sich ohne klare Hinweise zurück."
        }
        return "Gib das Schlüsselwort ein. Erlaubt sind 1 bis 64 Buchstaben von A bis Z."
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

    private var blockLength: Int? {
        let digits = period.trimmingCharacters(in: .whitespacesAndNewlines)
        return digits.utf8.count <= 4 && digits.utf8.allSatisfy { (48...57).contains($0) } ? Int(digits) : nil
    }

    private func recommendation() -> Reading? {
        Decoder.keyedFormatSuggestion(source, key: key) ??
            Decoder.keyedSuggestion(source, key: key, period: selected == .bifid ? blockLength : nil)
    }

    private func apply() {
        focused = nil
        suggestion = allowsMethodPicker ? recommendation() : nil
        do {
            if let selected {
                reading = try Decoder.keyed(source, group: selected, key: key, period: blockLength)
            } else if let suggestion {
                reading = suggestion
            } else if let initial {
                reading = try Decoder.keyed(source, group: initial, key: key, period: blockLength)
            } else {
                reading = nil
                problem = "Kein Verfahren lässt sich mit diesem Schlüssel zuverlässig vorschlagen. Prüfe den Schlüssel oder wähle das Verfahren oben."
                return
            }
            problem = nil
        } catch {
            reading = nil
            problem = error.localizedDescription
        }
    }
}
