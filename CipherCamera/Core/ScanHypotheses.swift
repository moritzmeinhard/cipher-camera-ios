import Foundation

enum ScanHypotheses {
    enum Evidence: Int {
        case primary = 0, vision = 1, digitGeometry = 2, ink = 3
    }

    struct Hypothesis {
        let text: String
        let evidence: Evidence
        var hint = 0
    }

    struct Decision {
        let selected: String
        let alternatives: [String]
        let needsReview: Bool
    }

    struct Digit: Equatable {
        let value: Character
        let minX: Double
        let maxX: Double
    }

    /// Return variants only where the image contains an actual gap; don't try arbitrary
    /// splits of 12, 21 or years. Insertions are tested independently of factual OCR.
    static func spacedNumbers(_ glyphs: [Digit]) -> [String] {
        let allowed = CharacterSet(charactersIn: "0123456789 /,-\t")
        guard glyphs.count <= 200,
              glyphs.filter({ $0.value.isNumber }).count >= 3,
              glyphs.allSatisfy({ $0.value.unicodeScalars.count == 1 && $0.value.unicodeScalars.allSatisfy(allowed.contains) })
        else { return [] }
        let widths = glyphs.filter { $0.value.isNumber }.map { $0.maxX - $0.minX }
            .filter { $0 > 0 }.sorted()
        guard !widths.isEmpty else { return [] }
        let width = widths[widths.count / 2]
        let original = String(glyphs.map(\.value))
        var variants = Set<String>()
        return [0.46, 0.72, 1.0].compactMap { factor in
            var value = ""
            var previous: Digit?
            for glyph in glyphs {
                if let p = previous, p.value.isNumber, glyph.value.isNumber,
                   glyph.minX - p.maxX >= width * factor { value.append(" ") }
                value.append(glyph.value)
                previous = glyph
            }
            guard value != original, variants.insert(value).inserted else { return nil }
            return value
        }
    }

    static func select(primary: String, candidates: [Hypothesis], uncertain: Bool) -> Decision {
        var seen = Set<String>()
        var unique: [Hypothesis] = []
        for candidate in [Hypothesis(text: primary, evidence: .primary)] + candidates.prefix(12) {
            let text = candidate.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty, text.utf8.count <= Decoder.limit, seen.insert(text).inserted else { continue }
            unique.append(Hypothesis(text: text, evidence: candidate.evidence, hint: candidate.hint))
        }
        let fallback = unique.first { $0.evidence == .primary || $0.evidence == .vision }?.text ?? primary
        var possible: [(hypothesis: Hypothesis, plaintext: String, score: Int)] = []
        for h in unique {
            if Task.isCancelled { break }
            let report = Decoder.analyze(h.text)
            let accepted = report.status == .plausible
            // Ordinary clear text is valid OCR too. A transformed variant should not replace it.
            if report.status == .readable, h.evidence == .primary {
                return result(fallback, choices: unique, uncertain: uncertain)
            }
            guard accepted, let answer = report.suggestions.first else { continue }
            if h.evidence == .ink && answer.id != .morse { continue }
            if h.evidence == .digitGeometry && answer.id != .numbers { continue }
            let language = Language.sample(answer.text)
            possible.append((h, answer.text, language.score + h.hint + (h.evidence == .primary ? 8 : 0)))
        }
        // If the direct OCR already decoded well, don't replace it with a merely more common phrase.
        if possible.contains(where: { $0.hypothesis.evidence == .primary }) {
            return result(primary, choices: unique, uncertain: uncertain)
        }
        possible.sort { $0.score > $1.score }
        if let best = possible.first {
            let conflicting = possible.dropFirst().first { $0.plaintext != best.plaintext }
            if conflicting.map({ best.score - $0.score >= 8 }) ?? true {
                return result(best.hypothesis.text, choices: unique, uncertain: uncertain || best.hypothesis.text != primary)
            }
        }
        return result(fallback, choices: unique, uncertain: uncertain || !possible.isEmpty)
    }

    private static func result(_ selected: String, choices: [Hypothesis], uncertain: Bool) -> Decision {
        Decision(selected: selected, alternatives: Array(choices.map(\.text).filter { $0 != selected }.prefix(5)),
                 needsReview: uncertain)
    }
}
