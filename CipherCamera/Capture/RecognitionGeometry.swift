import CoreGraphics
import Foundation

/// The four corners of a single Vision observation, in normalized, bottom-left coordinates.
struct TextQuad {
    let tl, tr, bl, br: CGPoint

    func mapped(to rect: CGRect) -> TextQuad {
        func convert(_ p: CGPoint) -> CGPoint {
            CGPoint(x: rect.minX + p.x * rect.width, y: rect.minY + p.y * rect.height)
        }
        return TextQuad(tl: convert(tl), tr: convert(tr), bl: convert(bl), br: convert(br))
    }
}

/// A single bounded luminance copy shared by the observations in a scan.
struct TextPlane {
    private let width, height: Int
    private let pixels: [UInt8]

    init?(_ image: CGImage) {
        let scale = min(1.0, 2400.0 / Double(max(image.width, image.height)))
        let w = Int(Double(image.width) * scale), h = Int(Double(image.height) * scale)
        guard min(w, h) >= 16 else { return nil }
        var values = [UInt8](repeating: 255, count: w * h)
        let success = values.withUnsafeMutableBytes { raw -> Bool in
            guard let dc = CGContext(data: raw.baseAddress, width: w, height: h,
                                     bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(),
                                     bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            dc.interpolationQuality = .high
            dc.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard success else { return nil }
        width = w
        height = h
        pixels = values
    }

    /// Deskew before measuring. Axis-aligned boxes would project tilted neighbours onto one another.
    func strip(_ quad: TextQuad) -> TextStrip? {
        func point(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x * CGFloat(width), y: (1 - p.y) * CGFloat(height)) }
        func length(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }
        let tl = point(quad.tl), tr = point(quad.tr), bl = point(quad.bl), br = point(quad.br)
        let h = (length(tl, bl) + length(tr, br)) / 2
        let w = (length(tl, tr) + length(bl, br)) / 2
        guard h >= 6, w >= 8, w / h <= 78 else { return nil }
        let core = Int((w * 48 / h).rounded())
        guard core >= 14 else { return nil }
        let columns = core + 48, rows = 72
        var gray = [UInt8](repeating: 255, count: columns * rows)
        for y in 0..<rows {
            let fy = (CGFloat(y) - 11.5) / 48
            let left = CGPoint(x: tl.x + fy * (bl.x - tl.x), y: tl.y + fy * (bl.y - tl.y))
            let right = CGPoint(x: tr.x + fy * (br.x - tr.x), y: tr.y + fy * (br.y - tr.y))
            for x in 0..<columns {
                let fx = (CGFloat(x) - 23.5) / CGFloat(core)
                let sx = Int(left.x + fx * (right.x - left.x))
                let sy = Int(left.y + fx * (right.y - left.y))
                guard (0..<width).contains(sx), (0..<height).contains(sy) else { continue }
                gray[y * columns + x] = pixels[sy * width + sx]
            }
        }
        return TextStrip(width: columns, height: rows, gray: gray)
    }
}

struct TextStrip {
    let width, height: Int
    let gray: [UInt8]

    struct Mark {
        let left, right, top, bottom, area: Int
        var width: Int { right - left + 1 }
        var height: Int { bottom - top + 1 }
        var center: Double { Double(right + left) * 0.5 }
    }

