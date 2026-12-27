import Foundation
import PDFKit
import Vision
import UIKit

struct PDFOCRResult {
    let extractedText: String
    let searchablePDFURL: URL?
    let pageCount: Int
}

final class PDFOCREngine {
    static let shared = PDFOCREngine()
    private init() {}

    /// Runs Apple Vision OCR on all pages of a PDF or image and optionally outputs a searchable PDF with invisible text overlay.
    func recognize(
        sourceURL: URL,
        languages: [String] = ["id-ID", "en-US"],
        createSearchablePDF: Bool,
        outputPDFURL: URL?,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> PDFOCRResult {
        try await Task.detached(priority: .userInitiated) {
            let pagesAsImages: [(UIImage, CGRect)]
            if FileFormat.detect(from: sourceURL) == .pdf {
                guard let doc = PDFDocument(url: sourceURL) else { throw PDFEngineError.invalidDocument }
                var collected: [(UIImage, CGRect)] = []
                for idx in 0..<doc.pageCount {
                    guard let page = doc.page(at: idx) else { continue }
                    let rect = page.bounds(for: .mediaBox)
                    let scale: CGFloat = 200.0 / 72.0
                    let px = CGSize(width: rect.width * scale, height: rect.height * scale)
                    let fmt = UIGraphicsImageRendererFormat()
                    fmt.scale = 1.0
                    let img = UIGraphicsImageRenderer(size: px, format: fmt).image { ctx in
                        UIColor.white.setFill()
                        ctx.fill(CGRect(origin: .zero, size: px))
                        ctx.cgContext.scaleBy(x: scale, y: scale)
                        ctx.cgContext.translateBy(x: 0, y: rect.height)
                        ctx.cgContext.scaleBy(x: 1.0, y: -1.0)
                        page.draw(with: .mediaBox, to: ctx.cgContext)
                    }
                    collected.append((img, rect))
                }
                pagesAsImages = collected
            } else if let img = UIImage(contentsOfFile: sourceURL.path) {
                pagesAsImages = [(img, CGRect(origin: .zero, size: img.size))]
            } else {
                throw PDFEngineError.invalidDocument
            }

            guard !pagesAsImages.isEmpty else { throw PDFEngineError.emptyInput }

            var allPageTexts: [String] = []
            var pageObservations: [[VNRecognizedTextObservation]] = []

            for (idx, pair) in pagesAsImages.enumerated() {
                guard let cgImg = pair.0.cgImage else {
                    allPageTexts.append("")
                    pageObservations.append([])
                    continue
                }
                let observations = try Self.runVisionOCR(on: cgImg, languages: languages)
                pageObservations.append(observations)
                let lines = observations.compactMap { $0.topCandidates(1).first?.string }
                allPageTexts.append(lines.joined(separator: "\n"))
                progress(Double(idx + 1) / Double(pagesAsImages.count))
            }

            var savedURL: URL?
            if createSearchablePDF, let targetURL = outputPDFURL {
                let data = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 595.2, height: 841.8)).pdfData { ctx in
                    for (idx, pair) in pagesAsImages.enumerated() {
                        let pageRect = pair.1
                        ctx.beginPage(withBounds: pageRect, pageInfo: [:])
                        pair.0.draw(in: pageRect)

                        // Draw invisible selectable OCR text layer at exact Vision bounding boxes
                        for obs in pageObservations[idx] {
                            guard let text = obs.topCandidates(1).first?.string else { continue }
                            let box = obs.boundingBox
                            let rect = CGRect(
                                x: box.minX * pageRect.width,
                                y: (1.0 - box.maxY) * pageRect.height,
                                width: box.width * pageRect.width,
                                height: max(box.height * pageRect.height, 8)
                            )
                            let attrs: [NSAttributedString.Key: Any] = [
                                .font: UIFont.systemFont(ofSize: max(rect.height * 0.8, 6)),
                                .foregroundColor: UIColor.clear
                            ]
                            NSAttributedString(string: text, attributes: attrs).draw(in: rect)
                        }
                    }
                }
                try data.write(to: targetURL, options: .atomic)
                savedURL = targetURL
            }

            return PDFOCRResult(
                extractedText: allPageTexts.joined(separator: "\n\n--- Page Break ---\n\n"),
                searchablePDFURL: savedURL,
                pageCount: pagesAsImages.count
            )
        }.value
    }

    private static func runVisionOCR(on cgImage: CGImage, languages: [String]) throws -> [VNRecognizedTextObservation] {
        var result: [VNRecognizedTextObservation] = []
        var capturedError: Error?

        let request = VNRecognizeTextRequest { req, err in
            if let err {
                capturedError = err
                return
            }
            result = (req.results as? [VNRecognizedTextObservation]) ?? []
        }
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.recognitionLanguages = languages
        request.automaticallyDetectsLanguage = true

        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        try handler.perform([request])
        if let capturedError { throw capturedError }
        return result
    }
}
