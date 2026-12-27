import Foundation
import PDFKit
import UIKit
import Vision

/// Extracts editable text blocks (with original typography & auto-sampled page background color)
/// from native PDF pages via PDFKit, automatically falling back to Apple Vision OCR on scanned pages.
final class PDFTextExtractorEngine {
    static let shared = PDFTextExtractorEngine()
    private init() {}

    func extractBlocks(from document: PDFDocument, pageIndex: Int) async -> [EditablePDFTextBlock] {
        await Task.detached(priority: .userInitiated) {
            guard let page = document.page(at: pageIndex) else { return [] }
            let mediaBox = page.bounds(for: .mediaBox)
            guard mediaBox.width > 0, mediaBox.height > 0 else { return [] }

            // Render a lightweight bitmap once for accurate background sampling (and Vision fallback if scanned)
            let sampleImage = Self.renderPageImage(page: page, mediaBox: mediaBox, scale: 1.5)
            let pixelSampler = sampleImage.flatMap { PageBackgroundSampler(image: $0) }

            // 1. Primary path: Native vector PDF text via PDFSelection.selectionsByLine()
            if let fullSelection = page.selection(for: mediaBox) {
                let lineSelections = fullSelection.selectionsByLine()
                var blocks: [EditablePDFTextBlock] = []

                for sel in lineSelections {
                    let raw = (sel.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !raw.isEmpty else { continue }
                    let pdfBounds = sel.bounds(for: page)
                    guard pdfBounds.width > 1, pdfBounds.height > 1 else { continue }

                    // Convert PDF bottom-left coordinates into normalized 0...1 top-left coordinates
                    let normRect = CGRect(
                        x: max(0, min(1, (pdfBounds.minX - mediaBox.minX) / mediaBox.width)),
                        y: max(0, min(1, 1.0 - ((pdfBounds.maxY - mediaBox.minY) / mediaBox.height))),
                        width: min(1, pdfBounds.width / mediaBox.width),
                        height: min(1, pdfBounds.height / mediaBox.height)
                    )

                    let style = Self.detectStyle(from: sel.attributedString, fallbackHeight: pdfBounds.height)
                    let bg = pixelSampler?.sampleBackgroundColor(around: normRect) ?? .white

                    blocks.append(
                        EditablePDFTextBlock(
                            pageIndex: pageIndex,
                            originalNormalizedRect: normRect,
                            originalText: raw,
                            fontFamily: style.family,
                            fontSize: style.fontSize,
                            isBold: style.isBold,
                            isItalic: style.isItalic,
                            isUnderlined: style.isUnderlined,
                            alignment: .left,
                            textColor: style.textColor,
                            backgroundColor: bg,
                            isNewBlock: false,
                            isDeleted: false,
                            isFromOCR: false
                        )
                    )
                }

                if !blocks.isEmpty {
                    return Self.mergeIntoParagraphs(blocks)
                }
            }

            // 2. Fallback path: Scanned PDF / Image-only page -> Apple Vision OCR text block detection
            guard let cgImage = sampleImage?.cgImage else { return [] }
            return Self.extractBlocksWithVision(
                cgImage: cgImage,
                mediaBox: mediaBox,
                pageIndex: pageIndex,
                pixelSampler: pixelSampler
            )
        }.value
    }

    // MARK: - Merge tightly stacked consecutive lines into clean Acrobat-style paragraph boxes

    private static func mergeIntoParagraphs(_ lines: [EditablePDFTextBlock]) -> [EditablePDFTextBlock] {
        let sorted = lines.sorted {
            if abs($0.originalNormalizedRect.minY - $1.originalNormalizedRect.minY) > 0.008 {
                return $0.originalNormalizedRect.minY < $1.originalNormalizedRect.minY
            }
            return $0.originalNormalizedRect.minX < $1.originalNormalizedRect.minX
        }

        var merged: [EditablePDFTextBlock] = []
        for line in sorted {
            if var prev = merged.last {
                let sameColumn = abs(prev.originalNormalizedRect.minX - line.originalNormalizedRect.minX) < 0.025
                let verticalGap = line.originalNormalizedRect.minY - prev.originalNormalizedRect.maxY
                let maxAllowedGap = max(prev.originalNormalizedRect.height * 0.75, 0.012)
                let similarFont = abs(prev.fontSize - line.fontSize) <= 1.5 && prev.isBold == line.isBold && prev.fontFamily == line.fontFamily
                let reasonableWidth = prev.originalNormalizedRect.width > 0.25 && line.originalNormalizedRect.width > 0.15

                if sameColumn && verticalGap >= -0.005 && verticalGap <= maxAllowedGap && similarFont && reasonableWidth {
                    let unionRect = prev.originalNormalizedRect.union(line.originalNormalizedRect)
                    let combinedText = prev.originalText + "\n" + line.originalText
                    prev = EditablePDFTextBlock(
                        pageIndex: prev.pageIndex,
                        originalNormalizedRect: unionRect,
                        originalText: combinedText,
                        fontFamily: prev.fontFamily,
                        fontSize: prev.fontSize,
                        isBold: prev.isBold,
                        isItalic: prev.isItalic,
                        isUnderlined: prev.isUnderlined,
                        alignment: prev.alignment,
                        textColor: prev.textColor,
                        backgroundColor: prev.backgroundColor,
                        isNewBlock: false,
                        isDeleted: false,
                        isFromOCR: prev.isFromOCR
                    )
                    merged[merged.count - 1] = prev
                    continue
                }
            }
            merged.append(line)
        }
        return merged
    }

    // MARK: - Style Detection from PDFSelection.attributedString

    private struct DetectedStyle {
        var family: PDFFontFamily
        var fontSize: CGFloat
        var isBold: Bool
        var isItalic: Bool
        var isUnderlined: Bool
        var textColor: RGBAColor
    }

    private static func detectStyle(from attributed: NSAttributedString?, fallbackHeight: CGFloat) -> DetectedStyle {
        let clampedFallback = min(max(round(fallbackHeight * 0.78), 9), 40)
        guard let attr = attributed, attr.length > 0 else {
            return DetectedStyle(family: .sans, fontSize: clampedFallback, isBold: false, isItalic: false, isUnderlined: false, textColor: .black)
        }
        let attrs = attr.attributes(at: 0, effectiveRange: nil)

        var family: PDFFontFamily = .sans
        var fontSize: CGFloat = clampedFallback
        var isBold = false
        var isItalic = false

        if let font = attrs[.font] as? UIFont {
            fontSize = min(max(round(font.pointSize), 8), 48)
            let name = font.fontName.lowercased()
            let traits = font.fontDescriptor.symbolicTraits
            isBold = traits.contains(.traitBold) || name.contains("bold") || name.contains("semibold") || name.contains("heavy")
            isItalic = traits.contains(.traitItalic) || name.contains("italic") || name.contains("oblique")
            if name.contains("times") || name.contains("serif") || name.contains("georgia") || name.contains("garamond") {
                family = .serif
            } else if name.contains("courier") || name.contains("mono") || name.contains("menlo") || name.contains("consolas") {
                family = .mono
            }
        }

        let isUnderlined = (attrs[.underlineStyle] as? Int ?? 0) != 0
        var textColor = RGBAColor.black
        if let uiColor = attrs[.foregroundColor] as? UIColor {
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 1
            if uiColor.getRed(&r, green: &g, blue: &b, alpha: &a) {
                textColor = RGBAColor(r: Double(r), g: Double(g), b: Double(b), a: Double(a))
            }
        }

        return DetectedStyle(
            family: family,
            fontSize: fontSize,
            isBold: isBold,
            isItalic: isItalic,
            isUnderlined: isUnderlined,
            textColor: textColor
        )
    }

    // MARK: - Vision OCR Fallback for Scanned PDFs

    private static func extractBlocksWithVision(
        cgImage: CGImage,
        mediaBox: CGRect,
        pageIndex: Int,
        pixelSampler: PageBackgroundSampler?
    ) -> [EditablePDFTextBlock] {
        var observations: [VNRecognizedTextObservation] = []
        let request = VNRecognizeTextRequest { req, _ in
            observations = (req.results as? [VNRecognizedTextObservation]) ?? []
        }
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.automaticallyDetectsLanguage = true

        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        try? handler.perform([request])

        return observations.compactMap { obs in
            guard let text = obs.topCandidates(1).first?.string.trimmingCharacters(in: .whitespacesAndNewlines),
                  !text.isEmpty else { return nil }
            let box = obs.boundingBox
            let normRect = CGRect(
                x: box.minX,
                y: 1.0 - box.maxY,
                width: box.width,
                height: box.height
            )
            let estFontSize = min(max(round(normRect.height * mediaBox.height * 0.78), 9), 38)
            let bg = pixelSampler?.sampleBackgroundColor(around: normRect) ?? .white
            return EditablePDFTextBlock(
                pageIndex: pageIndex,
                originalNormalizedRect: normRect,
                originalText: text,
                fontFamily: .sans,
                fontSize: estFontSize,
                isBold: false,
                isItalic: false,
                isUnderlined: false,
                alignment: .left,
                textColor: .black,
                backgroundColor: bg,
                isNewBlock: false,
                isDeleted: false,
                isFromOCR: true
            )
        }
    }

    private static func renderPageImage(page: PDFPage, mediaBox: CGRect, scale: CGFloat) -> UIImage? {
        let size = CGSize(width: max(mediaBox.width * scale, 1), height: max(mediaBox.height * scale, 1))
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1.0
        fmt.opaque = true
        return UIGraphicsImageRenderer(size: size, format: fmt).image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            ctx.cgContext.scaleBy(x: scale, y: scale)
            ctx.cgContext.translateBy(x: 0, y: mediaBox.height)
            ctx.cgContext.scaleBy(x: 1.0, y: -1.0)
            page.draw(with: .mediaBox, to: ctx.cgContext)
        }
    }
}

