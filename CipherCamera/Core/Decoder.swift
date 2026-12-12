import Foundation

enum CipherMethod: Hashable {
    case caesar(Int)
    case atbash, morse, numbers, hex, base64

    case affine(Int, Int)
    case rail(Int)
    case bacon, polybius, tap
    case scytale(Int), reversed, rot47

    var name: String {
        switch self {
        case .caesar(let n): return n == 13 ? "Cäsar −13 · ROT13" : "Cäsar −\(n)"
        case .atbash: return "Atbash"
        case .affine(let a, let b): return "Affine · a = \(a), b = \(b)"
        case .rail(let n): return "Rail Fence · \(n) Zeilen"
        case .scytale(let n): return "Skytale · \(n) Spalten"
        case .reversed: return "Rückwärtsschrift"
        case .rot47: return "ROT47"
        case .bacon: return "Bacon · 26 Buchstaben"
        case .polybius: return "Polybius · 5 × 5"
        case .tap: return "Tap Code · 5 × 5"
        case .morse: return "Morse"
        case .numbers: return "A1Z26"
        case .hex: return "Hex"
        case .base64: return "Base64"
        }
    }

    var category: String {
        switch self {
        case .caesar, .atbash, .rail, .affine, .bacon, .polybius, .scytale, .reversed, .rot47: return "Chiffre"
        default: return "Kodierung"
        }
    }

    var step: String {
        switch self {
        case .caesar(let n):
            return "Jeden Buchstaben im Alphabet A–Z um \(n) Stellen zurückschieben. Nach A folgt Z."
        case .affine(let a, let b): return "A = 0 bis Z = 25. Die Abbildung y = (\(a) × x + \(b)) mod 26 umkehren."
        case .rail(let rows):
            return
                "Auf \(rows) Zeilen verteilen, dann im Zickzack von oben nach unten und zurück lesen. Start oben, ohne Versatz."
        case .scytale(let n): return "Den Text auf \(n) Spalten verteilen, dann die Zeilen der Reihe nach lesen."
        case .reversed: return "Den gesamten Text von hinten nach vorn lesen."
        case .rot47: return "Druckbare ASCII-Zeichen um 47 Positionen verschieben. Leerzeichen bleiben erhalten."
        case .bacon:
            return
                "Fünfergruppen als Binärzahl lesen. A zählt als 0, B als 1. 00000 entspricht A, 11001 entspricht Z."
        case .polybius:
            return
                "Je zwei Ziffern als Zeile und Spalte lesen. Alphabet A–Z im Quadrat, I und J teilen ein Feld. Ausgabe als I."
        case .tap:
            return "Punkte je Gruppe zählen. Erst Zeile, dann Spalte. C und K teilen ein Feld. Ausgabe als C."
        case .atbash: return "Das Alphabet spiegeln. A wird zu Z, B zu Y und so weiter."
        case .morse: return "Leerzeichen trennen Zeichen, ein Schrägstrich oder eine neue Zeile trennt Wörter."
        case .numbers: return "Die Zahlen 1 bis 26 durch A bis Z ersetzen."
        case .hex: return "Je zwei Hexziffern als ein Byte lesen und als UTF-8 ausgeben."
        case .base64: return "Standard-Base64 prüfen und die dekodierten Bytes als UTF-8 lesen."
        }
    }
}

struct Reading: Identifiable, Equatable {
    let id: CipherMethod
    let text: String
    let reason: String
}

struct Report {
    enum Status { case empty, tooLong, short, readable, ambiguous, unknown, plausible, format }
    let status: Status
    var suggestions: [Reading] = []
    var rotations: [Reading] = []
}

enum Decoder {
    static let limit = 4096

    // Shift only ASCII letters. Preserve case, punctuation, digits and layout.
    static func transform(_ input: String, backwards shift: Int?) -> String {
        String(
            decoding: input.utf8.map { byte -> UInt8 in
                let start: UInt8
                switch byte {
                case 65...90: start = 65
                case 97...122: start = 97
                default: return byte
                }
                let index = Int(byte - start)
                let mapped = shift.map { (index + 26 - $0) % 26 } ?? (25 - index)
                return start + UInt8(mapped)
            }, as: UTF8.self)
    }

