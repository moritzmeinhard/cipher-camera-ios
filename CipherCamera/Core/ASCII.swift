import Foundation

extension Decoder {
    /// Only explicit decimal groups and complete 7- or 8-bit units. A comma must
    /// separate two nonempty fields. Never guess missing digits or split decimal runs.
    static func ascii(_ source: String) -> [(CipherMethod, String)] {
        guard source.utf8.count <= limit, let first = source.utf8.first, (48...57).contains(first) else {
            return []
        }
        var groups: [Substring] = []
        for field in source.split(separator: ",", omittingEmptySubsequences: false) {
            let parts = field.split(whereSeparator: \.isWhitespace)
            guard !parts.isEmpty else { return [] }
            groups.append(contentsOf: parts)
        }
        if groups.allSatisfy({ $0.utf8.count <= 3 }) {
            var bytes = Data()
            for group in groups {
                guard group.utf8.allSatisfy({ (48...57).contains($0) }),
                      let byte = UInt8(group), byte < 128 else { return [] }
                bytes.append(byte)
            }
            guard let text = printable(bytes) else { return [] }
            return [(.decimal, text)]
        }

        guard groups.allSatisfy({ $0.utf8.allSatisfy { $0 == 48 || $0 == 49 } }) else { return [] }
        return [7, 8].compactMap { width in
            var bytes = Data()
            for group in groups {
                guard group.utf8.count.isMultiple(of: width) else { return nil }
                var byte: UInt8 = 0
                for (i, bit) in group.utf8.enumerated() {
                    byte = (byte << 1) | (bit - 48)
                    if (i + 1).isMultiple(of: width) {
                        guard byte < 128 else { return nil }
                        bytes.append(byte)
                        byte = 0
                    }
                }
            }
            guard let text = printable(bytes) else { return nil }
            return (.binary(width), text)
        }
    }
}
