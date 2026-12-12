import CoreImage
import Foundation
import ImageIO
import Vision

enum Recognition {
    struct Scan {
        let text: String
        let asRead: String
        let alternatives: [String]
        let needsReview: Bool
    }

    private struct Line {
        let text: String
        let confidence: Float
        let box: CGRect
        var other: String? = nil
        var spaced: [String] = []
    }

    static func read(_ data: Data) throws -> String { try scan(data).text }

    static func scan(_ data: Data) throws -> Scan {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 3600,
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { throw CocoaError(.fileReadCorruptFile) }

        let original = try lines(in: image)
        try Task.checkCancellation()
        let context = CIContext(options: [.cacheIntermediates: false])
        let sourceImage = CIImage(cgImage: image)
        // The second pass isolates letter shapes from color and paper shadows. Never spell-correct ciphertext.
        let contrast = enhance(sourceImage, context: context)
        var alternate = context.createCGImage(contrast, from: sourceImage.extent)
            .flatMap { try? lines(in: $0) } ?? []
        let characterCount = max(original.reduce(0) { $0 + $1.text.count },
                                 alternate.reduce(0) { $0 + $1.text.count })
        // A distant note can be too small in a full-frame scan. Re-read the viewfinder centre
        // at native sampling, then map its boxes back into the full photo before comparing.
        if characterCount < 8,
           let close = try? closeUp(source: source, thumbnail: image, context: context),
           close.reduce(0, { $0 + $1.text.count }) > alternate.reduce(0, { $0 + $1.text.count }) {
            alternate = close
        }

        var merged = original
        var needsReview = false
        if original.isEmpty && !alternate.isEmpty {
            merged = alternate
            needsReview = true
        } else {
            for other in alternate where !other.text.isEmpty {
                if let index = merged.firstIndex(where: { overlap($0.box, other.box) >= 0.66 }) {
                    if merged[index].text != other.text {
                        needsReview = true
                        // Only choose another actual Vision reading. Keep the original reading in close calls.
                        if other.confidence >= merged[index].confidence + 0.16,
                           other.text.count * 4 >= merged[index].text.count * 3 {
                            merged[index] = other
                        }
                    }
                } else if other.confidence >= 0.65,
                          !merged.contains(where: { overlap($0.box, other.box) >= 0.20 }) {
                    merged.append(other)
                    needsReview = true
                }
            }
        }
        needsReview = needsReview || merged.contains { $0.confidence < 0.50 }
        try Task.checkCancellation()
        let asRead = layout(original)
        let primary = layout(merged)
        var candidates: [ScanHypotheses.Hypothesis] = []
        func add(_ text: String, _ evidence: ScanHypotheses.Evidence, hint: Int = 0) {
            guard !text.isEmpty, text != primary, !candidates.contains(where: { $0.text == text }) else { return }
            candidates.append(.init(text: text, evidence: evidence, hint: hint))
        }
        let reliableLength = max(merged.reduce(0) { $0 + $1.text.filter(\.isLetter).count },
                                 alternate.reduce(0) { $0 + $1.text.filter(\.isLetter).count })
        let maybeSymbols = reliableLength < 9 || looksLikeCodeMarks(primary)
        let corrected = (needsReview || maybeSymbols) ? correctedPage(image, context: context) : nil
        if maybeSymbols, !Task.isCancelled {
            var ink = readInk(image)
            if !clearInkLead(ink), !Task.isCancelled {
                // Dim or slightly blurred photos can erase the smallest dots at the same
                // threshold that cleanly reads the longer strokes. Probe a brighter copy.
                let bright = sourceImage.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: 0.65])
                if let rendered = context.createCGImage(bright, from: sourceImage.extent) {
                    ink += readInk(rendered)
                }
            }
            if !clearInkLead(ink), !Task.isCancelled {
                let sharp = sourceImage.clampedToExtent().applyingFilter("CIUnsharpMask", parameters: [
                    kCIInputRadiusKey: 2.5, kCIInputIntensityKey: 1.55,
                ]).cropped(to: sourceImage.extent)
                if let rendered = context.createCGImage(sharp, from: sourceImage.extent) {
                    ink += readInk(rendered)
                }
                if let corrected { ink += readInk(corrected) }
            }
            var seenInk = Set<String>()
            for item in ink.sorted(by: { $0.score > $1.score }).filter({ seenInk.insert($0.reading).inserted }).prefix(3) {
                // Keep the evidence margin between visually supported layouts. Dividing
                // the score erased useful differences such as extra orphan marks.
                add(item.code, .ink, hint: min(100, max(0, item.score)))
            }
            let symbols = normalizeMorse(primary)
            if symbols != primary { add(symbols, .vision) }
        }
        // Vision's accurate setting returns word-sized boxes for digits inside one
        // glued token. The fast setting returns actual glyph boxes, so use it only
        // for the geometry check and keep accurate recognition for ordinary text.
        if looksNumeric(primary) || looksNumeric(layout(alternate)) {
            let digitImage = corrected ?? image
            if let digitLines = try? lines(in: digitImage, level: .fast) {
                for i in 0..<3 {
                    add(layout(digitLines, text: {
                        $0.spaced.indices.contains(i) ? $0.spaced[i] : $0.text
                    }), .digitGeometry, hint: 9)
                }
                add(layout(digitLines), .digitGeometry, hint: 5)
            }
        }
        add(asRead, .vision)
        add(layout(alternate), .vision)
        add(layout(merged, text: { $0.other ?? $0.text }), .vision)
        add(layout(alternate, text: { $0.other ?? $0.text }), .vision)
        if let corrected, let page = try? lines(in: corrected) {
            add(layout(page), .vision, hint: 5)
        }
        // Keep the clean primary path fast when Vision passes agree and there was no visual split.
        guard !candidates.isEmpty else {
            return Scan(text: primary, asRead: asRead, alternatives: [], needsReview: needsReview)
        }
        let decision = ScanHypotheses.select(primary: primary, candidates: candidates, uncertain: needsReview)
        return Scan(text: decision.selected, asRead: asRead, alternatives: decision.alternatives,
                    needsReview: decision.needsReview)
    }

    private static func enhance(_ input: CIImage, context: CIContext) -> CIImage {
        let gray = input.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0.0])
        // Estimate contrast from the page centre, excluding borders. Expand faint ink without replacing characters.
        let center = gray.extent.insetBy(dx: gray.extent.width * 0.12, dy: gray.extent.height * 0.12)
        let side = 160
        let tiny = gray.cropped(to: center)
            .transformed(by: CGAffineTransform(translationX: -center.minX, y: -center.minY))
            .transformed(by: CGAffineTransform(scaleX: CGFloat(side) / center.width, y: CGFloat(side) / center.height))
        var bytes = [UInt8](repeating: 0, count: side * side * 4)
        bytes.withUnsafeMutableBytes { raw in
            guard let pointer = raw.baseAddress else { return }
            context.render(tiny, toBitmap: pointer, rowBytes: side * 4,
                           bounds: CGRect(x: 0, y: 0, width: side, height: side), format: .RGBA8,
                           colorSpace: CGColorSpace(name: CGColorSpace.linearSRGB))
        }
        let sorted = stride(from: 0, to: bytes.count, by: 4).map { bytes[$0] }.sorted()
        let low = CGFloat(sorted[sorted.count / 250]) / 255
        let high = CGFloat(sorted[sorted.count * 96 / 100]) / 255
        let strengthened: CIImage
        if high > low + 0.015 && high < low + 0.47 {
            let gain = min(5.5, 0.8 / (high - low))
            let bias = 0.53 - gain * ((low + high) / 2)
            let curve = CIVector(x: bias, y: gain, z: 0, w: 0)
            strengthened = gray.applyingFilter("CIColorPolynomial", parameters: [
                "inputRedCoefficients": curve, "inputGreenCoefficients": curve, "inputBlueCoefficients": curve,
            ])
        } else {
            strengthened = gray.applyingFilter("CIColorControls", parameters: [kCIInputContrastKey: 1.22])
        }
        return strengthened.applyingFilter("CISharpenLuminance", parameters: [kCIInputSharpnessKey: 0.28])
    }

    private static func closeUp(source: CGImageSource, thumbnail: CGImage, context: CIContext) throws -> [Line] {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 4800,
        ]
        let hiRes = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) ?? thumbnail
        let image = CIImage(cgImage: hiRes)
        let rect = image.extent.insetBy(dx: image.extent.width * 0.18, dy: image.extent.height * 0.24).integral
        guard rect.width >= 32, rect.height >= 32 else { return [] }
        let crop = image.cropped(to: rect).transformed(by: CGAffineTransform(translationX: -rect.minX, y: -rect.minY))
        let factor = max(1, min(2, 3600 / max(rect.width, rect.height)))
        let working = enhance(crop, context: context).applyingFilter("CILanczosScaleTransform", parameters: [
            kCIInputScaleKey: factor, kCIInputAspectRatioKey: 1.0,
        ])
        guard let tile = context.createCGImage(working, from: working.extent.integral) else { return [] }
        let w = image.extent.width
        let h = image.extent.height
        return try lines(in: tile, minimumTextHeight: 0.003).map { line in
            let b = line.box
            return Line(text: line.text, confidence: line.confidence, box: CGRect(
                x: (rect.minX + b.minX * rect.width) / w,
                y: (rect.minY + b.minY * rect.height) / h,
                width: b.width * rect.width / w,
                height: b.height * rect.height / h
            ), other: line.other, spaced: line.spaced)
        }
    }

    private static func lines(in image: CGImage, minimumTextHeight: Float = 0.008,
                              level: VNRequestTextRecognitionLevel = .accurate) throws -> [Line] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = level
        request.usesLanguageCorrection = false
        request.automaticallyDetectsLanguage = false
        request.recognitionLanguages = ["en-US", "de-DE"]
        request.minimumTextHeight = minimumTextHeight
        try VNImageRequestHandler(cgImage: image).perform([request])
        return (request.results ?? []).compactMap { observation in
            let ranked = observation.topCandidates(3)
            guard let candidate = ranked.first else { return nil }
            let other = ranked.dropFirst().first {
                $0.string != candidate.string && $0.confidence + 0.18 >= candidate.confidence
            }?.string
            return Line(text: candidate.string, confidence: candidate.confidence, box: observation.boundingBox,
                        other: other, spaced: level == .fast ? spacedDigits(candidate) : [])
        }
    }

    private static func spacedDigits(_ candidate: VNRecognizedText) -> [String] {
        let text = candidate.string
        guard text.count <= 200, text.filter(\.isNumber).count >= 3,
              text.allSatisfy({ $0.isNumber || " /,-".contains($0) }) else { return [] }
        var glyphs: [ScanHypotheses.Digit] = []
        for i in text.indices {
            let c = text[i]
            if c.isNumber {
                guard let box = try? candidate.boundingBox(for: i..<text.index(after: i)) else { return [] }
                glyphs.append(.init(value: c, minX: Double(box.boundingBox.minX), maxX: Double(box.boundingBox.maxX)))
            } else {
                glyphs.append(.init(value: c, minX: 0, maxX: 0))
            }
        }
        return ScanHypotheses.spacedNumbers(glyphs)
    }

    private static func normalizeMorse(_ input: String) -> String {
        String(input.map { c in
            if "·•∙⋅".contains(c) { return "." }
            if "−–—‐‑".contains(c) { return "-" }
            return c
        })
    }

    private static func looksNumeric(_ input: String) -> Bool {
        let glyphs = input.filter { !$0.isWhitespace }
        let digits = glyphs.filter(\.isNumber).count
        return digits >= 3 && digits * 3 >= glyphs.count * 2
    }

    private static func looksLikeCodeMarks(_ input: String) -> Bool {
        let marks = normalizeMorse(input).filter { ".-/".contains($0) }.count
        let count = input.filter { !$0.isWhitespace }.count
        return marks > 0 && marks * 2 >= count
    }

    private static func correctedPage(_ image: CGImage, context: CIContext) -> CGImage? {
        let request = VNDetectRectanglesRequest()
        request.minimumConfidence = 0.70
        request.minimumSize = 0.26
        request.minimumAspectRatio = 0.36
        request.maximumObservations = 2
        request.quadratureTolerance = 32
        guard (try? VNImageRequestHandler(cgImage: image).perform([request])) != nil,
              let page = request.results?.filter({
                  let box = $0.boundingBox
                  return box.width * box.height >= 0.20 && box.width * box.height < 0.93
                      && box.contains(CGPoint(x: 0.5, y: 0.5))
              }).max(by: { $0.boundingBox.width * $0.boundingBox.height < $1.boundingBox.width * $1.boundingBox.height })
        else { return nil }
        let source = CIImage(cgImage: image)
        func corner(_ p: CGPoint) -> CIVector {
            CIVector(x: p.x * source.extent.width, y: p.y * source.extent.height)
        }
        let corrected = source.applyingFilter("CIPerspectiveCorrection", parameters: [
            "inputTopLeft": corner(page.topLeft), "inputTopRight": corner(page.topRight),
            "inputBottomLeft": corner(page.bottomLeft), "inputBottomRight": corner(page.bottomRight),
        ])
        guard corrected.extent.width >= 32, corrected.extent.height >= 32,
              corrected.extent.width <= 4600, corrected.extent.height <= 4600 else { return nil }
        return context.createCGImage(corrected, from: corrected.extent.integral)
    }

    private static func clearInkLead(_ candidates: [MorseInk.Candidate]) -> Bool {
        let ranked = candidates.sorted { $0.score > $1.score }
        guard let best = ranked.first, best.score >= 55 else { return false }
        let rival = ranked.first { $0.reading != best.reading }
        return rival.map { best.score - $0.score >= 10 } ?? true
    }

    static func readInk(_ image: CGImage) -> [MorseInk.Candidate] {
        let scale = min(1.0, 1440.0 / Double(max(image.width, image.height)))
        let width = Int(Double(image.width) * scale), height = Int(Double(image.height) * scale)
        guard width >= 32, height >= 32, let color = CGColorSpace(name: CGColorSpace.sRGB) else { return [] }
        var buffer = [UInt8](repeating: 0, count: width * height * 4)
        let rendered = buffer.withUnsafeMutableBytes { raw -> Bool in
            guard let bitmap = CGContext(data: raw.baseAddress, width: width, height: height,
                                         bitsPerComponent: 8, bytesPerRow: width * 4, space: color,
                                         bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)
            else { return false }
            bitmap.interpolationQuality = .high
            bitmap.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return rendered ? MorseInk.read(rgba: buffer, width: width, height: height) : []
    }

    private static func overlap(_ a: CGRect, _ b: CGRect) -> CGFloat {
        let intersection = a.intersection(b)
        let smaller = min(a.width * a.height, b.width * b.height)
        return intersection.isNull || smaller == 0 ? 0 : (intersection.width * intersection.height) / smaller
    }

    private static func layout(_ lines: [Line], text: (Line) -> String = { $0.text }) -> String {
        var rows: [[Line]] = []
        for line in lines.sorted(by: { $0.box.midY > $1.box.midY }) {
            if let index = rows.firstIndex(where: { row in
                guard let anchor = row.first else { return false }
                return abs(anchor.box.midY - line.box.midY) <= min(anchor.box.height, line.box.height) * 0.52
            }) {
                rows[index].append(line)
            } else {
                rows.append([line])
            }
        }
        return rows.map { row in
            row.sorted { $0.box.minX < $1.box.minX }.map(text).joined(separator: " ")
        }.joined(separator: "\n")
    }

    // Unchanged 1.0 pass used only for repeatable before/after OCR tests.
    static func baseline(_ data: Data) throws -> String {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 3000,
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { throw CocoaError(.fileReadCorruptFile) }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        request.recognitionLanguages = ["en-US", "de-DE"]
        try VNImageRequestHandler(cgImage: image).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }
}