    static let morse = Dictionary(
        uniqueKeysWithValues: zip(
            (".- -... -.-. -.. . ..-. --. .... .. .--- -.- .-.. -- -. --- .--. --.- .-. ... - ..- ...- .-- -..- -.-- --.. "
                + "----- .---- ..--- ...-- ....- ..... -.... --... ---.. ----.").split(separator: " ").map(
                    String.init),
            Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")
        ))

    static func separated(_ input: String, numbers: Bool) -> String? {
        var count = 0
        var output = [String]()
        let words = input.split { $0 == "/" || $0.isNewline }
        for word in words {
            var result = ""
            for token in word.split(whereSeparator: { $0.isWhitespace || (numbers && ($0 == "-" || $0 == ",")) }) {
                if numbers {
                    guard token.count <= 2, token.allSatisfy({ $0.isASCII && $0.isNumber }),
                        let n = Int(token), (1...26).contains(n)
                    else { return nil }
                    result.append(Character(UnicodeScalar(64 + n)!))
                } else {
                    let normalized = String(token.map { char in
                        if "·•∙⋅".contains(char) { return Character(".") }
                        if "−–—‐‑".contains(char) { return Character("-") }
                        return char
                    })
                    guard let ch = morse[normalized] else { return nil }
                    result.append(ch)
                }
                count += 1
            }
            if !result.isEmpty { output.append(result) }
        }
        return count >= 2 ? output.joined(separator: " ") : nil
    }

    static func printable(_ data: Data) -> String? {
        guard let s = String(data: data, encoding: .utf8),
            !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            s.unicodeScalars.allSatisfy({
                "\n\r\t".unicodeScalars.contains($0) || !CharacterSet.controlCharacters.contains($0)
            })
        else { return nil }
        return s
    }

    static func hex(_ s: String) -> String? {
        var bytes = Data()
        for part in s.split(whereSeparator: { $0.isWhitespace }) {
            guard part.utf8.count.isMultiple(of: 2), part.allSatisfy({ $0.isASCII && $0.isHexDigit }) else {
                return nil
            }
            var i = part.startIndex
            while i < part.endIndex {
                let j = part.index(i, offsetBy: 2)
                guard let byte = UInt8(part[i..<j], radix: 16) else { return nil }
                bytes.append(byte)
                i = j
            }
        }
        return printable(bytes)
    }

    static func base64(_ s: String) -> String? {
        guard s.utf8.count.isMultiple(of: 4), let data = Data(base64Encoded: s),
            data.base64EncodedString() == s
        else { return nil }
        return printable(data)
    }

    enum ManualGroup: String, CaseIterable, Identifiable {
        case caesar = "Cäsar", affine = "Affine", rail = "Rail Fence", scytale = "Skytale"
        case atbash = "Atbash", reversed = "Rückwärtsschrift", rot47 = "ROT47"
        case bacon = "Bacon", polybius = "Polybius", tap = "Tap Code"
        case morse = "Morse", numbers = "A1Z26", hex = "Hex", base64 = "Base64"
        var id: String { rawValue }
        init(_ method: CipherMethod) {
            switch method {
            case .caesar: self = .caesar
            case .affine: self = .affine
            case .rail: self = .rail
            case .scytale: self = .scytale
            case .atbash: self = .atbash
            case .reversed: self = .reversed
            case .rot47: self = .rot47
            case .bacon: self = .bacon
            case .polybius: self = .polybius
            case .tap: self = .tap
            case .morse: self = .morse
            case .numbers: self = .numbers
            case .hex: self = .hex
            case .base64: self = .base64
            }
        }
        var hasVariants: Bool { [.caesar, .scytale, .rail, .affine].contains(self) }
    }

    static let affineFactors = [3, 5, 7, 9, 11, 15, 17, 19, 21, 23, 25]