    func marks(slant: Double = 0) -> [Mark] {
        // Estimate paper and ink in a neighbourhood. A single global threshold fails in shadow.
        var paper = [Int](repeating: 0, count: width)
        var ink = [Int](repeating: 255, count: width)
        for x in 0..<width {
            for y in 0..<height {
                let value = Int(gray[y * width + x])
                paper[x] = max(paper[x], value)
                ink[x] = min(ink[x], value)
            }
        }
        var levels = [Int](repeating: 0, count: width)
        for x in 0..<width {
            let range = max(0, x - 18)...min(width - 1, x + 18)
            let base = min(paper[x] + 4, paper[range].max() ?? 255)
            let dark = ink[range].min() ?? 0
            levels[x] = base - max(13, (base - dark) * 41 / 100)
        }
        let stride = width + 1
        var integral = [Int](repeating: 0, count: stride * (height + 1))
        for y in 0..<height {
            var total = 0
            for x in 0..<width {
                total += Int(gray[y * width + x])
                integral[(y + 1) * stride + x + 1] = total + integral[y * stride + x + 1]
            }
        }
        var tops = [Int](repeating: height, count: width)
        var bottoms = [Int](repeating: -1, count: width)
        var count = [Int](repeating: 0, count: width)
        for y in 8..<(height - 8) {
            let dx = Int((Double(y - height / 2) * slant).rounded())
            for x in 0..<width where gray[y * width + x] < levels[x] {
                let l = max(0, x - 9), r = min(width, x + 10)
                let t = max(0, y - 9), b = min(height, y + 10)
                let total = integral[b * stride + r] + integral[t * stride + l]
                    - integral[t * stride + r] - integral[b * stride + l]
                let local = total / ((b - t) * (r - l))
                guard local - Int(gray[y * width + x]) >= max(7, (paper[x] - ink[x]) / 6) else { continue }
                let column = x + dx
                guard (0..<width).contains(column) else { continue }
                tops[column] = min(tops[column], y)
                bottoms[column] = y
                count[column] += 1
            }
        }
        var result: [Mark] = []
        var x = 0
        while x < width {
            guard count[x] >= 1 else { x += 1; continue }
            let start = x
            var top = height, bottom = 0, area = 0
            while x < width, count[x] >= 1 {
                top = min(top, tops[x])
                bottom = max(bottom, bottoms[x])
                area += count[x]
                x += 1
            }
            if area >= 4, x - start >= 2, bottom - top >= 1,
               bottom > 11, top < height - 11, x > 14, start < width - 14 {
                result.append(Mark(left: start, right: x - 1, top: top, bottom: bottom, area: area))
            }
        }
        return result
    }
}

extension TextStrip {
    /// Match one visible glyph to one character. Never use a language score to guess a split.
    func spaced(_ text: String) -> String? {
        let chars = Array(text.filter { !$0.isWhitespace })
        guard text.first?.isWhitespace == false, text.last?.isWhitespace == false,
              !text.contains("  "), (3...120).contains(chars.count),
              chars.filter({ $0.isNumber || $0.isLetter }).count >= 2 else { return nil }
        let visible = marks()
        guard visible.count >= 3 else { return nil }
        if chars.allSatisfy({ $0.isNumber || $0 == "/" }), visible.count == chars.count {
            return Self.separate(text, characters: chars, marks: visible)
        }
        return Self.punctuated(text, marks: visible)
    }

