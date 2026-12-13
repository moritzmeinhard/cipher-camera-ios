import Foundation

/// Classical keyed 5×5 alphabet. Merge I/J before dropping repeated letters.
/// Keep this completely separate from the numeric Polybius and Tap Code readers.
struct KeywordSquare {
    private let letters: [UInt8]
    private let positions: [Int]

    init(_ key: String) throws {
        guard let word = Self.normalized(key), (1...64).contains(word.count) else {
            throw Decoder.KeyIssue.squareKey
        }
        var alphabet = [UInt8]()
        var index = Array(repeating: -1, count: 26)
        for letter in word + "ABCDEFGHIKLMNOPQRSTUVWXYZ".utf8 {
            let slot = Int(letter) - 65
            if index[slot] < 0 {
                index[slot] = alphabet.count
                alphabet.append(letter)
            }
        }
        letters = alphabet
        positions = index
    }

    private static func normalized(_ raw: String) -> [UInt8]? {
        var result = [UInt8]()
        for character in raw where !character.isWhitespace {
            guard let byte = character.asciiValue, character.isLetter else { return nil }
            let upper = byte >= 97 ? byte - 32 : byte
            result.append(upper == 74 ? 73 : upper)
        }
        return result
    }

    private func cells(_ source: String) throws -> [Int] {
        guard let text = Self.normalized(source), !text.isEmpty else { throw Decoder.KeyIssue.squareText }
        return text.map { positions[Int($0) - 65] }
    }

    func bifid(_ source: String, period: Int) throws -> String {
        guard (2...Decoder.limit).contains(period) else { throw Decoder.KeyIssue.period }
        let input = try cells(source)
        guard input.count >= 2 else { throw Decoder.KeyIssue.blockTooShort }
        var result = [UInt8]()
        for start in stride(from: 0, to: input.count, by: period) {
            let count = min(period, input.count - start)
            // Within each block the first half of the coordinate stream holds
            // all rows, the second all columns. The last block can be shorter.
            var coordinates = [Int]()
            coordinates.reserveCapacity(2 * count)
            for cell in input[start..<(start + count)] {
                coordinates.append(cell / 5)
                coordinates.append(cell % 5)
            }
            for i in 0..<count {
                result.append(letters[5 * coordinates[i] + coordinates[i + count]])
            }
        }
        return String(decoding: result, as: UTF8.self)
    }

    func playfair(_ source: String) throws -> String {
        let input = try cells(source)
        guard input.count.isMultiple(of: 2) else { throw Decoder.KeyIssue.incompletePair }
        var result = [UInt8]()
        for i in stride(from: 0, to: input.count, by: 2) {
            let a = input[i], b = input[i + 1]
            guard a != b else { throw Decoder.KeyIssue.doubleLetter(i / 2 + 1) }
            let rowA = a / 5, rowB = b / 5
            let colA = a % 5, colB = b % 5
            if rowA == rowB {
                result.append(letters[rowA * 5 + (colA + 4) % 5])
                result.append(letters[rowB * 5 + (colB + 4) % 5])
            } else if colA == colB {
                result.append(letters[(a + 20) % 25])
                result.append(letters[(b + 20) % 25])
            } else {
                result.append(letters[rowA * 5 + colB])
                result.append(letters[rowB * 5 + colA])
            }
        }
        // X and other filler letters are indistinguishable from literal text.
        return String(decoding: result, as: UTF8.self)
    }
}
