import Foundation

// Small, hand-written vocabularies. Scores are only used to order hypotheses.
enum Language {
    struct Sample {
        let count: Int
        let score: Int
        let plausible: Bool
        let reason: String
    }
    private static let words = Set(
        """
        der die das den dem des ein eine einer ich du sie wir ist sind war und oder am im in zu auf mit von nach an bei vor hinter unter neben zwischen zum zur aus nicht ein kein hier dort wo wenn dann es hat sich uns euch mich dich treffen wartet warten triff sehen
        finde suche geh gehe folge schau nimm lies öffne oeffne drehe weiter links rechts geradeaus nord norden sued süden sueden ost osten west westen oben unten nächste naechste letzte erste
        brief buch box tisch schublade rot rote roten warte bitte komme komm kommt bleiben geheimeingang angekommen lesen
        karte ziel punkt treffpunkt schatz versteck schlüssel schluessel tür tuer haus baum wald weg tor garten brunnen stein bruecke brücke wasser kirche park bahnhof turm uhr zeit morgen heute nacht geheim geheime geheimer geheimnis nachricht botschaft code rätsel raetsel test text klartext hallo welt dies dieser einfach beispiel liebe gruss guten tag danke
        the a an is at it in on of my your with by and or for from to into if then this that you are we have will meet go look turn find read take follow open left right north south east west under near behind beside next old tree door key map garden river bridge clock tower station house park treasure hidden secret message text hello world test puzzle code example quick brown fox jumps over lazy dog good morning night time here there red green blue black white yellow brown
        """.split(whereSeparator: { $0.isWhitespace }).map(String.init))
    private static let pairs = Set(
        "er en ch de ei ie in nd te ge es ne un st be he se it an au re ng th ed to of is at on or ar le ou ll al el ve li"
            .split(separator: " ").map(String.init))
    private static let triples = Set(
        "der die den ein ich sch che ung gen ten ent ver ter cht ste und ine ben nde ern the ing ion and you tha ere her for thi hat"
            .split(separator: " ").map(String.init))

    /// Conservative word evidence for comparing a small set of user-keyed outputs.
    /// No score for short strings or fragments justified only by letter frequency.
    static func keyedEvidence(_ text: String) -> Int? {
        let dictionary = words.union(["attack", "dawn", "gold", "stump", "hide", "flee", "discovered",
                                      "zurück", "zurueck", "signal", "bleib", "fenster"])
        let tokens = text.lowercased().split { !$0.isLetter }.map(String.init)
        let count = tokens.reduce(0) { $0 + $1.count }
        guard (10...512).contains(count) else { return nil }

        func partition(_ word: String) -> Int? {
            let letters = Array(word)
            if dictionary.contains(word) { return word.count >= 3 ? 1 : 0 }
            guard (8...96).contains(letters.count) else { return nil }
            var paths: [Int?] = Array(repeating: nil, count: letters.count + 1)
            paths[0] = 0
            for i in letters.indices {
                guard let matches = paths[i] else { continue }
                for n in 2...min(14, max(2, letters.count - i)) where i + n <= letters.count {
                    if dictionary.contains(String(letters[i..<(i + n)])) {
                        paths[i + n] = max(paths[i + n] ?? 0, matches + (n >= 3 ? 1 : 0))
                    }
                }
            }
            return paths.last ?? nil
        }

        var covered = 0
        var hits = 0
        for token in tokens {
            if let matches = partition(token) { covered += token.count; hits += matches }
        }
        guard hits >= 2, covered >= 10, covered * 5 >= count * 4 else { return nil }
        return covered * 3 + min(hits, 8)
    }

    static func sample(_ text: String) -> Sample {
        let tokens = text.lowercased().split { !$0.isLetter }.map(String.init)
        var examples = [String]()
        var letters = 0
        var hits = 0
        var matched = 0
        var pairsFound = 0
        var triplesFound = 0
        for word in tokens {
            let chars = Array(word)
            letters += chars.count
            if chars.count > 1 && words.contains(word) {
                matched += chars.count
                hits += 1
                if word.count >= 4, examples.count < 2, !examples.contains(word) { examples.append(word) }
            }
            // Transposition and Bacon often lose the spaces. Require full coverage.
            if (8...96).contains(chars.count), !words.contains(word) {
                var ends = [0]
                for i in 4...chars.count {
                    if ends.reversed().contains(where: { j in
                        (3...14).contains(i - j) && words.contains(String(chars[j..<i]))
                    }) {
                        ends.append(i)
                    }
                }
                if ends.last == chars.count {
                    matched += chars.count
                    hits += 2
                }
            }
            for i in chars.indices where i >= 1 {
                if pairs.contains(String(chars[(i - 1)...i])) { pairsFound += 1 }
                if i >= 2 && triples.contains(String(chars[(i - 2)...i])) { triplesFound += 1 }
            }
        }
        let score = matched * 3 + hits * 4 + pairsFound + triplesFound * 3
        let known = hits >= 1 && matched >= 5 && matched * 2 >= letters
        let pattern =
            letters >= 14 && triplesFound >= 2 && pairsFound * 3 >= letters && Set(text.lowercased()).count >= 7
        let plausible = letters >= 5 && (known || pattern) && letters * 2 >= text.count
        let reason: String
        if known && !examples.isEmpty {
            reason = "In der Wortliste gefunden ∙ " + examples.map { "„" + $0 + "“" }.joined(separator: ", ")
        } else if known {
            reason = "Die Wortfolge passt zur deutschen oder englischen Wortliste."
        } else {
            reason = "Häufige deutsche oder englische Buchstabenfolgen."
        }
        return Sample(count: letters, score: score, plausible: plausible, reason: reason)
    }
}