/// Samples median border pixels around a text rect on a rendered PDF page so edited text masks
/// seamlessly into white, tinted, or colored table/header backgrounds just like Adobe Acrobat.
private final class PageBackgroundSampler {
    private let width: Int
    private let height: Int
    private let bytes: [UInt8]

    init?(image: UIImage) {
        guard let cg = image.cgImage else { return nil }
        self.width = cg.width
        self.height = cg.height
        let bytesPerRow = width * 4
        var buffer = [UInt8](repeating: 255, count: height * bytesPerRow)
        guard let ctx = CGContext(
            data: &buffer,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))
        self.bytes = buffer
    }

    func sampleBackgroundColor(around normRect: CGRect) -> RGBAColor {
        let padX = max(2, Int(Double(width) * 0.004))
        let padY = max(2, Int(Double(height) * 0.004))
        let left = max(0, min(width - 1, Int(normRect.minX * Double(width)) - padX))
        let right = max(0, min(width - 1, Int(normRect.maxX * Double(width)) + padX))
        let top = max(0, min(height - 1, Int(normRect.minY * Double(height)) - padY))
        let bottom = max(0, min(height - 1, Int(normRect.maxY * Double(height)) + padY))
        let midX = (left + right) / 2
        let midY = (top + bottom) / 2

        let coords = [
            (left, top), (right, top), (left, bottom), (right, bottom),
            (midX, top), (midX, bottom), (left, midY), (right, midY)
        ]

        var rs: [Double] = [], gs: [Double] = [], bs: [Double] = []
        for (x, y) in coords {
            let offset = (y * width + x) * 4
            guard offset + 2 < bytes.count else { continue }
            rs.append(Double(bytes[offset]) / 255.0)
            gs.append(Double(bytes[offset + 1]) / 255.0)
            bs.append(Double(bytes[offset + 2]) / 255.0)
        }
        guard !rs.isEmpty else { return .white }
        rs.sort(); gs.sort(); bs.sort()
        let mid = rs.count / 2
        return RGBAColor(r: rs[mid], g: gs[mid], b: bs[mid], a: 1.0)
    }
}
