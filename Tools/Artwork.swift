// Run from the repository root with swift Tools/Artwork.swift on macOS.
// Original still life, drawn in pixels so the demo exercises the real OCR pipeline.
import AppKit
import CoreText

func render(_ path: String, _ w: Int, _ h: Int, draw: (CGContext) -> Void) throws {
    let c = CGContext(
        data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    c.translateBy(x: 0, y: CGFloat(h))
    c.scaleBy(x: 1, y: -1)
    draw(c)
    let bitmap = NSBitmapImageRep(cgImage: c.makeImage()!)
    let data =
        path.hasSuffix("jpg")
        ? bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.94])
        : bitmap.representation(using: .png, properties: [:])
    try data!.write(to: URL(fileURLWithPath: path))
}
func ink(_ hex: Int, _ opacity: CGFloat = 1) -> CGColor {
    CGColor(
        red: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255,
        alpha: opacity)
}
func shape(_ c: CGContext, _ rect: CGRect, _ r: CGFloat, _ color: Int) {
    c.setFillColor(ink(color))
    c.addPath(CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: nil))
    c.fillPath()
}
func line(_ c: CGContext, _ a: CGPoint, _ b: CGPoint, _ color: CGColor, _ width: CGFloat) {
    c.setStrokeColor(color)
    c.setLineWidth(width)
    c.strokeLineSegments(between: [a, b])
}