    private static func separate(_ text: String, characters: [Character], marks: [Mark]) -> String? {
        func median(_ values: [Double]) -> Double { values.isEmpty ? 0 : values.sorted()[values.count / 2] }
        let h = median(marks.map { Double($0.height) })
        guard h >= 22, marks.allSatisfy({ Double($0.height) >= h * 0.52 }) else { return nil }
        var original = Set<Int>()
        var index = 0
        for c in text {
            if c.isWhitespace { original.insert(index) } else { index += 1 }
        }
        let indices = 1..<marks.count
        let pitch = indices.map { marks[$0].center - marks[$0 - 1].center }
        var gaps = indices.map { Double(marks[$0].left - marks[$0 - 1].right - 1) }

        // A narrow 1 often occupies a full digit cell. Allow for its side bearings only
        // when the other digits have the consistent widths of a tabular face.
        let widths = characters.indices.filter { characters[$0] != "1" && characters[$0] != "/" }
            .map { Double(marks[$0].width) }
        let w = median(widths)
        let unadjusted = gaps
        if widths.count >= 3, (widths.max() ?? 0) - (widths.min() ?? 0) <= w * 0.20 {
            for i in characters.indices where characters[i] == "1" {
                let one = Double(marks[i].width)
                guard one >= w * 0.41, one < w else { continue }
                if i > 0 { gaps[i - 1] -= (w - one) * 0.36 }
                if i < gaps.count { gaps[i] -= (w - one) * 0.64 }
            }
        }

        if gaps.contains(where: { $0 < 0 }) { gaps = unadjusted }

        // Require two distinct populations of gaps. A uniformly tracked serial number
        // has no second population, even if it is printed with large spacing everywhere.
        let sorted = gaps.sorted()
        var boundary: Double?
        var best = 0.0
        for k in 1..<sorted.count {
            let jump = sorted[k] - sorted[k - 1]
            let small = sorted[k / 2], large = sorted[(k + sorted.count) / 2]
            // One unusually close pair alone cannot establish the spacing of a long line.
            if k == 1, sorted.count >= 5, small >= h * 0.20 { continue }
            guard jump >= max(4, h * 0.125), large >= h * 0.27, sorted[k] >= h * 0.24,
                  sorted[k - 1] <= h * 0.34, large >= small * 1.65, large - small >= h * 0.155,
                  k < sorted.count - 1 || (sorted[k] >= h * 0.47 && jump >= h * 0.21)
            else { continue }
            if jump > best { best = jump; boundary = sorted[k] }
        }
        guard let boundary else { return nil }
        var breaks = Set(indices.filter { gaps[$0 - 1] >= boundary })
        guard !breaks.isEmpty, original.isSubset(of: breaks) else { return nil }
        let existing = original.compactMap { gaps.indices.contains($0 - 1) ? gaps[$0 - 1] : nil }
        if existing.count >= 2 {
            let minimum = median(existing) * 0.83
            breaks = breaks.filter { original.contains($0) || gaps[$0 - 1] >= minimum }
        }
        // Reject spurious large edges around thin handwritten digits. Where the
        // centres show two clean pitches as well, both measurements must agree.
        let steps = pitch.sorted()
        if steps.last! - steps.first! < h * 0.85,
           let split = (1..<steps.count).first(where: {
            steps[$0] >= h * 1.08 && steps[$0 - 1] >= h * 0.65 && steps[$0] - steps[$0 - 1] >= h * 0.20
        }) {
            let wide = Set(indices.filter { pitch[$0 - 1] >= steps[split] })
            if wide.count >= 2, original.isSubset(of: wide) { breaks.formIntersection(wide) }
        }
        let added = breaks.subtracting(original)
        if added.isEmpty { return nil }
        if added.allSatisfy({ characters[$0 - 1] == "1" || characters[$0] == "1" }),
           !added.allSatisfy({ gaps[$0 - 1] >= h * 0.24 && gaps[$0 - 1] <= h * 0.35 && best >= h * 0.16 }) {
            let ordinary = indices.filter { !breaks.contains($0) }.map { pitch[$0 - 1] }
            guard median(added.map { pitch[$0 - 1] }) - median(ordinary) >= h * 0.24 else { return nil }
        }
        var result = ""
        for (i,c) in characters.enumerated() {
            if breaks.contains(i) { result.append(" ") }
            result.append(c)
        }
        return result
    }
}

extension TextStrip {
    /// Only small, isolated, baseline-level marks can supply a missing full stop.
    /// If the rest of the line cannot be aligned one-to-one, leave the OCR untouched.
    private static func punctuated(_ text: String, marks: [Mark]) -> String? {
        let tall = marks.filter { $0.height >= 20 }
        guard tall.count >= 2 else { return nil }
        let h = Double(tall.map(\.height).sorted()[tall.count / 2])
        let baseline = tall.map(\.bottom).sorted()[tall.count / 2]
        let dot = marks.map { mark in
            mark.width >= 2 && mark.height >= 2 && Double(mark.width) <= h * 0.34 &&
                Double(mark.height) <= h * 0.32 && mark.width <= mark.height * 2 &&
                mark.height <= mark.width * 2 && Double(abs(mark.bottom - baseline)) <= h * 0.19
        }
        let chars = Array(text.filter { !$0.isWhitespace })
        let periods = dot.filter { $0 }.count
        let inferred = periods - chars.filter { $0 == "." }.count
        guard (0...4).contains(inferred), marks.count == chars.count + inferred,
              inferred == 0 || periods >= 2 else { return nil }
        var original = Set<Int>()
        var k = 0
        for c in text {
            if c.isWhitespace { original.insert(k) } else { k += 1 }
        }
        var aligned: [Character] = []
        var boundaries = Set<Int>()
        k = 0
        for i in marks.indices {
            if dot[i] {
                guard i > 0 else { return nil }
                aligned.append(".")
                if k < chars.count && chars[k] == "." {
                    if original.contains(k) { boundaries.insert(i) }
                    k += 1
                }
            } else {
                guard k < chars.count, chars[k] != "." else { return nil }
                if original.contains(k) { boundaries.insert(i) }
                aligned.append(chars[k])
                k += 1
            }
        }
        guard k == chars.count else { return nil }
        guard aligned.indices.allSatisfy({ i in
            !(aligned[i].isNumber || aligned[i].isLetter) ||
                (Double(marks[i].height) >= h * 0.60 && Double(marks[i].width) < h * 1.65)
        }) else { return nil }
        let range = 1..<marks.count
        let gaps = range.map { Double(marks[$0].left - marks[$0 - 1].right - 1) }
        let pitch = range.map { marks[$0].center - marks[$0 - 1].center }
        let typical = gaps.sorted()[gaps.count / 3]
        let step = pitch.sorted()[pitch.count / 3]
        let mono = pitch.filter { abs($0 - step) <= 0.10 * step }.count * 3 >= pitch.count * 2
        let existing = boundaries.map { gaps[$0 - 1] }.sorted()
        let known = existing.isEmpty ? nil : existing[existing.count / 2]
        if let known, known <= h * 0.15 { return nil }
        let allWide = gaps.allSatisfy { $0 > h * 0.63 } && pitch.allSatisfy { $0 > h * 1.18 }
        for i in range {
            let g = gaps[i - 1], p = pitch[i - 1]
            if dot[i] {
                if p <= step * 1.12 && g <= h * 0.39 { boundaries.remove(i) }
                continue
            }
            guard !boundaries.contains(i) else {
                if existing.count >= 3, g < h * 0.20, g < (known ?? 0) * 0.44,
                   g <= typical * 1.25 { boundaries.remove(i) }
                continue
            }
            guard aligned[i].isNumber || aligned[i].isLetter || aligned[i] == "/" else { continue }
            if mono && p < step * 1.29 && !allWide { continue }
            if let known, g < known * 0.60 { continue }
            let clear = g >= max(h * 0.36, typical + h * 0.22, typical * 1.85)
            let supported = known.map { g >= $0 * 0.85 && g > typical + h * 0.14 && g > h * 0.2 } ?? false
            if allWide || clear || supported { boundaries.insert(i) }
        }
        if boundaries.count > existing.count && existing.filter({ $0 < h * 0.12 }).count > 0 { return nil }
        var result = ""
        for (i,c) in aligned.enumerated() {
            if boundaries.contains(i) { result.append(" ") }
            result.append(c)
        }
        return result == text ? nil : result
    }
}

extension TextQuad {
    private var advance: CGPoint {
        CGPoint(x: (tr.x - tl.x + br.x - bl.x) / 2, y: (tr.y - tl.y + br.y - bl.y) / 2)
    }

