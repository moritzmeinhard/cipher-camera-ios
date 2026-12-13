import Foundation

extension Decoder {
    static func canUseKeyword(_ source: String) -> Bool {
        source.utf8.count <= limit && source.contains { $0.isASCII && $0.isLetter }
    }

    struct KeyHint {
        let group: ManualGroup
        let explanation: String
    }

    /// A shape hint may preselect a method. It never creates or ranks a reading.
    static func keyHint(for source: String, report: Report) -> KeyHint? {
        guard source.utf8.count <= limit, report.status == .unknown || report.status == .ambiguous else {
            return nil
        }
        let pairs = source.split(whereSeparator: \.isWhitespace)
        guard pairs.count >= 5, pairs.allSatisfy({ pair in
            guard pair.utf8.count == 2, pair.allSatisfy({ $0.isASCII && $0.isLetter }) else { return false }
            let upper = pair.uppercased()
            return !upper.contains("J") && upper.first != upper.last
        }), Set(pairs).count >= 4 else { return nil }
        return KeyHint(group: .playfair, explanation: "Die Buchstabenpaare könnten zu Playfair passen.")
    }

    /// Try only the supplied key across supported methods. Never claim that it
    /// proves the method, never guess a Bifid period, and abstain on ties.
    static func keyedSuggestion(_ source: String, key: String, period: Int? = nil) -> Reading? {
        guard source.utf8.count <= 640, !key.isEmpty else { return nil }
        let scored: [(reading: Reading, evidence: Int)] = ManualGroup.allCases.compactMap { group in
            guard group.needsKey,
                  let reading = try? keyed(source, group: group, key: key, period: period),
                  let evidence = Language.keyedEvidence(reading.text) else { return nil }
            return (reading, evidence)
        }.sorted { $0.evidence > $1.evidence }
        guard let best = scored.first,
              scored.count < 2 || best.evidence - scored[1].evidence >= 8 else { return nil }
        return best.reading
    }

    /// The spelling of a key establishes compatibility, not the original cipher.
    /// A valid explicit permutation is specific to the supported columnar method.
    static func keyedFormatSuggestion(_ source: String, key: String) -> Reading? {
        let compact = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard compact.first?.isNumber == true,
              compact.allSatisfy({ ($0.isASCII && $0.isNumber) || $0.isWhitespace || $0 == "," })
        else { return nil }
        return try? keyed(source, group: .columnar, key: key)
    }

    enum KeyIssue: LocalizedError {
        case keyword, noLetters, tooLong, wrongMethod
        case columnKey, order, tooManyColumns
        case squareKey, squareText, incompletePair, doubleLetter(Int)
        case period, blockTooShort

        var errorDescription: String? {
            switch self {
            case .keyword: return "Verwende 1 bis 64 Buchstaben von A bis Z, ohne Leerzeichen."
            case .noLetters: return "Im Ausgangstext fehlt ein Buchstabe von A bis Z."
            case .tooLong: return "Kürze den Ausgangstext auf höchstens 4.096 UTF-8-Bytes."
            case .wrongMethod: return "Dieses Verfahren braucht kein Schlüsselwort."
            case .columnKey: return "Gib 2 bis 32 Buchstaben von A bis Z oder eine Spaltenfolge ein."
            case .order: return "Nenne jede Spalte ab 1 genau einmal, zum Beispiel 3 1 4 2."
            case .tooManyColumns: return "Es gibt mehr Spalten als Zeichen im Text."
            case .squareKey: return "Gib ein Schlüsselwort mit 1 bis 64 Buchstaben von A bis Z ein. Leerzeichen sind erlaubt."
            case .squareText: return "Der Ausgangstext darf nur A bis Z und Leerraum enthalten."
            case .period: return "Gib eine Periode von 2 bis 4.096 Buchstaben ein."
            case .blockTooShort: return "Bifid benötigt mindestens zwei Buchstaben im Ausgangstext."
            case .incompletePair: return "Das letzte Zeichen hat keinen Partner. Prüfe den Ausgangstext."
            case .doubleLetter(let n): return "Paar \(n) enthält zweimal denselben Buchstaben. I und J zählen als ein Zeichen."
            }
        }
    }

