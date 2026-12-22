#if canImport(Vision) && canImport(CoreImage)
import Foundation
import CoreImage
import CoreImage.CIFilterBuiltins
import ImageIO
import Vision

enum PracticeCardImage {
    static func render(_ card: PracticeCard) -> CGImage? {
        render(code: card.code)
    }

    static func render(code: String) -> CGImage? {
        let qr = CIFilter.qrCodeGenerator()
        qr.message = Data(code.utf8)
        qr.correctionLevel = "M"
        guard let raw = qr.outputImage else { return nil }
        let rect = raw.extent.insetBy(dx: -5, dy: -5)
        let white = CIImage(color: CIColor(red: 1, green: 1, blue: 1)).cropped(to: rect)
        let image = raw.composited(over: white).transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        return CIContext().createCGImage(image, from: image.extent)
    }

    static func read(_ data: Data) throws -> PracticeCard {
        guard let card = PracticeCard(code: try payload(data)) else { throw WorksheetProblem.invalidSave }
        return card
    }

    static func payload(_ data: Data) throws -> String {
        guard !data.isEmpty, data.count <= 20 * 1024 * 1024,
              let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            throw WorksheetProblem.invalidSave
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 2048
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw WorksheetProblem.invalidSave
        }
        return try payload(image)
    }

    static func read(_ image: CGImage) throws -> PracticeCard {
        guard let card = PracticeCard(code: try payload(image)) else { throw WorksheetProblem.invalidSave }
        return card
    }

    static func payload(_ image: CGImage) throws -> String {
        let request = VNDetectBarcodesRequest()
        request.symbologies = [.qr]
        try? VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        let vision = (request.results ?? []).compactMap(\.payloadStringValue)
        if vision.count == 1 { return vision[0] }
        if vision.isEmpty {
            let detector = CIDetector(ofType: CIDetectorTypeQRCode, context: nil, options: [CIDetectorAccuracy: CIDetectorAccuracyHigh])
            let found = (detector?.features(in: CIImage(cgImage: image)) ?? []).compactMap { ($0 as? CIQRCodeFeature)?.messageString }
            if found.count == 1 { return found[0] }
        }
        throw WorksheetProblem.invalidSave
    }
}
#endif
