import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// The rectangle is relative to the upright, optionally rotated photo, with origin at its top left.
struct PhotoRegion: Equatable, Sendable {
    let rect: CGRect
    let turns: Int
    static let full = CGRect(x: 0, y: 0, width: 1, height: 1)

    static func selection(from first: CGPoint, to last: CGPoint, in image: CGRect) -> CGRect? {
        guard image.width > 0, image.height > 0 else { return nil }
        func normalized(_ p: CGPoint) -> CGPoint {
            CGPoint(x: min(1, max(0, (p.x - image.minX) / image.width)),
                    y: min(1, max(0, (p.y - image.minY) / image.height)))
        }
        let a = normalized(first), b = normalized(last)
        let r = CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
        return r.width * image.width >= 12 && r.height * image.height >= 12 ? r : nil
    }

    static func image(_ data: Data, turns: Int, limit: Int) throws -> CGImage {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let upright = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: limit
              ] as CFDictionary) else { throw CocoaError(.fileReadCorruptFile) }
        let rotations: [CGImagePropertyOrientation] = [.up, .right, .down, .left]
        let index = (turns % 4 + 4) % 4
        guard index != 0 else { return upright }
        let rotated = CIImage(cgImage: upright).oriented(rotations[index])
        guard let output = CIContext(options: [.cacheIntermediates: false]).createCGImage(rotated, from: rotated.extent) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return output
    }

    func data(from original: Data) throws -> Data {
        guard rect.origin.x.isFinite, rect.origin.y.isFinite, rect.width.isFinite, rect.height.isFinite else {
            throw CocoaError(.fileReadCorruptFile)
        }
        if rect == Self.full && turns % 4 == 0 { return original }
        let image = try Self.image(original, turns: turns, limit: 5000)
        let bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        let clipped = rect.intersection(Self.full)
        guard !clipped.isNull else { throw CocoaError(.fileReadCorruptFile) }
        let pixels = CGRect(x: clipped.minX * bounds.width, y: clipped.minY * bounds.height,
                            width: clipped.width * bounds.width, height: clipped.height * bounds.height)
            .integral.intersection(bounds)
        let bytes = NSMutableData()
        guard pixels.width >= 2, pixels.height >= 2,
              let crop = image.cropping(to: pixels),
              let destination = CGImageDestinationCreateWithData(bytes, UTType.png.identifier as CFString, 1, nil)
        else { throw CocoaError(.fileReadCorruptFile) }
        CGImageDestinationAddImage(destination, crop, nil)
        guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileReadCorruptFile) }
        return bytes as Data
    }
}