    /// A word is sorted alphabetically, breaking ties by original position.
    /// A numeric entry is the explicit read order, not a rank per column.
    private static func columnOrder(_ key: String) throws -> [Int] {
        if key.allSatisfy({ $0.isASCII && $0.isLetter }) {
            guard (2...32).contains(key.utf8.count) else { throw KeyIssue.columnKey }
            let letters = Array(key.uppercased().utf8)
            return letters.indices.sorted { (letters[$0], $0) < (letters[$1], $1) }.map { $0 + 1 }
        }
        var order = [Int]()
        if key.utf8.allSatisfy({ (48...57).contains($0) }) {
            guard (2...9).contains(key.utf8.count) else { throw KeyIssue.order }
            order = key.utf8.map { Int($0 - 48) }
        } else {
            for field in key.split(separator: ",", omittingEmptySubsequences: false) {
                let numbers = field.split(whereSeparator: \.isWhitespace)
                guard !numbers.isEmpty else { throw KeyIssue.order }
                for part in numbers {
                    guard part.utf8.count <= 2, part.utf8.allSatisfy({ (48...57).contains($0) }),
                          let value = Int(part) else { throw KeyIssue.columnKey }
                    order.append(value)
                }
            }
        }
        guard (2...32).contains(order.count), order.sorted() == Array(1...order.count) else {
            throw KeyIssue.order
        }
        return order
    }

    /// The user supplies a puzzle key. A calculation with that key is never
    /// evidence of plausibility and does not participate in automatic ranking.
    static func keyed(
        _ source: String, group: ManualGroup, key: String, period: Int? = nil
    ) throws -> Reading {
        guard source.utf8.count <= limit else { throw KeyIssue.tooLong }
        guard key.utf8.count <= limit else { throw KeyIssue.keyword }
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        func reading(_ method: CipherMethod, _ text: String) -> Reading {
            Reading(id: method, text: text, reason: "Lesart mit eingegebenem Schlüssel")
        }
        if group == .bifid {
            let square = try KeywordSquare(trimmed)
            guard let period else { throw KeyIssue.period }
            return try reading(.bifid(period), square.bifid(source, period: period))
        }
        if group == .playfair {
            return try reading(.playfair, KeywordSquare(trimmed).playfair(source))
        }
        if group == .columnar {
            let order = try columnOrder(trimmed)
            let symbols = source.filter { !$0.isWhitespace }
            guard let text = readColumns(Array(symbols), order: order) else { throw KeyIssue.tooManyColumns }
            return reading(.columnar, String(text))
        }
        guard (1...64).contains(trimmed.utf8.count), trimmed.allSatisfy({ $0.isASCII && $0.isLetter })
        else { throw KeyIssue.keyword }
        let keyword = trimmed.uppercased()
        let method: CipherMethod
        switch group {
        case .vigenere: method = .vigenere
        case .beaufort: method = .beaufort
        case .autokey: method = .autokey
        default: throw KeyIssue.wrongMethod
        }

        var shifts = keyword.utf8.map { Int($0) - 65 }
        var position = 0
        var output = ""
        output.reserveCapacity(source.utf8.count)
        for character in source {
            guard let byte = character.asciiValue, character.isLetter else {
                output.append(character)
                continue
            }
            let start = byte < 97 ? 65 : 97
            let cipher = Int(byte) - start
            let slot = position % shifts.count
            let shift = shifts[slot]
            let difference = group == .beaufort ? shift - cipher : cipher - shift
            let plain = (difference + 26) % 26
            output.append(Character(UnicodeScalar(UInt8(start + plain))))
            // Plaintext Autokey consumes the primer once. Reuse its slots as
            // a FIFO of decrypted letters, skipping punctuation in both streams.
            if group == .autokey { shifts[slot] = plain }
            position += 1
        }
        guard position > 0 else { throw KeyIssue.noLetters }
        return reading(method, output)
    }
}
