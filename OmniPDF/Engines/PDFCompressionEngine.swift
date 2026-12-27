import Foundation
import PDFKit
import UIKit

final class PDFCompressionEngine {
    static let shared = PDFCompressionEngine()
    private init() {}

    /// Compresses a PDF on-device by re-rendering pages at the preset DPI and JPEG quality.
    func compress(
        sourceURL: URL,
        preset: CompressionPreset,
        outputURL: URL,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> URL {
        try await Task.detached(priority: .userInitiated) {
            guard let doc = PDFDocument(url: sourceURL) else {
                throw PDFEngineError.invalidDocument
            }
            let total = doc.pageCount
            guard total > 0 else { throw PDFEngineError.emptyInput }

            let scale = preset.targetDPI / 72.0
            let outputData = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 595.2, height: 841.8)).pdfData { ctx in
                for idx in 0..<total {
                    autoreleasepool {
                        guard let page = doc.page(at: idx) else { return }
                        let pageRect = page.bounds(for: .mediaBox)
                        let targetPixelSize = CGSize(
                            width: max(pageRect.width * scale, 1),
                            height: max(pageRect.height * scale, 1)
                        )

                        let fmt = UIGraphicsImageRendererFormat()
                        fmt.scale = 1.0
                        fmt.opaque = true

                        let rendered = UIGraphicsImageRenderer(size: targetPixelSize, format: fmt).image { imgCtx in
                            UIColor.white.setFill()
                            imgCtx.fill(CGRect(origin: .zero, size: targetPixelSize))
                            imgCtx.cgContext.saveGState()
                            imgCtx.cgContext.scaleBy(x: scale, y: scale)
                            imgCtx.cgContext.translateBy(x: 0, y: pageRect.height)
                            imgCtx.cgContext.scaleBy(x: 1.0, y: -1.0)
                            page.draw(with: .mediaBox, to: imgCtx.cgContext)
                            imgCtx.cgContext.restoreGState()
                        }

                        ctx.beginPage(withBounds: pageRect, pageInfo: [:])
                        if let jpegData = rendered.jpegData(compressionQuality: preset.jpegQuality),
                           let compressedImage = UIImage(data: jpegData) {
                            compressedImage.draw(in: pageRect)
                        } else {
                            rendered.draw(in: pageRect)
                        }
                    }
                    progress(Double(idx + 1) / Double(total))
                }
            }

            try outputData.write(to: outputURL, options: .atomic)
            return outputURL
        }.value
    }
}
