#if canImport(CoreText) && canImport(Vision) && canImport(CoreImage)
import Foundation
import CoreGraphics
import CoreText
import ImageIO
import UniformTypeIdentifiers

extension PracticeCardImage {
    static func picturePNG(_ card: PracticeCard) -> Data? {
        let width = 1280, height = 1600
        guard let qr = render(card),
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let g = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                bytesPerRow: 0, space: space,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }

        func color(_ value: Int) -> CGColor {
            CGColor(red: CGFloat(value >> 16) / 255, green: CGFloat((value >> 8) & 255) / 255,
                    blue: CGFloat(value & 255) / 255, alpha: 1)
        }
        let brown = color(0x440800), green = color(0x537400), paper = color(0xFFF7EE)
        let white = color(0xFFFFFF), pale = color(0xE1EFC2)
        func box(_ x: CGFloat, _ top: CGFloat, _ w: CGFloat, _ h: CGFloat, _ radius: CGFloat, _ fill: CGColor) {
            let rect = CGRect(x: x, y: CGFloat(height) - top - h, width: w, height: h)
            g.setFillColor(fill)
            g.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
            g.fillPath()
        }
        func label(_ text: String, x: CGFloat, baseline: CGFloat, width: CGFloat, size: CGFloat,
                   fill: CGColor, centered: Bool = false) {
            let face = card.japanese ? "HiraginoSans-W6" : "AvenirNext-DemiBold"
            func line(_ point: CGFloat) -> CTLine {
                let font = CTFontCreateWithName(face as CFString, point, nil)
                let styled = NSAttributedString(string: text, attributes: [
                    NSAttributedString.Key(kCTFontAttributeName as String): font,
                    NSAttributedString.Key(kCTForegroundColorAttributeName as String): fill
                ])
                return CTLineCreateWithAttributedString(styled)
            }
            var layout = line(size)
            let length = CGFloat(CTLineGetTypographicBounds(layout, nil, nil, nil))
            if length > width { layout = line(size * width / length) }
            let final = CGFloat(CTLineGetTypographicBounds(layout, nil, nil, nil))
            g.textMatrix = .identity
            g.textPosition = CGPoint(x: x + (centered ? (width - final) / 2 : 0), y: CGFloat(height) - baseline)
            CTLineDraw(layout, g)
        }
        box(0, 0, 1280, 1600, 0, paper)
        box(72, 68, 414, 78, 39, green)
        label(card.japanese ? "いっしょに 3 もん" : "THREE TO TRY",
              x: 95, baseline: 121, width: 368, size: 38, fill: white, centered: true)
        label(PracticeCard.appName, x: 520, baseline: 122, width: 464, size: 44, fill: brown, centered: true)
        for (offset, key) in ["F", "J"].enumerated() {
            let x = CGFloat(1020 + offset * 100)
            box(x, 70, 84, 82, 22, color(0xC5D89B))
            box(x, 63, 84, 82, 22, pale)
            label(key, x: x, baseline: 117, width: 84, size: 43, fill: green, centered: true)
            box(x + 25, 128, 34, 5, 2, green)
        }
        label(card.lesson.title, x: 72, baseline: 263, width: 1136, size: 92, fill: brown)
        label(card.instruction, x: 74, baseline: 346, width: 1132, size: 45, fill: green)
        let colors = [0xFFD7D4, 0xFFE8A1, 0xCAE6FF]
        for (i, prompt) in card.prompts.enumerated() {
            let top = CGFloat(410 + 216 * i)
            box(72, top + 8, 1136, 187, 40, color(0xF2E2D0))
            box(72, top, 1136, 187, 40, white)
            box(109, top + 38, 112, 112, 32, color(colors[i]))
            label(String(i + 1), x: 109, baseline: top + 117, width: 112, size: 63, fill: brown, centered: true)
            label(prompt, x: 260, baseline: top + 119, width: 898, size: 72, fill: brown)
        }
        box(72, 1094, 1136, 442, 40, pale)
        let footer = card.japanese ? ["カードだけでも", "あそべるよ", "アプリでは保護者の方が", "写真からコードを読めます。"] :
                                    ["Play right here.", "No app needed.", "In the app, a grown-up can", "open this card from Photos."]
        for i in footer.indices {
            label(footer[i], x: 114, baseline: CGFloat([1218,1291,1390,1446][i]),
                  width: 600, size: i < 2 ? 57 : 36, fill: i < 2 ? brown : green)
        }
        let modules = qr.width / 10
        guard modules > 0, modules <= 128 else { return nil }
        let side = min(11, 410 / modules) * modules
        box(754, 1106, 420, 420, 0, white)
        g.interpolationQuality = .none
        g.draw(qr, in: CGRect(x: CGFloat(964 - side / 2), y: CGFloat(284 - (side + 1) / 2),
                              width: CGFloat(side), height: CGFloat(side)))
        guard let bitmap = g.makeImage() else { return nil }
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(dest, bitmap, nil)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return data as Data
    }
}
#endif