    static func manual(_ source: String, group: ManualGroup) -> [Reading] {
        let s = source.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty, s.utf8.count <= limit else { return [] }
        let compact = s.filter { !$0.isWhitespace }
        var list: [Reading] = []
        func add(_ method: CipherMethod, _ result: String?) {
            if let result, result != s {
                list.append(Reading(id: method, text: result, reason: "Manuelle Prüfung"))
            }
        }
        switch group {
        case .caesar:
            for n in 1...25 { add(.caesar(n), transform(s, backwards: n)) }
        case .affine:
            for a in affineFactors {
                for b in 0..<26 where !(a == 25 && b == 25) { add(.affine(a, b), affine(s, a: a, b: b)) }
            }
        case .rail:
            for n in 2...6 where n < compact.count { add(.rail(n), rail(compact, rows: n)) }
        case .scytale:
            for n in 2...12 where n < compact.count { add(.scytale(n), scytale(compact, columns: n)) }
        case .atbash: add(.atbash, transform(s, backwards: nil))
        case .reversed: add(.reversed, String(s.reversed()))
        case .rot47: add(.rot47, rot47(s))
        case .morse: add(.morse, separated(s, numbers: false))
        case .numbers: add(.numbers, separated(s, numbers: true))
        case .bacon: add(.bacon, bacon(s))
        case .polybius: add(.polybius, square(s, tap: false))
        case .tap: add(.tap, square(s, tap: true))
        case .hex: add(.hex, hex(s))
        case .base64: add(.base64, base64(s))
        }
        return list
    }

    static func analyze(_ source: String) -> Report {
        guard source.utf8.count <= limit else { return Report(status: .tooLong) }
        let s = source.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return Report(status: .empty) }
        var rotations = [Reading]()
        let original = Language.sample(s)
        var ranked = [(reading: Reading, score: Int)]()
        var formats = [Reading]()
        func check(_ method: CipherMethod, _ output: String?) {
            guard let output, output != s else { return }
            let sample = Language.sample(output)
            let reading = Reading(id: method, text: output, reason: sample.reason)
            if sample.plausible {
                ranked.append((reading, sample.score))
            } else if (method.category == "Kodierung" || method == .polybius || method == .bacon)
                && output.filter({ !$0.isWhitespace }).count >= 3 && Set(output).count > 1
            {
                formats.append(
                    Reading(id: method, text: output, reason: "Format passt. Der Inhalt ist sprachlich unklar."))
            }
        }
        check(.hex, hex(s))
        check(.base64, base64(s))
        check(.numbers, separated(s, numbers: true))
        check(.morse, separated(s, numbers: false))
        check(.bacon, bacon(s))
        check(.polybius, square(s, tap: false))
        check(.tap, square(s, tap: true))
        if s.count >= 8 { check(.rot47, rot47(s)) }
        if s.utf8.contains(where: { (65...90).contains($0) || (97...122).contains($0) }) {
            for n in 1...25 {
                let output = transform(s, backwards: n)
                rotations.append(Reading(id: .caesar(n), text: output, reason: "Manuelle Prüfung"))
                check(.caesar(n), output)
            }
            check(.atbash, transform(s, backwards: nil))
            if original.count >= 8 { check(.reversed, String(s.reversed())) }
            if original.count >= 5 && s.filter({ !$0.isWhitespace }).count >= 5 {
                // a = 1 is Caesar, (25,25) is Atbash.
                for a in affineFactors {
                    if Task.isCancelled { return report(.unknown) }
                    for b in 0..<26 where !(a == 25 && b == 25) {
                        check(.affine(a, b), affine(s, a: a, b: b))
                    }
                }
                let compact = s.filter { !$0.isWhitespace }
                for n in 2...min(6, compact.count - 1) {
                    check(.rail(n), rail(compact, rows: n))
                }
                if compact.count >= 12, compact.count <= 160, compact.allSatisfy(\.isLetter) {
                    for n in 2...min(12, compact.count / 2) {
                        check(.scytale(n), scytale(compact, columns: n))
                    }
                }
            }
        }
        ranked.sort { $0.score > $1.score }
        var seen = Set<String>()
        ranked = ranked.filter { seen.insert($0.reading.text).inserted }
        func report(_ status: Report.Status, _ list: [Reading] = []) -> Report {
            Report(status: status, suggestions: Array(list.prefix(5)), rotations: rotations)
        }
        if original.plausible && original.score >= (ranked.first?.score ?? 0) - 2 { return report(.readable) }
        if let best = ranked.first {
            if ranked.count > 1 && best.score - ranked[1].score < 3 { return report(.ambiguous) }
            return report(
                .plausible, ranked.filter { best.score - $0.score <= max(4, best.score / 8) }.map(\.reading))
        }
        if formats.count > 1 { return report(.ambiguous) }
        if !formats.isEmpty { return report(.format, formats) }
        return report(original.count < 5 ? .short : .unknown)
    }
}
