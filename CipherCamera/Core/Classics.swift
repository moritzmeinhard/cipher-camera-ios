import Foundation

extension Decoder {
    static func scytale(_ s: String, columns: Int) -> String? {
        guard (2...12).contains(columns) else { return nil }
        return readColumns(Array(s), order: Array(1...columns)).map { String($0) }
    }

    /// The order names the original columns, starting at 1, in the order they
    /// were emitted. The short last row belongs to the leftmost original columns.
    static func readColumns<T>(_ symbols: [T], order: [Int]) -> [T]? {
        let width = order.count
        guard (2...32).contains(width), width <= symbols.count else { return nil }
        let rows = symbols.count / width
        let extra = symbols.count % width
        var offsets = Array(repeating: -1, count: width)
        var next = 0
        for number in order {
            guard (1...width).contains(number), offsets[number - 1] == -1 else { return nil }
            offsets[number - 1] = next
            next += rows + (number <= extra ? 1 : 0)
        }
        return symbols.indices.map { symbols[offsets[$0 % width] + $0 / width] }
    }

    static func rot47(_ input: String) -> String? {
        guard input.utf8.allSatisfy({ (33...126).contains($0) || [9, 10, 13, 32].contains($0) })
        else { return nil }
        return String(decoding: input.utf8.map { byte in
            (33...126).contains(byte) ? UInt8((Int(byte) - 33 + 47) % 94 + 33) : byte
        }, as: UTF8.self)
    }

    static func affine(_ s: String, a: Int, b: Int) -> String {
        let inverse = (1..<26).first { $0 * a % 26 == 1 }!
        return String(
            decoding: s.utf8.map { byte -> UInt8 in
                let start: Int
                switch byte {
                case 65...90: start = 65
                case 97...122: start = 97
                default: return byte
                }
                return UInt8((Int(byte) - start + 26 - b) * inverse % 26 + start)
            }, as: UTF8.self)
    }

    static func rail(_ s: String, rows: Int) -> String {
        let chars = Array(s)
        let path = chars.indices.map { index in
            let offset = index % (2 * rows - 2)
            return min(offset, 2 * rows - 2 - offset)
        }
        var offsets = [0]
        for i in 0..<(rows - 1) { offsets.append(offsets[i] + path.filter { $0 == i }.count) }
        return String(
            path.map { row in
                defer { offsets[row] += 1 }
                return chars[offsets[row]]
            })
    }

    static func bacon(_ s: String) -> String? {
        let letters = s.uppercased().filter { !$0.isWhitespace }
        guard letters.count >= 10, letters.count.isMultiple(of: 5), letters.allSatisfy({ $0 == "A" || $0 == "B" })
        else { return nil }
        var value = 0
        var output = ""
        for (i, c) in letters.enumerated() {
            value = value * 2 + (c == "B" ? 1 : 0)
            if i % 5 == 4 {
                guard value < 26 else { return nil }
                output.append(Character(UnicodeScalar(65 + value)!))
                value = 0
            }
        }
        return output
    }

    static func square(_ s: String, tap: Bool) -> String? {
        let alphabet = Array(tap ? "ABCDEFGHIJLMNOPQRSTUVWXYZ" : "ABCDEFGHIKLMNOPQRSTUVWXYZ")
        var words = [String]()
        for group in s.split(whereSeparator: { $0 == "/" || $0.isNewline }) {
            var digits = [Int]()
            for part in group.split(whereSeparator: { $0.isWhitespace }) {
                if tap {
                    guard part.count <= 5, part.allSatisfy({ $0 == "." }) else { return nil }
                    digits.append(part.count)
                } else {
                    for char in part {
                        guard char.isASCII, let d = char.wholeNumberValue, (1...5).contains(d) else { return nil }
                        digits.append(d)
                    }
                }
            }
            guard digits.count.isMultiple(of: 2) else { return nil }
            var output = ""
            for i in stride(from: 0, to: digits.count, by: 2) {
                output.append(alphabet[(digits[i] - 1) * 5 + digits[i + 1] - 1])
            }
            if !output.isEmpty { words.append(output) }
        }
        return words.isEmpty ? nil : words.joined(separator: " ")
    }
}
