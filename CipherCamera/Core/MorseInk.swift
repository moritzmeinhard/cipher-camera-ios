import Foundation

/// Shape-only reader for handwriting OCR usually discards as punctuation.
enum MorseInk {
    struct Candidate {
        let code: String
        let reading: String
        let score: Int
    }

    private struct Mark {
        let left: Int
        let right: Int
        let top: Int
        let bottom: Int
        let area: Int
        var width: Int { right - left + 1 }
        var height: Int { bottom - top + 1 }
        var x: Double { Double(left + right) * 0.5 }
        var y: Double { Double(top + bottom) * 0.5 }
    }

    /// The input is a bounded RGBA bitmap, in normal top-to-bottom order.
    static func read(rgba: [UInt8], width w: Int, height h: Int) -> [Candidate] {
        guard (32...1500).contains(w), (32...1500).contains(h), rgba.count == w * h * 4 else { return [] }
        let count = w * h
        var luminance = [UInt8](repeating: 0, count: count)
        var rowSum = [Int32](repeating: 0, count: (w + 1) * (h + 1))
        var chroma = [UInt8](repeating: 0, count: count)
        var colored = 0
        for y in 0..<h {
            var scan: Int32 = 0
            for x in 0..<w {
                let i = y * w + x, j = i * 4
                let r = Int(rgba[j]), g = Int(rgba[j + 1]), b = Int(rgba[j + 2])
                let light = (77 * r + 150 * g + 29 * b) >> 8
                luminance[i] = UInt8(light)
                scan += Int32(light)
                rowSum[(y + 1) * (w + 1) + x + 1] = rowSum[y * (w + 1) + x + 1] + scan
                // Blue/violet ink survives warm shadows, textured paper and a wood tabletop.
                if x > w / 30, x < w * 29 / 30, y > h / 35, y < h * 34 / 35, light < 239 {
                    let blue = max(0, b - max(r, g))
                    let violet = max(0, min(b, r) - g)
                    chroma[i] = UInt8(max(blue, violet))
                    if chroma[i] >= 12 { colored += 1 }
                }
            }
        }

        var combined = [String: Candidate]()
        var votes = [String: Int]()
        func check(_ mask: [UInt8]) {
            for c in decode(components(mask, width: w, height: h)) {
                if c.score > (combined[c.reading]?.score ?? Int.min) { combined[c.reading] = c }
                votes[c.reading, default: 0] += 1
            }
        }
        if colored >= 30 && colored * 9 < count {
            check(chroma.map { $0 >= 12 ? 1 : 0 })
            check(chroma.map { $0 >= 17 ? 1 : 0 })
        }
        if combined.values.contains(where: { $0.score >= 68 }) {
            return sorted(combined, votes)
        }

        let stride = w + 1
        let radius = max(9, min(w, h) / 35)
        for threshold in [18, 30] {
            var mask = [UInt8](repeating: 0, count: count)
            for y in (h / 35)..<(h - h / 35) {
                let top = max(0, y - radius), bottom = min(h, y + radius + 1)
                for x in (w / 30)..<(w - w / 30) {
                    let left = max(0, x - radius), right = min(w, x + radius + 1)
                    let sum = rowSum[bottom * stride + right] - rowSum[top * stride + right]
                        - rowSum[bottom * stride + left] + rowSum[top * stride + left]
                    let average = Int(sum) / ((right - left) * (bottom - top))
                    let index = y * w + x
                    if average >= 85, average - Int(luminance[index]) >= threshold { mask[index] = 1 }
                }
            }
            check(mask)
        }
        return sorted(combined, votes)
    }

    private static func sorted(_ candidates: [String: Candidate], _ votes: [String: Int]) -> [Candidate] {
        Array(candidates.values.map {
            Candidate(code: $0.code, reading: $0.reading, score: $0.score + 3 * (votes[$0.reading, default: 1] - 1))
        }.sorted { ($0.score, $0.reading) > ($1.score, $1.reading) }.prefix(5))
    }

    private static func components(_ mask: [UInt8], width w: Int, height h: Int) -> [Mark] {
        var mask = mask
        var marks: [Mark] = []
        var queue: [Int] = []
        let maxWidth = w / 8, maxHeight = h / 3
        let minimumArea = max(2, w * h / 320_000)
        for i in mask.indices where mask[i] != 0 {
            mask[i] = 0
            queue.removeAll(keepingCapacity: true)
            queue.append(i)
            var cursor = 0
            var left = i % w, right = left, top = i / w, bottom = top
            while cursor < queue.count {
                let j = queue[cursor]; cursor += 1
                let x = j % w, y = j / w
                left = min(left, x); right = max(right, x); top = min(top, y); bottom = max(bottom, y)
                for ny in max(0, y - 1)...min(h - 1, y + 1) {
                    let ri = ny * w
                    for nx in max(0, x - 1)...min(w - 1, x + 1) {
                        let next = ri + nx
                        if mask[next] != 0 { mask[next] = 0; queue.append(next) }
                    }
                }
            }
            if cursor >= minimumArea, right - left < maxWidth, bottom - top < maxHeight,
               left > 0, right < w - 1, top > 0, bottom < h - 1 {
                marks.append(Mark(left: left, right: right, top: top, bottom: bottom, area: cursor))
                if marks.count > 180 { return [] }
            }
        }
        return marks
    }

