import CoreGraphics
import Foundation

/// A close photo of one or two lines may leave no paper outside the writing.
/// Supply that margin and re-sample the *same* ink at a few different scales
/// in one Vision request. The readings are correlated, not confidence scores.
enum FramedText {
    struct Choice {
        let text: String
        let alternative: String?
        let uncertain: Bool
    }

    private static let widths: [CGFloat] = [1, 0.87, 1.20, 1, 1, 1]
    static let count = widths.count
    private static let limit = 140

    static func shouldCheck(_ image: CGImage, regions: [TextQuad], reading: String) -> Bool {
        guard image.height >= 14, image.width >= 90, regions.count <= 8,
              image.width >= image.height * 2, image.width <= image.height * 36,
              reading.utf8.count <= 2 * limit, reading.count <= limit,
              reading.filter({ $0.isNewline }).count < 3 else { return false }
        if regions.isEmpty { return true }
        return reading.filter(\.isLetter).count >= 3 && regions.contains {
            $0.pixelHeight(in: image) >= CGFloat(image.height) * 0.20 && $0.tr.x > $0.tl.x
        }
    }

    static func sheet(_ image: CGImage) -> CGImage? {
        let w = CGFloat(image.width), h = CGFloat(image.height)
        let scale = min(1450 / w, 128 / h, max(0.55, 92 / h))
        let scaledWidth = floor(w * scale), scaledHeight = floor(h * scale)
        guard scaledWidth >= 48, scaledHeight >= 12 else { return nil }
        let pitch = Int(scaledHeight * 1.48) + 70
        let width = Int(scaledWidth * 1.22) + 180
        let height = pitch * count
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                                      bitmapInfo: CGImageAlphaInfo.none.rawValue),
              let pixels = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.interpolationQuality = .high
        for (i, ratio) in widths.enumerated() {
            if Task.isCancelled { return nil }
            let length = scaledWidth * ratio
            context.saveGState()
            context.translateBy(x: CGFloat(width) / 2, y: CGFloat(height - i * pitch) - CGFloat(pitch) / 2)
            if i == 3 { context.concatenate(CGAffineTransform(a: 1, b: 0, c: -0.20, d: 1, tx: 0, ty: 0)) }
            context.draw(image, in: CGRect(x: -length / 2, y: -scaledHeight / 2, width: length, height: scaledHeight))
            context.restoreGState()
        }
        // Contrast expansion on the two identical last rows. A 3x3 mean on the
        // final copy softens jagged edges in low-resolution pen strokes.
        let left = (width - Int(scaledWidth)) / 2
        let top = (count - 2) * pitch + (pitch - Int(scaledHeight)) / 2
        let rows = top..<(top + Int(scaledHeight)), columns = left..<(left + Int(scaledWidth))
        var histogram = [Int](repeating: 0, count: 256)
        for y in rows {
            for x in columns { histogram[Int(pixels[y * width + x])] += 1 }
        }
        func quantile(_ q: CGFloat) -> Int {
            let rank = Int(scaledWidth * scaledHeight * q)
            var seen = 0
            for i in histogram.indices {
                seen += histogram[i]
                if seen > rank { return i }
            }
            return 255
        }
        let ink = quantile(0.018), range = max(15, quantile(0.84) - ink)
        for y in rows {
            for x in columns {
                let j = y * width + x
                var sum = 0
                for offset in -1...1 {
                    let k = j + offset * width
                    sum += Int(pixels[k - 1]) + Int(pixels[k]) + Int(pixels[k + 1])
                }
                pixels[j + pitch * width] = UInt8(clamping: (sum / 9 - ink) * 255 / range)
            }
        }
        for y in rows {
            for x in columns {
                let i = y * width + x
                pixels[i] = UInt8(clamping: (Int(pixels[i]) - ink) * 255 / range)
            }
        }
        return context.makeImage()
    }

    /// Pick one observed string that best agrees with the other observations.
    /// No spelling correction, dictionary score, or stitching characters from
    /// unrelated words. An equal score always favours the original.
    static func choose(_ source: String, readings: [String]) -> Choice {
        let unchanged = Choice(text: source, alternative: nil, uncertain: false)
        guard source.count <= limit, readings.count == count else { return unchanged }
        let useful = readings.filter { text in
            text.count <= limit && text.filter({ $0.isLetter || $0.isNumber }).count >= 3
        }
        guard useful.count >= 3, useful.contains(where: { $0 != source }) else { return unchanged }
        var unique: [String] = source.isEmpty ? [] : [source]
        for text in useful where !unique.contains(text) { unique.append(text) }
        let glyphs = unique.map { Array($0) }
        var costs = Array(repeating: 0, count: unique.count)
        let support = unique.map { text in useful.filter { $0 == text }.count }
        for i in unique.indices {
            if Task.isCancelled { return unchanged }
            for j in unique.indices where j > i {
                let d = distance(glyphs[i], glyphs[j])
                costs[i] += d * support[j]
                costs[j] += d * (support[i] + (unique[i] == source ? 2 : 0))
            }
        }
        let best = unique.indices.min { costs[$0] < costs[$1] } ?? 0
        let candidate = unique[best]
        if source.isEmpty {
            guard support[best] >= 2, candidate.filter(\.isLetter).count >= 3 else { return unchanged }
            return Choice(text: candidate, alternative: nil, uncertain: true)
        }
        let rival = unique.indices.dropFirst().filter { support[$0] >= 2 }.min { costs[$0] < costs[$1] }
        let uncertain = (useful.count - support[0]) * 2 >= useful.count
        let keep = Choice(text: source, alternative: rival.map { unique[$0] }, uncertain: uncertain || rival != nil)
        guard best != 0, costs[best] + 2 <= costs[0], candidate.count * 4 >= source.count * 3,
              source.count >= 10 || candidate.count > source.count + 1 || support[best] >= max(3, useful.count - 1),
              candidate.filter(\.isNewline).count >= source.filter(\.isNewline).count || support[best] >= 3
        else { return keep }
        if candidate.count == source.count {
            for (a, b) in zip(source, candidate) where a != b {
                if ["O0o", "I1l|"].contains(where: { $0.contains(a) && $0.contains(b) }) { return keep }
            }
        }
        return Choice(text: candidate, alternative: source, uncertain: true)
    }

    private static func distance(_ a: [Character], _ b: [Character]) -> Int {
        var row = Array(0...b.count)
        for (i, x) in a.enumerated() {
            var diagonal = row[0]
            row[0] = i + 1
            for (j, y) in b.enumerated() {
                let above = row[j + 1]
                row[j + 1] = min(row[j] + 1, above + 1, diagonal + (x == y ? 0 : 1))
                diagonal = above
            }
        }
        return row[b.count]
    }
}
