import CoreImage
import Foundation
import ImageIO
import Vision

enum Recognition {
    struct Scan {
        let text: String
        let needsReview: Bool
    }

    private struct Line {
        let text: String
        let confidence: Float
        let box: CGRect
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
        return Scan(text: layout(merged), needsReview: needsReview)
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
            ))
        }
    }

    private static func lines(in image: CGImage, minimumTextHeight: Float = 0.008) throws -> [Line] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        request.automaticallyDetectsLanguage = false
        request.recognitionLanguages = ["en-US", "de-DE"]
        request.minimumTextHeight = minimumTextHeight
        try VNImageRequestHandler(cgImage: image).perform([request])
        return (request.results ?? []).compactMap { observation in
            guard let candidate = observation.topCandidates(1).first else { return nil }
            return Line(text: candidate.string, confidence: candidate.confidence, box: observation.boundingBox)
        }
    }

    private static func overlap(_ a: CGRect, _ b: CGRect) -> CGFloat {
        let intersection = a.intersection(b)
        let smaller = min(a.width * a.height, b.width * b.height)
        return intersection.isNull || smaller == 0 ? 0 : (intersection.width * intersection.height) / smaller
    }

    private static func layout(_ lines: [Line]) -> String {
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
            row.sorted { $0.box.minX < $1.box.minX }.map(\.text).joined(separator: " ")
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