    private static func median(_ xs: [Double]) -> Double? {
        xs.isEmpty ? nil : xs.sorted()[xs.count / 2]
    }

    private static func decode(_ parts: [Mark]) -> [Candidate] {
        guard parts.count >= 10 else { return [] }
        let bars = parts.filter { $0.width >= 2 * $0.height && $0.width >= 5 }
        guard bars.count >= 3, let bar = median(bars.map { Double($0.width) }) else { return [] }
        let dots = parts.filter {
            Double($0.width) < 1.65 * Double($0.height) && Double($0.height) <= bar * 0.65
                && Double($0.width) <= bar * 0.68
        }
        guard dots.count >= 3 else { return [] }
        let marks = parts.compactMap { mark -> (Mark, Character)? in
            let w = Double(mark.width), h = Double(mark.height)
            if h > bar * 0.9, h > w * 1.25, h <= bar * 4.2,
               w >= h * 0.15 { return (mark, "/") }
            if h > bar * 0.76 || w > bar * 2.5 { return nil }
            if w >= h * 1.80 && w >= bar * 0.54 { return (mark, "-") }
            if w <= bar * 0.7 && h <= bar * 0.68 && w >= h * 0.4 { return (mark, ".") }
            return nil
        }
        guard marks.count >= 10, marks.count * 10 >= parts.count * 6 else { return [] }

        var unique: [String: Candidate] = [:]
        let gapFactors: [Double] = [0.83, 1.05, 1.27, 1.55, 1.92]
        for tilt in [-0.14, -0.07, 0, 0.045, 0.085, 0.135, 0.18] {
            let item = marks.map { (mark: $0.0, symbol: $0.1, y: $0.0.y - $0.0.x * tilt) }
            for rowScale in [0.78, 1.08, 1.28] {
                var rows: [[(mark: Mark, symbol: Character, y: Double)]] = []
                for item in item.sorted(by: { $0.y < $1.y }) {
                    if let k = rows.indices.last, item.y - rows[k][0].y <= max(6, bar * rowScale) {
                        rows[k].append(item)
                    } else { rows.append([item]) }
                }
                let used = rows.filter { $0.count >= 3 }
                guard !used.isEmpty, used.count <= 12, used.reduce(0, { $0 + $1.count }) >= marks.count - 2
                else { continue }
                let arranged = used.map { $0.sorted { $0.mark.x < $1.mark.x } }
                let hasSlashes = marks.contains { $0.1 == "/" }
                var regionalGaps: [Double] = []
                for row in arranged {
                    for (left, right) in zip(row, row.dropFirst()) where left.symbol != "/" && right.symbol != "/" {
                        regionalGaps.append(Double(right.mark.left - left.mark.right))
                    }
                }
                let gapThresholds = gapFactors.map { bar * $0 } + regionalGaps.filter { $0 >= bar * 0.75 && $0 < bar * 2.5 }.sorted().enumerated().compactMap { $0.offset.isMultiple(of: 4) ? $0.element + 0.5 : nil }
                for gapThreshold in gapThresholds {
                    var tokens: [String] = []
                    var token = ""
                    var edge: Int?
                    func flush() {
                        if !token.isEmpty { tokens.append(token); token = "" }
                    }
                    for row in arranged {
                        edge = nil
                        for (mark, symbol, _) in row {
                            if symbol == "/" {
                                flush()
                                if !tokens.isEmpty && tokens.last != "/" { tokens.append("/") }
                                edge = nil
                            } else {
                                if let prev = edge {
                                    let gap = Double(mark.left - prev)
                                    if gap > gapThreshold { flush() }
                                    if !hasSlashes && gap > gapThreshold * 2.75 && !tokens.isEmpty && tokens.last != "/" {
                                        tokens.append("/")
                                    }
                                }
                                token.append(symbol)
                                edge = mark.right
                            }
                        }
                        flush()
                        if !hasSlashes && !tokens.isEmpty && tokens.last != "/" { tokens.append("/") }
                    }
                    if tokens.last == "/" { tokens.removeLast() }
                    let groups = tokens.filter { $0 != "/" }
                    guard groups.count >= 5, groups.allSatisfy({ Decoder.morse[$0] != nil }) else { continue }
                    let code = tokens.joined(separator: " ")
                    guard let text = Decoder.separated(code, numbers: false) else { continue }
                    let language = Language.sample(text)
                    guard language.plausible else { continue }
                    let lengths = text.split(separator: " ").map(\.count)
                    guard lengths.filter({ $0 >= 3 }).count >= (lengths.count == 1 ? 1 : 2),
                          lengths.filter({ $0 <= 1 }).count <= 1 else { continue }
                    // If normal writing happens to resemble shapes, don't promote a few coincidental fragments.
                    let quality = language.score + groups.count - 12 * (marks.count - used.reduce(0, { $0 + $1.count }))
                    let candidate = Candidate(code: code, reading: text, score: quality)
                    if candidate.score > (unique[text]?.score ?? Int.min) { unique[text] = candidate }
                }
            }
        }
        return Array(unique.values.sorted { ($0.score, $0.reading) > ($1.score, $1.reading) }.prefix(5))
    }
}
