import Foundation
import PDFKit
import UIKit
import Vision

/// Extracts neat, pixel-aligned editable text blocks from PDF pages using `cropBox` coordinates,
/// identifies the real embedded PDF fonts via `PDFSelection.attributedString` + `CGPDFPage` font dictionaries,
/// samples actual page background colors, and falls back to Apple Vision OCR on scanned pages.
final class PDFTextExtractorEngine {
    static let shared = PDFTextExtractorEngine()
    private init() {}

    /// Renders a crisp, pixel-exact bitmap of a PDF page's `cropBox` for zero-offset overlay alignment in PDFEditorView.
    func renderCrispPageImage(document: PDFDocument, pageIndex: Int, scale: CGFloat = 2.5) async -> UIImage? {
        await Task.detached(priority: .userInitiated) {
            guard let page = document.page(at: pageIndex) else { return nil }
            let cropBox = page.bounds(for: .cropBox)
            guard cropBox.width > 0, cropBox.height > 0 else { return nil }
            return Self.renderCropBoxImage(page: page, cropBox: cropBox, scale: scale)
        }.value
    }

    func extractBlocks(from document: PDFDocument, pageIndex: Int) async -> [EditablePDFTextBlock] {
        await Task.detached(priority: .userInitiated) {
            guard let page = document.page(at: pageIndex) else { return [] }
            let cropBox = page.bounds(for: .cropBox)
            guard cropBox.width > 0, cropBox.height > 0 else { return [] }

            let sampleImage = Self.renderCropBoxImage(page: page, cropBox: cropBox, scale: 1.5)
            let pixelSampler = sampleImage.flatMap { PageBackgroundSampler(image: $0) }
            let embeddedPageFonts = Self.extractEmbeddedBaseFonts(from: page)

            // 1. Primary path: Native vector PDF text via PDFSelection.selectionsByLine()
            if let fullSelection = page.selection(for: cropBox) {
                let lineSelections = fullSelection.selectionsByLine()
                var rawLines: [EditablePDFTextBlock] = []

                for sel in lineSelections {
                    let text = (sel.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !text.isEmpty else { continue }
                    let pdfBounds = Self.tightGlyphBounds(for: sel, on: page)
                    guard pdfBounds.width > 1.0, pdfBounds.height > 1.0 else { continue }

                    // Normalize strictly against cropBox (top-left origin) -> 0.00px alignment with rendered page!
                    let normRect = CGRect(
                        x: max(0, min(1, (pdfBounds.minX - cropBox.minX) / cropBox.width)),
                        y: max(0, min(1, 1.0 - ((pdfBounds.maxY - cropBox.minY) / cropBox.height))),
                        width: min(1, pdfBounds.width / cropBox.width),
                        height: min(1, pdfBounds.height / cropBox.height)
                    )
                    guard normRect.width > 0.003, normRect.height > 0.003 else { continue }

                    let style = Self.identifyStyle(
                        from: sel.attributedString,
                        embeddedPageFonts: embeddedPageFonts,
                        fallbackHeight: pdfBounds.height
                    )
                    let bg = pixelSampler?.sampleBackgroundColor(around: normRect) ?? .white

                    rawLines.append(
                        EditablePDFTextBlock(
                            pageIndex: pageIndex,
                            originalNormalizedRect: normRect,
                            originalText: text,
                            fontFamily: style.family,
                            exactPostScriptFontName: style.exactPostScriptName,
                            detectedPDFOriginalFontName: style.detectedOriginalName,
                            fontMatchQuality: style.matchQuality,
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

                if !rawLines.isEmpty {
                    // Keep each text line tight to its actual characters (only merge tiny horizontal kerning splits on the same line)
                    return Self.mergeSameLineFragments(rawLines)
                }
            }

            // 2. Fallback path: Scanned PDF -> Apple Vision OCR text detection
            guard let cgImage = sampleImage?.cgImage else { return [] }
            let fallbackFont = embeddedPageFonts.first.map { PDFFontMatcher.match(rawFontName: $0) }
            return Self.extractBlocksWithVision(
                cgImage: cgImage,
                cropBox: cropBox,
                pageIndex: pageIndex,
                pixelSampler: pixelSampler,
                fallbackMatch: fallbackFont
            )
        }.value
    }

    // MARK: - Character-Tight Glyph Bounds (Eliminates Oversized Whitespace Boxes)

    private static func tightGlyphBounds(for selection: PDFSelection, on page: PDFPage) -> CGRect {
        let fallback = selection.bounds(for: page)
        guard let pageString = page.string as NSString?, pageString.length > 0 else {
            return fallback
        }

        let rangeCount = selection.numberOfTextRanges(on: page)
        guard rangeCount > 0 else { return fallback }

        var tightRect = CGRect.null
        for rIdx in 0..<rangeCount {
            let nsRange = selection.range(at: rIdx, on: page)
            guard nsRange.location != NSNotFound, nsRange.length > 0 else { continue }
            let upper = min(nsRange.location + nsRange.length, pageString.length)
            for charIdx in nsRange.location..<upper {
                let codeUnit = pageString.character(at: charIdx)
                if let scalar = UnicodeScalar(codeUnit), CharacterSet.whitespacesAndNewlines.contains(scalar) {
                    continue
                }
                let charRect = page.characterBounds(at: charIdx)
                if charRect.width > 0.2 && charRect.height > 0.2 {
                    tightRect = tightRect.isNull ? charRect : tightRect.union(charRect)
                }
            }
        }
        return tightRect.isNull ? fallback : tightRect
    }

    // MARK: - Direct CGPDFPage Font Resource Inspection

    /// Reads real `/Resources -> /Font -> /BaseFont` names directly from the PDF page dictionary.
    private static func extractEmbeddedBaseFonts(from page: PDFPage) -> [String] {
        guard let cgPage = page.pageRef, let pageDict = cgPage.dictionary else { return [] }
        var resourcesDict: CGPDFDictionaryRef?
        guard CGPDFDictionaryGetDictionary(pageDict, "Resources", &resourcesDict), let resources = resourcesDict else {
            return []
        }
        var fontDict: CGPDFDictionaryRef?
        guard CGPDFDictionaryGetDictionary(resources, "Font", &fontDict), let fonts = fontDict else {
            return []
        }

        final class Collector {
            var names: [String] = []
        }
        let collector = Collector()
        let info = Unmanaged.passUnretained(collector).toOpaque()

        CGPDFDictionaryApplyFunction(fonts, { _, value, context in
            guard let context else { return }
            let box = Unmanaged<Collector>.fromOpaque(context).takeUnretainedValue()
            var entryDict: CGPDFDictionaryRef?
            if CGPDFObjectGetValue(value, .dictionary, &entryDict), let dict = entryDict {
                var baseFontCString: UnsafePointer<Int8>?
                if CGPDFDictionaryGetName(dict, "BaseFont", &baseFontCString), let cStr = baseFontCString {
                    let name = String(cString: cStr)
                    if !name.isEmpty && !box.names.contains(name) {
                        box.names.append(name)
                    }
                }
            }
        }, info)

        return collector.names
    }

    // MARK: - Clean Same-Line & Paragraph Grouping (Eliminates Overlapping Messy Boxes)

    private static func mergeSameLineFragments(_ blocks: [EditablePDFTextBlock]) -> [EditablePDFTextBlock] {
        let sorted = blocks.sorted {
            if abs($0.originalNormalizedRect.midY - $1.originalNormalizedRect.midY) > 0.009 {
                return $0.originalNormalizedRect.midY < $1.originalNormalizedRect.midY
            }
            return $0.originalNormalizedRect.minX < $1.originalNormalizedRect.minX
        }

        var merged: [EditablePDFTextBlock] = []
        for item in sorted {
            if var prev = merged.last {
                let sameBaseline = abs(prev.originalNormalizedRect.midY - item.originalNormalizedRect.midY) < max(prev.originalNormalizedRect.height * 0.45, 0.008)
                let horizontalGap = item.originalNormalizedRect.minX - prev.originalNormalizedRect.maxX
                let closeHorizontally = horizontalGap >= -0.01 && horizontalGap <= 0.028
                let compatibleFont = abs(prev.fontSize - item.fontSize) <= 1.5 && prev.fontFamily == item.fontFamily

                if sameBaseline && closeHorizontally && compatibleFont {
                    let unionRect = prev.originalNormalizedRect.union(item.originalNormalizedRect)
                    let spacer = horizontalGap > 0.003 ? " " : ""
                    prev = EditablePDFTextBlock(
                        pageIndex: prev.pageIndex,
                        originalNormalizedRect: unionRect,
                        originalText: prev.originalText + spacer + item.originalText,
                        fontFamily: prev.fontFamily,
                        exactPostScriptFontName: prev.exactPostScriptFontName,
                        detectedPDFOriginalFontName: prev.detectedPDFOriginalFontName,
                        fontMatchQuality: prev.fontMatchQuality,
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
            merged.append(item)
        }
        return merged
    }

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
                let sameColumn = abs(prev.originalNormalizedRect.minX - line.originalNormalizedRect.minX) < 0.022
                let verticalGap = line.originalNormalizedRect.minY - prev.originalNormalizedRect.maxY
                let maxGap = max(prev.originalNormalizedRect.height * 0.65, 0.011)
                let sameStyle = abs(prev.fontSize - line.fontSize) <= 1.0
                    && prev.isBold == line.isBold
                    && prev.isItalic == line.isItalic
                    && prev.fontFamily == line.fontFamily
                let paragraphWidth = prev.originalNormalizedRect.width > 0.28 && line.originalNormalizedRect.width > 0.14

                if sameColumn && verticalGap >= -0.004 && verticalGap <= maxGap && sameStyle && paragraphWidth {
                    let unionRect = prev.originalNormalizedRect.union(line.originalNormalizedRect)
                    prev = EditablePDFTextBlock(
                        pageIndex: prev.pageIndex,
                        originalNormalizedRect: unionRect,
                        originalText: prev.originalText + "\n" + line.originalText,
                        fontFamily: prev.fontFamily,
                        exactPostScriptFontName: prev.exactPostScriptFontName,
                        detectedPDFOriginalFontName: prev.detectedPDFOriginalFontName,
                        fontMatchQuality: prev.fontMatchQuality,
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

    // MARK: - Dominant Font & Color Identification

    private struct IdentifiedStyle {
        var family: PDFFontFamily
        var exactPostScriptName: String?
        var detectedOriginalName: String
        var matchQuality: FontMatchQuality
        var fontSize: CGFloat
        var isBold: Bool
        var isItalic: Bool
        var isUnderlined: Bool
        var textColor: RGBAColor
    }

    private static func identifyStyle(
        from attributed: NSAttributedString?,
        embeddedPageFonts: [String],
        fallbackHeight: CGFloat
    ) -> IdentifiedStyle {
        let clampedFallback = min(max(round(fallbackHeight * 0.78), 8), 48)
        guard let attr = attributed, attr.length > 0 else {
            let fallbackName = embeddedPageFonts.first ?? "HelveticaNeue"
            let m = PDFFontMatcher.match(rawFontName: fallbackName)
            return IdentifiedStyle(
                family: m.family,
                exactPostScriptName: m.exactInstalledPostScriptName,
                detectedOriginalName: m.cleanedOriginalName,
                matchQuality: m.quality,
                fontSize: clampedFallback,
                isBold: m.isBold,
                isItalic: m.isItalic,
                isUnderlined: false,
                textColor: .black
            )
        }

        // Find the longest non-whitespace attributed run so leading spaces never skew font detection
        var bestAttrs: [NSAttributedString.Key: Any] = attr.attributes(at: 0, effectiveRange: nil)
        var bestLength = 0
        attr.enumerateAttributes(in: NSRange(location: 0, length: attr.length), options: []) { attrs, range, _ in
            let sub = (attr.string as NSString).substring(with: range).trimmingCharacters(in: .whitespacesAndNewlines)
            if sub.count > bestLength {
                bestLength = sub.count
                bestAttrs = attrs
            }
        }

        var fontSize: CGFloat = clampedFallback
        var rawFontName = embeddedPageFonts.first ?? "HelveticaNeue"
        var traits: UIFontDescriptor.SymbolicTraits = []

        if let font = bestAttrs[.font] as? UIFont {
            fontSize = min(max(round(font.pointSize), 8), 48)
            rawFontName = font.fontName
            traits = font.fontDescriptor.symbolicTraits

            // If PDFKit returned a generic fallback font, prefer matching an embedded BaseFont from the page
            let lowerName = rawFontName.lowercased()
            if (lowerName.hasPrefix(".") || lowerName == "helvetica") && !embeddedPageFonts.isEmpty {
                if let better = embeddedPageFonts.first(where: { !PDFFontMatcher.cleanPDFSubsetPrefix($0).isEmpty }) {
                    rawFontName = better
                }
            }
        }

        let matched = PDFFontMatcher.match(rawFontName: rawFontName, traits: traits)
        let isUnderlined = (bestAttrs[.underlineStyle] as? Int ?? 0) != 0

        var textColor = RGBAColor.black
        if let uiColor = bestAttrs[.foregroundColor] as? UIColor {
            textColor = RGBAColor(uiColor: uiColor)
        }

        return IdentifiedStyle(
            family: matched.family,
            exactPostScriptName: matched.exactInstalledPostScriptName,
            detectedOriginalName: matched.cleanedOriginalName,
            matchQuality: matched.quality,
            fontSize: fontSize,
            isBold: matched.isBold,
            isItalic: matched.isItalic,
            isUnderlined: isUnderlined,
            textColor: textColor
        )
    }

    // MARK: - Vision OCR Fallback for Scanned PDFs

    private static func extractBlocksWithVision(
        cgImage: CGImage,
        cropBox: CGRect,
        pageIndex: Int,
        pixelSampler: PageBackgroundSampler?,
        fallbackMatch: PDFFontMatcher.MatchResult?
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
            let estFontSize = min(max(round(normRect.height * cropBox.height * 0.78), 9), 38)
            let bg = pixelSampler?.sampleBackgroundColor(around: normRect) ?? .white
            return EditablePDFTextBlock(
                pageIndex: pageIndex,
                originalNormalizedRect: normRect,
                originalText: text,
                fontFamily: fallbackMatch?.family ?? .helveticaNeue,
                exactPostScriptFontName: nil,
                detectedPDFOriginalFontName: fallbackMatch?.cleanedOriginalName ?? "Scanned Text",
                fontMatchQuality: .ocrDetected,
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

    private static func renderCropBoxImage(page: PDFPage, cropBox: CGRect, scale: CGFloat) -> UIImage? {
        let size = CGSize(width: max(cropBox.width * scale, 1), height: max(cropBox.height * scale, 1))
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1.0
        fmt.opaque = true
        return UIGraphicsImageRenderer(size: size, format: fmt).image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            ctx.cgContext.saveGState()
            ctx.cgContext.scaleBy(x: scale, y: scale)
            ctx.cgContext.translateBy(x: -cropBox.minX, y: cropBox.maxY)
            ctx.cgContext.scaleBy(x: 1.0, y: -1.0)
            page.draw(with: .cropBox, to: ctx.cgContext)
            ctx.cgContext.restoreGState()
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