    /// The corner order follows the writing, including sideways and upside-down pages.
    /// Use the same basis for word ordering, row membership and cross-pass overlap.
    private func projected(along d: CGPoint) -> CGRect {
        let corners = [tl, tr, bl, br]
        var minX = CGFloat.infinity, minY = CGFloat.infinity
        var maxX = -CGFloat.infinity, maxY = -CGFloat.infinity
        for p in corners {
            let x = p.x * d.x + p.y * d.y, y = p.y * d.x - p.x * d.y
            minX = min(minX, x); maxX = max(maxX, x)
            minY = min(minY, y); maxY = max(maxY, y)
        }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    var bounds: CGRect { projected(along: CGPoint(x: 1, y: 0)) }

    func overlap(with other: TextQuad) -> CGFloat {
        let d = advance
        let a = projected(along: d), b = other.projected(along: d)
        let intersection = a.intersection(b)
        let smaller = min(a.width * a.height, b.width * b.height)
        return intersection.isNull || smaller == 0 ? 0 : (intersection.width * intersection.height) / smaller
    }

    static func rows(_ quads: [TextQuad]) -> [[Int]] {
        if quads.count < 2 { return quads.isEmpty ? [] : [[0]] }
        let d = quads.map(\.advance).reduce(CGPoint.zero) { CGPoint(x: $0.x + $1.x, y: $0.y + $1.y) }
        let direction = hypot(d.x, d.y) > 0.001 ? d : CGPoint(x: 1, y: 0)
        let boxes = quads.map { $0.projected(along: direction) }
        var rows: [[Int]] = []
        for i in boxes.indices.sorted(by: { boxes[$0].midY > boxes[$1].midY }) {
            if let row = rows.firstIndex(where: { row in
                let anchor = boxes[row[0]]
                return abs(anchor.midY - boxes[i].midY) <= min(anchor.height, boxes[i].height) * 0.56
            }) {
                rows[row].append(i)
            } else {
                rows.append([i])
            }
        }
        return rows.map { $0.sorted { boxes[$0].minX < boxes[$1].minX } }
    }
}