try render("CipherCamera/Example.jpg", 1600, 2240) { c in
    shape(c, CGRect(x: 0, y: 0, width: 1600, height: 2240), 0, 0x434945)
    // Matte desk pad and a stitched edge.
    c.saveGState()
    c.translateBy(x: 250, y: 230)
    c.rotate(by: -0.23)
    c.setShadow(offset: CGSize(width: 4, height: -10), blur: 20, color: ink(0, 0.65))
    shape(c, CGRect(x: -500, y: 0, width: 2000, height: 2700), 60, 0x303935)
    c.setShadow(offset: .zero, blur: 0, color: nil)
    c.setLineDash(phase: 0, lengths: [16, 9])
    line(c, CGPoint(x: -500, y: 25), CGPoint(x: 1600, y: 25), ink(0x9b937e, 0.7), 3)
    c.restoreGState()
    c.saveGState()
    c.translateBy(x: 800, y: 1100)
    c.rotate(by: -0.084)
    let card = CGRect(x: -620, y: -405, width: 1240, height: 810)
    c.saveGState()
    c.rotate(by: 0.17)
    c.setShadow(offset: CGSize(width: 10, height: -34), blur: 47, color: ink(0, 0.8))
    shape(c, card.offsetBy(dx: 4, dy: 17), 9, 0xafa695)
    c.restoreGState()
    c.saveGState()
    c.setShadow(offset: CGSize(width: 7, height: -16), blur: 18, color: ink(0, 0.64))
    shape(c, card, 8, 0xf6edd8)
    c.restoreGState()
    for y in stride(from: -200, through: 340, by: 90) {
        line(c, CGPoint(x: -620, y: y), CGPoint(x: 620, y: y), ink(0x756853, 0.23), 2)
    }
    line(c, CGPoint(x: -620, y: -230), CGPoint(x: 620, y: -230), ink(0xc15239, 0.65), 3)
    // Bent wire clip.
    let p = CGMutablePath()
    p.move(to: CGPoint(x: -465, y: -402))
    p.addLine(to: CGPoint(x: -465, y: -240))
    p.addCurve(
        to: CGPoint(x: -382, y: -240), control1: CGPoint(x: -465, y: -180), control2: CGPoint(x: -382, y: -180))
    p.addLine(to: CGPoint(x: -382, y: -410))
    p.addCurve(
        to: CGPoint(x: -444, y: -410), control1: CGPoint(x: -382, y: -455), control2: CGPoint(x: -444, y: -455))
    p.addLine(to: CGPoint(x: -444, y: -275))
    c.saveGState()
    c.setShadow(offset: CGSize(width: 4, height: -5), blur: 5, color: ink(0, 0.5))
    c.setLineCap(.round)
    for (width, color) in [(15.0, 0x972d12), (11.0, 0xe54412), (3.0, 0xff9563)] {
        c.setStrokeColor(ink(color))
        c.setLineWidth(width)
        c.addPath(p)
        c.strokePath()
        c.setShadow(offset: .zero, blur: 0, color: nil)
        c.translateBy(x: -1.5, y: -1)
    }
    c.restoreGState()
    c.scaleBy(x: 1, y: -1)
    for (i, s) in ["GDV YHUVWHFN", "LVW DP EUXQQHQ"].enumerated() {
        let font = NSFont(name: "Courier-Bold", size: 111)!
        let string = NSAttributedString(
            string: s, attributes: [.font: font, .kern: 3, .foregroundColor: NSColor(white: 0.13, alpha: 1)])
        c.textPosition = CGPoint(x: -494, y: 40 - 180 * i)
        CTLineDraw(CTLineCreateWithAttributedString(string), c)
    }
    c.restoreGState()
    // Hexagonal pencil.
    c.saveGState()
    c.translateBy(x: 575, y: 1900)
    c.rotate(by: -0.31)
    c.setShadow(offset: CGSize(width: 7, height: -22), blur: 23, color: ink(0, 0.85))
    c.setFillColor(ink(0xe4b787))
    c.move(to: .zero)
    c.addLine(to: CGPoint(x: 230, y: -48))
    c.addLine(to: CGPoint(x: 1500, y: -48))
    c.addLine(to: CGPoint(x: 1500, y: 48))
    c.addLine(to: CGPoint(x: 230, y: 48))
    c.fillPath()
    c.setShadow(offset: .zero, blur: 0, color: nil)
    c.setFillColor(ink(0x171918))
    c.move(to: .zero)
    c.addLine(to: CGPoint(x: 58, y: -12))
    c.addLine(to: CGPoint(x: 58, y: 12))
    c.fillPath()
    for (j, hue) in [0xf99b53, 0xe45720, 0xa2330b].enumerated() {
        shape(c, CGRect(x: 212 - j * 4, y: j * 32 - 48, width: 1300, height: 33), 14, hue)
    }
    c.restoreGState()
    let pixels = c.data!.assumingMemoryBound(to: UInt8.self)
    var seed: UInt64 = 183
    for y in 0..<2240 {
        for x in 0..<1600 {
            let idx = (y * 1600 + x) * 4
            seed = seed &* 6_364_136_223_846_793_005 &+ 1
            let noise = Double(seed >> 56) / 255 - 0.5
            let a = Double(x) * 0.43 + Double(y)
            let light = 1.02 - 0.29 * min(1, max(0, (a - 1740) / 270)) - 0.44 * min(1, max(0, (900 - a) / 160))
            let grain = noise * (pixels[idx] < 100 ? 24 : 14)
            for k in 0..<3 { pixels[idx + k] = UInt8(clamping: Int(Double(pixels[idx + k]) * light + grain)) }
        }
    }
}
try render("CipherCamera/Assets.xcassets/AppIcon.appiconset/Icon.png", 1024, 1024) { c in
    shape(c, CGRect(x: 0, y: 0, width: 1024, height: 1024), 0, 0x101212)
    c.translateBy(x: 512, y: 512)
    c.setLineCap(.round)
    for i in 0..<4 {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: -298, y: -136))
        p.addArc(tangent1End: CGPoint(x: -298, y: -298), tangent2End: CGPoint(x: -136, y: -298), radius: 85)
        p.addLine(to: CGPoint(x: -136, y: -298))
        c.setStrokeColor(ink(0xfff9ea))
        c.setLineWidth(46)
        c.addPath(p)
        c.strokePath()
        for j in 0..<8 {
            line(c, CGPoint(x: 0, y: -145), CGPoint(x: 0, y: j == 0 ? -218 : -180), ink(0xfff9ea), 14)
            c.rotate(by: .pi / 16)
        }
        _ = i
    }
    c.setFillColor(ink(0xff6435))
    c.fillEllipse(in: CGRect(x: -68, y: -68, width: 136, height: 136))
}
