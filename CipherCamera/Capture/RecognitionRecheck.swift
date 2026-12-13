import CoreGraphics
import Foundation

/// A second look at a few difficult lines. Multiple renderings share one Vision
/// request. They are correlated observations, not independent confidence scores.
enum LineRecheck {
    static let count = 4
    static let step = 108
    static let margin = 24

    static func sheet(_ strips: [TextStrip]) -> CGImage? {
        guard (1...3).contains(strips.count), let widest = strips.map(\.width).max(),
              widest <= 1800 else { return nil }
        let width = widest + 96, height = strips.count * count * step + margin * 2
        var output = [UInt8](repeating: 255, count: width * height)
        for (i, strip) in strips.enumerated() {
            if Task.isCancelled { return nil }
            let w = strip.width, h = strip.height
            let xOffset = (width - w) / 2
            let yOffset = margin + i * count * step + (step - h) / 2
            // Percentile clipping rather than min/max keeps individual dust specks
            // from setting the black level. The last row uses the local paper level.
            var histogram = [Int](repeating: 0, count: 256)
            for pixel in strip.gray { histogram[Int(pixel)] += 1 }
            func quantile(_ rank: Int) -> Int {
                var accumulated = 0
                for level in histogram.indices {
                    accumulated += histogram[level]
                    if accumulated > rank { return level }
                }
                return 255
            }
            let ink = quantile(strip.gray.count / 32), paper = quantile(strip.gray.count * 9 / 10)
            let spread = max(paper - ink, 12)
            for x in 0..<w {
                var local = 0
                for y in 0..<h { local = max(local, Int(strip.gray[y * w + x])) }
                let scale = max(14, spread * local / max(paper, 1))
                for y in 7..<(h - 7) {
                    let offset = (yOffset + y) * width + xOffset + x
                    let v = Int(strip.gray[y * w + x])
                    var sum = 0
                    for row in (y - 1)...(y + 1) {
                        let j = row * w
                        sum += Int(strip.gray[j + max(0, x - 1)])
                        sum += Int(strip.gray[j + x])
                        sum += Int(strip.gray[j + min(w - 1, x + 1)])
                    }
                    output[offset] = UInt8(v)
                    output[offset + step * width] = UInt8(clamping: (v - ink) * 255 / spread)
                    output[offset + step * width * 2] = UInt8(clamping: (sum / 9 - ink) * 255 / spread)
                    output[offset + step * width * 3] = UInt8(clamping: 255 - (local - v) * 280 / scale)
                }
            }
        }
        guard let provider = CGDataProvider(data: Data(output) as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: width,
                       space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: 0),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    /// Retain the source characters when the readings agree only about letter
    /// spacing. Digits always need a physical gap in the original line.
    static func consensus(_ source: String, readings: [String], reversed: Bool) -> String? {
        guard readings.count == count, let first = readings.first else { return nil }
        let original = Array(source.filter { !$0.isWhitespace })
        guard original.count >= 3, original.count <= 100 else { return nil }
        if first != source, !first.isEmpty, readings.allSatisfy({ $0 == first }) {
            let other = Array(first.filter { !$0.isWhitespace })
            if other == original + ["."] && first == source + "." { return first }
            if original.count == other.count {
                let differences = original.indices.filter { original[$0] != other[$0] }
                if differences.count == 1, let k = differences.first {
                    // A font may draw these alike even after resampling. Preserve the observed
                    // symbol rather than turning a letter into a number on a second look.
                    if ["1Il|", "O0o"].contains(where: { $0.contains(original[k]) && $0.contains(other[k]) }) {
                        return nil
                    }
                }
                if differences.count == 1, let k = differences.first,
                   (other[k].isLetter || other[k].isNumber), (original[k].isLetter || original[k].isNumber),
                   !(other[k].isNumber && original[k].isNumber) {
                    var i = 0
                    return String(source.map { c in
                        guard !c.isWhitespace else { return c }
                        defer { i += 1 }
                        return other[i]
                    })
                }
            }
            if reversed, original.count >= 6, other.count >= original.count - 1,
               !original.allSatisfy(\.isNumber),
               other.count <= original.count + 3, other.allSatisfy({ $0.isLetter || $0.isNumber }),
               original.allSatisfy({ $0.isLetter || $0.isNumber }) {
                return first
            }
        }
        guard original.allSatisfy(\.isLetter) else { return nil }
        var votes = [Int](repeating: 0, count: original.count)
        for reading in readings {
            let glyphs = Array(reading.filter { !$0.isWhitespace })
            guard glyphs.count == original.count,
                  zip(glyphs, original).filter({ $0 != $1 }).count <= 1 else { continue }
            var i = 0
            var gaps = Set<Int>()
            for c in reading {
                if c.isWhitespace { gaps.insert(i) } else { i += 1 }
            }
            for gap in gaps where gap > 0 && gap < votes.count { votes[gap] += 1 }
        }
        var rebuilt = "", i = 0
        for c in source {
            if !c.isWhitespace {
                if votes[i] >= 3, rebuilt.last?.isWhitespace == false { rebuilt.append(" ") }
                i += 1
            }
            rebuilt.append(c)
        }
        return rebuilt == source ? nil : rebuilt
    }
}

extension TextQuad {
    var centerY: CGFloat { (tl.y + bl.y + tr.y + br.y) / 4 }
    var isReversed: Bool { tr.x < tl.x && abs(tr.x - tl.x) > abs(tr.y - tl.y) }

    func pixelHeight(in image: CGImage) -> CGFloat {
        hypot((tl.x - bl.x) * CGFloat(image.width), (tl.y - bl.y) * CGFloat(image.height))
    }

    func needsRecheck(in image: CGImage) -> Bool {
        let w = CGFloat(image.width), h = CGFloat(image.height)
        let small = pixelHeight(in: image) < 27
        return small || isReversed || abs(tr.y - tl.y) * h > abs(tr.x - tl.x) * w * 0.24
    }
}

extension TextStrip {
    var unevenLighting: Bool {
        let edge = min(20, width / 4)
        guard edge >= 2 else { return false }
        let samples = 1..<(height - 1)
        let left = samples.map { gray[$0 * width + edge] }.sorted()
        let right = samples.map { gray[($0 + 1) * width - edge] }.sorted()
        let i = left.count * 9 / 10
        return abs(Int(left[i]) - Int(right[i])) > 38
    }
}
