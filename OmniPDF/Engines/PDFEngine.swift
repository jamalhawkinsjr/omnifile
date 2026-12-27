import Foundation
import PDFKit
import UIKit
import CoreGraphics
import PencilKit

enum PDFEngineError: LocalizedError {
    case invalidDocument
    case emptyInput
    case invalidPageRange(String)
    case wrongPassword
    case writeFailed

    var errorDescription: String? {
        switch self {
        case .invalidDocument: return "Unable to open the selected PDF document."
        case .emptyInput: return "Please select at least one file or page."
        case .invalidPageRange(let range): return "Invalid page range: \(range)"
        case .wrongPassword: return "Incorrect password. Unable to unlock PDF."
        case .writeFailed: return "Failed to write the output PDF file."
        }
    }
}

struct PDFTextBoxOverlay: Identifiable, Hashable {
    let id = UUID()
    var text: String
    var normalizedOrigin: CGPoint // 0...1 top-left space
    var fontSize: CGFloat
    var colorHex: String
}

struct PDFRedactionOverlay: Identifiable, Hashable {
    let id = UUID()
    var normalizedRect: CGRect // 0...1 top-left space
}

enum PageNumberPosition: String, CaseIterable, Identifiable {
    case bottomCenter = "Bottom Center"
    case bottomRight = "Bottom Right"
    case topRight = "Top Right"

    var id: String { rawValue }
}

final class PDFEngine {
    static let shared = PDFEngine()
    private init() {}

    // MARK: - Build MergePageItems from imported URLs

    func expandToPageItems(from urls: [URL]) -> [MergePageItem] {
        var result: [MergePageItem] = []
        for url in urls {
            let format = FileFormat.detect(from: url)
            if format == .pdf, let doc = PDFDocument(url: url) {
                for idx in 0..<doc.pageCount {
                    result.append(
                        MergePageItem(
                            sourceURL: url,
                            sourceName: url.lastPathComponent,
                            sourceFormat: .pdf,
                            pageIndex: idx
                        )
                    )
                }
            } else {
                result.append(
                    MergePageItem(
                        sourceURL: url,
                        sourceName: url.lastPathComponent,
                        sourceFormat: format,
                        pageIndex: 0
                    )
                )
            }
        }
        return result
    }

    // MARK: - Merge & Organize (Supports PDFs, Images, Text, Blank Pages)

    func merge(
        items: [MergePageItem],
        addPageNumbers: Bool,
        matchA4Width: Bool,
        outputURL: URL
    ) throws -> URL {
        guard !items.isEmpty else { throw PDFEngineError.emptyInput }

        let a4Size = CGSize(width: 595.2, height: 841.8) // 72 DPI A4
        let outDoc = PDFDocument()
        var docCache: [URL: PDFDocument] = [:]

        for item in items {
            let page: PDFPage?
            if item.isBlankPage {
                page = makeBlankPage(size: a4Size)
            } else if item.sourceFormat == .pdf {
                let srcDoc = docCache[item.sourceURL] ?? PDFDocument(url: item.sourceURL)
                if let srcDoc { docCache[item.sourceURL] = srcDoc }
                if let srcPage = srcDoc?.page(at: item.pageIndex)?.copy() as? PDFPage {
                    if item.rotationDegrees != 0 {
                        srcPage.rotation = (srcPage.rotation + item.rotationDegrees) % 360
                    }
                    page = matchA4Width ? normalizePageToA4(srcPage, targetSize: a4Size) : srcPage
                } else {
                    page = nil
                }
            } else if item.sourceFormat.category == .image, let image = UIImage(contentsOfFile: item.sourceURL.path) {
                let rotated = rotateImage(image, degrees: item.rotationDegrees)
                page = makePDFPage(from: rotated, fitA4: matchA4Width, a4Size: a4Size)
            } else if let text = try? String(contentsOf: item.sourceURL, encoding: .utf8) {
                page = makeTextPDFPage(text: text, pageSize: a4Size)
            } else {
                page = nil
            }

            if let page {
                outDoc.insert(page, at: outDoc.pageCount)
            }
        }

        guard outDoc.pageCount > 0 else { throw PDFEngineError.emptyInput }

        if addPageNumbers {
            let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".pdf")
            guard outDoc.write(to: tempURL) else { throw PDFEngineError.writeFailed }
            defer { try? FileManager.default.removeItem(at: tempURL) }
            return try self.addPageNumbers(sourceURL: tempURL, position: .bottomCenter, prefix: "Page ", outputURL: outputURL)
        } else {
            guard outDoc.write(to: outputURL) else { throw PDFEngineError.writeFailed }
            return outputURL
        }
    }

    // MARK: - Split PDF by Range (e.g. "1-3, 5, 7-9")

    func split(
        sourceURL: URL,
        rangeExpression: String,
        outputDirectory: URL
    ) throws -> [URL] {
        guard let doc = PDFDocument(url: sourceURL) else { throw PDFEngineError.invalidDocument }
        let totalPages = doc.pageCount
        guard totalPages > 0 else { throw PDFEngineError.emptyInput }

        let groups = try parsePageRanges(rangeExpression, maxPage: totalPages)
        let stem = sourceURL.deletingPathExtension().lastPathComponent
        var outputs: [URL] = []

        for (index, pageNumbers) in groups.enumerated() {
            let partDoc = PDFDocument()
            for oneBased in pageNumbers {
                if let page = doc.page(at: oneBased - 1)?.copy() as? PDFPage {
                    partDoc.insert(page, at: partDoc.pageCount)
                }
            }
            let outURL = outputDirectory.appendingPathComponent("\(stem)_part\(index + 1).pdf")
            if FileManager.default.fileExists(atPath: outURL.path) {
                try? FileManager.default.removeItem(at: outURL)
            }
            guard partDoc.write(to: outURL) else { throw PDFEngineError.writeFailed }
            outputs.append(outURL)
        }
        return outputs
    }

    func parsePageRanges(_ expression: String, maxPage: Int) throws -> [[Int]] {
        let trimmed = expression.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            // Default: split every single page
            return (1...maxPage).map { [$0] }
        }
        let tokens = trimmed.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        var groups: [[Int]] = []
        for token in tokens {
            if token.contains("-") {
                let bounds = token.split(separator: "-").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
                guard bounds.count == 2, bounds[0] >= 1, bounds[1] <= maxPage, bounds[0] <= bounds[1] else {
                    throw PDFEngineError.invalidPageRange(token)
                }
                groups.append(Array(bounds[0]...bounds[1]))
            } else if let single = Int(token), single >= 1, single <= maxPage {
                groups.append([single])
            } else {
                throw PDFEngineError.invalidPageRange(token)
            }
        }
        return groups
    }

    // MARK: - Crop Margins

    func cropMargins(sourceURL: URL, insetPoints: CGFloat, outputURL: URL) throws -> URL {
        guard let doc = PDFDocument(url: sourceURL) else { throw PDFEngineError.invalidDocument }
        for idx in 0..<doc.pageCount {
            guard let page = doc.page(at: idx) else { continue }
            let box = page.bounds(for: .mediaBox)
            let cropped = box.insetBy(dx: min(insetPoints, box.width * 0.25), dy: min(insetPoints, box.height * 0.25))
            page.setBounds(cropped, for: .cropBox)
        }
        guard doc.write(to: outputURL) else { throw PDFEngineError.writeFailed }
        return outputURL
    }

    // MARK: - Watermark

    func addWatermark(
        sourceURL: URL,
        text: String,
        fontSize: CGFloat = 48,
        opacity: CGFloat = 0.22,
        angleDegrees: CGFloat = -35,
        outputURL: URL
    ) throws -> URL {
        guard let doc = PDFDocument(url: sourceURL) else { throw PDFEngineError.invalidDocument }

        let data = renderModifiedPDF(doc: doc) { cgContext, pageRect, _ in
            cgContext.saveGState()
            cgContext.translateBy(x: pageRect.midX, y: pageRect.midY)
            cgContext.rotate(by: angleDegrees * .pi / 180)

            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: fontSize, weight: .bold),
                .foregroundColor: UIColor(red: 229/255, green: 50/255, blue: 45/255, alpha: opacity)
            ]
            let attributed = NSAttributedString(string: text, attributes: attrs)
            let size = attributed.size()
            attributed.draw(at: CGPoint(x: -size.width / 2, y: -size.height / 2))
            cgContext.restoreGState()
        }

        try data.write(to: outputURL, options: .atomic)
        return outputURL
    }

    // MARK: - Page Numbers

    func addPageNumbers(
        sourceURL: URL,
        position: PageNumberPosition,
        prefix: String = "",
        outputURL: URL
    ) throws -> URL {
        guard let doc = PDFDocument(url: sourceURL) else { throw PDFEngineError.invalidDocument }
        let total = doc.pageCount

        let data = renderModifiedPDF(doc: doc) { _, pageRect, pageIndex in
            let label = "\(prefix)\(pageIndex + 1) / \(total)"
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 11, weight: .medium),
                .foregroundColor: UIColor.darkGray
            ]
            let attributed = NSAttributedString(string: label, attributes: attrs)
            let size = attributed.size()
            let margin: CGFloat = 24
            let origin: CGPoint
            switch position {
            case .bottomCenter:
                origin = CGPoint(x: (pageRect.width - size.width) / 2, y: pageRect.height - margin - size.height)
            case .bottomRight:
                origin = CGPoint(x: pageRect.width - margin - size.width, y: pageRect.height - margin - size.height)
            case .topRight:
                origin = CGPoint(x: pageRect.width - margin - size.width, y: margin)
            }
            attributed.draw(at: origin)
        }

        try data.write(to: outputURL, options: .atomic)
        return outputURL
    }

    // MARK: - Bake Apple Pencil, Acrobat Text Edits, Signature & Permanent Redaction

    func saveEdits(
        sourceURL: URL,
        drawingsByPage: [Int: PKDrawing],
        editedTextBlocksByPage: [Int: [EditablePDFTextBlock]] = [:],
        textBoxesByPage: [Int: [PDFTextBoxOverlay]] = [:],
        redactionsByPage: [Int: [PDFRedactionOverlay]],
        signatureImage: UIImage?,
        signaturePageIndex: Int?,
        signatureNormalizedRect: CGRect?,
        outputURL: URL
    ) throws -> URL {
        guard let doc = PDFDocument(url: sourceURL) else { throw PDFEngineError.invalidDocument }
        let hasAnyRedaction = redactionsByPage.values.contains { !$0.isEmpty }

        if hasAnyRedaction {
            // Permanent redaction: rasterize redacted pages at 200 DPI so underlying PDF text objects are irreversibly stripped.
            let outDoc = PDFDocument()
            for idx in 0..<doc.pageCount {
                guard let page = doc.page(at: idx) else { continue }
                let cropBox = page.bounds(for: .cropBox)
                let localRect = CGRect(origin: .zero, size: cropBox.size)
                let scale: CGFloat = 200.0 / 72.0
                let format = UIGraphicsImageRendererFormat()
                format.scale = 1.0
                let pixelSize = CGSize(width: localRect.width * scale, height: localRect.height * scale)
                let img = UIGraphicsImageRenderer(size: pixelSize, format: format).image { ctx in
                    UIColor.white.setFill()
                    ctx.fill(CGRect(origin: .zero, size: pixelSize))
                    ctx.cgContext.saveGState()
                    ctx.cgContext.scaleBy(x: scale, y: scale)
                    drawPDFPageInUIKitCoords(page: page, in: ctx.cgContext, cropBox: cropBox)
                    drawOverlays(
                        in: ctx.cgContext,
                        pageRect: localRect,
                        pageIndex: idx,
                        drawingsByPage: drawingsByPage,
                        editedTextBlocksByPage: editedTextBlocksByPage,
                        textBoxesByPage: textBoxesByPage,
                        redactionsByPage: redactionsByPage,
                        signatureImage: signatureImage,
                        signaturePageIndex: signaturePageIndex,
                        signatureNormalizedRect: signatureNormalizedRect
                    )
                    ctx.cgContext.restoreGState()
                }
                if let newPage = PDFPage(image: img) {
                    outDoc.insert(newPage, at: outDoc.pageCount)
                }
            }
            guard outDoc.write(to: outputURL) else { throw PDFEngineError.writeFailed }
            return outputURL
        } else {
            let data = renderModifiedPDF(doc: doc) { cgContext, pageRect, idx in
                drawOverlays(
                    in: cgContext,
                    pageRect: pageRect,
                    pageIndex: idx,
                    drawingsByPage: drawingsByPage,
                    editedTextBlocksByPage: editedTextBlocksByPage,
                    textBoxesByPage: textBoxesByPage,
                    redactionsByPage: redactionsByPage,
                    signatureImage: signatureImage,
                    signaturePageIndex: signaturePageIndex,
                    signatureNormalizedRect: signatureNormalizedRect
                )
            }
            try data.write(to: outputURL, options: .atomic)
            return outputURL
        }
    }

    // MARK: - Security: Protect (AES-256), Unlock, Strip Metadata & Flatten

    func protectPDF(
        sourceURL: URL,
        userPassword: String,
        ownerPassword: String,
        outputURL: URL
    ) throws -> URL {
        guard let doc = PDFDocument(url: sourceURL) else { throw PDFEngineError.invalidDocument }
        var options: [PDFDocumentWriteOption: Any] = [:]
        if !userPassword.isEmpty {
            options[.userPasswordOption] = userPassword
        }
        options[.ownerPasswordOption] = ownerPassword.isEmpty ? userPassword : ownerPassword

        guard doc.write(to: outputURL, withOptions: options) else {
            throw PDFEngineError.writeFailed
        }
        return outputURL
    }

    func unlockPDF(sourceURL: URL, password: String, outputURL: URL) throws -> URL {
        guard let doc = PDFDocument(url: sourceURL) else { throw PDFEngineError.invalidDocument }
        if doc.isLocked {
            guard doc.unlock(withPassword: password) else {
                throw PDFEngineError.wrongPassword
            }
        }
        // Re-render into clean unencrypted document
        let cleanDoc = PDFDocument()
        for idx in 0..<doc.pageCount {
            if let page = doc.page(at: idx)?.copy() as? PDFPage {
                cleanDoc.insert(page, at: cleanDoc.pageCount)
            }
        }
        guard cleanDoc.write(to: outputURL) else { throw PDFEngineError.writeFailed }
        return outputURL
    }

    func stripMetadataAndFlatten(sourceURL: URL, flatten: Bool, outputURL: URL) throws -> URL {
        guard let doc = PDFDocument(url: sourceURL) else { throw PDFEngineError.invalidDocument }
        if flatten {
            let data = renderModifiedPDF(doc: doc) { _, _, _ in }
            try data.write(to: outputURL, options: .atomic)
            return outputURL
        } else {
            doc.documentAttributes = [
                PDFDocumentAttribute.titleAttribute: "",
                PDFDocumentAttribute.authorAttribute: "",
                PDFDocumentAttribute.subjectAttribute: "",
                PDFDocumentAttribute.creatorAttribute: "OmniPDF",
                PDFDocumentAttribute.keywordsAttribute: []
            ]
            guard doc.write(to: outputURL) else { throw PDFEngineError.writeFailed }
            return outputURL
        }
    }

    func extractText(sourceURL: URL) throws -> String {
        guard let doc = PDFDocument(url: sourceURL) else { throw PDFEngineError.invalidDocument }
        return doc.string ?? ""
    }

    // MARK: - Private Rendering Helpers

    private func renderModifiedPDF(
        doc: PDFDocument,
        overlayDrawer: (CGContext, CGRect, Int) -> Void
    ) -> Data {
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 595.2, height: 841.8))
        return renderer.pdfData { ctx in
            for idx in 0..<doc.pageCount {
                guard let page = doc.page(at: idx) else { continue }
                let cropBox = page.bounds(for: .cropBox)
                let localRect = CGRect(origin: .zero, size: cropBox.size)
                ctx.beginPage(withBounds: localRect, pageInfo: [:])
                drawPDFPageInUIKitCoords(page: page, in: ctx.cgContext, cropBox: cropBox)
                overlayDrawer(ctx.cgContext, localRect, idx)
            }
        }
    }

    private func drawPDFPageInUIKitCoords(page: PDFPage, in cgContext: CGContext, cropBox: CGRect) {
        cgContext.saveGState()
        UIColor.white.setFill()
        cgContext.fill(CGRect(origin: .zero, size: cropBox.size))
        cgContext.translateBy(x: -cropBox.minX, y: cropBox.maxY)
        cgContext.scaleBy(x: 1.0, y: -1.0)
        page.draw(with: .cropBox, to: cgContext)
        cgContext.restoreGState()
    }

    private func drawOverlays(
        in cgContext: CGContext,
        pageRect: CGRect,
        pageIndex: Int,
        drawingsByPage: [Int: PKDrawing],
        editedTextBlocksByPage: [Int: [EditablePDFTextBlock]],
        textBoxesByPage: [Int: [PDFTextBoxOverlay]],
        redactionsByPage: [Int: [PDFRedactionOverlay]],
        signatureImage: UIImage?,
        signaturePageIndex: Int?,
        signatureNormalizedRect: CGRect?
    ) {
        // 0. Acrobat-style Direct PDF Text Edits (Mask original text with sampled background + draw crisp vector text in exact matched font)
        if let blocks = editedTextBlocksByPage[pageIndex] {
            // Pass 1: Mask out original text rects for edited/moved/deleted native blocks
            for block in blocks where block.hasChanges && !block.isNewBlock {
                let orig = CGRect(
                    x: block.originalNormalizedRect.origin.x * pageRect.width,
                    y: block.originalNormalizedRect.origin.y * pageRect.height,
                    width: block.originalNormalizedRect.width * pageRect.width,
                    height: block.originalNormalizedRect.height * pageRect.height
                ).insetBy(dx: -1.5, dy: -1.2)
                block.backgroundColor.uiColor.setFill()
                cgContext.fill(orig)
            }

            // Pass 2: Draw updated / newly inserted crisp selectable vector PDF text
            for block in blocks where block.hasChanges && !block.isDeleted {
                let targetRect = CGRect(
                    x: block.currentNormalizedRect.origin.x * pageRect.width,
                    y: block.currentNormalizedRect.origin.y * pageRect.height,
                    width: max(block.currentNormalizedRect.width * pageRect.width, 40),
                    height: max(block.currentNormalizedRect.height * pageRect.height, block.fontSize * 1.4)
                )
                let paragraph = NSMutableParagraphStyle()
                paragraph.alignment = block.alignment.nsAlignment
                paragraph.lineBreakMode = .byWordWrapping

                var attrs: [NSAttributedString.Key: Any] = [
                    .font: block.resolvedUIFont(scale: 1.0),
                    .foregroundColor: block.textColor.uiColor,
                    .paragraphStyle: paragraph
                ]
                if block.isUnderlined {
                    attrs[.underlineStyle] = NSUnderlineStyle.single.rawValue
                }

                let attributed = NSAttributedString(string: block.text, attributes: attrs)
                let neededBounds = attributed.boundingRect(
                    with: CGSize(width: targetRect.width, height: CGFloat.greatestFiniteMagnitude),
                    options: [.usesLineFragmentOrigin, .usesFontLeading],
                    context: nil
                )
                let drawRect = CGRect(
                    x: targetRect.minX,
                    y: targetRect.minY,
                    width: max(targetRect.width, ceil(neededBounds.width)),
                    height: max(targetRect.height, ceil(neededBounds.height) + 4)
                )
                attributed.draw(with: drawRect, options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
            }
        }

        // 1. Apple Pencil PKDrawing
        if let drawing = drawingsByPage[pageIndex], !drawing.bounds.isEmpty {
            let drawingImg = drawing.image(from: CGRect(origin: .zero, size: pageRect.size), scale: 2.0)
            drawingImg.draw(in: pageRect)
        }

        // 2. Legacy Simple Text Boxes
        if let boxes = textBoxesByPage[pageIndex] {
            for box in boxes {
                let point = CGPoint(
                    x: box.normalizedOrigin.x * pageRect.width,
                    y: box.normalizedOrigin.y * pageRect.height
                )
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: box.fontSize, weight: .semibold),
                    .foregroundColor: UIColor.black
                ]
                NSAttributedString(string: box.text, attributes: attrs).draw(at: point)
            }
        }

        // 3. Signature
        if let sig = signatureImage, signaturePageIndex == pageIndex, let normRect = signatureNormalizedRect {
            let target = CGRect(
                x: normRect.origin.x * pageRect.width,
                y: normRect.origin.y * pageRect.height,
                width: normRect.width * pageRect.width,
                height: normRect.height * pageRect.height
            )
            sig.draw(in: target)
        }

        // 4. Permanent Black Redaction Boxes
        if let redactions = redactionsByPage[pageIndex] {
            UIColor.black.setFill()
            for redaction in redactions {
                let target = CGRect(
                    x: redaction.normalizedRect.origin.x * pageRect.width,
                    y: redaction.normalizedRect.origin.y * pageRect.height,
                    width: redaction.normalizedRect.width * pageRect.width,
                    height: redaction.normalizedRect.height * pageRect.height
                )
                cgContext.fill(target)
            }
        }
    }

    private func makeBlankPage(size: CGSize) -> PDFPage? {
        let data = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: size)).pdfData { ctx in
            ctx.beginPage()
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
        }
        return PDFDocument(data: data)?.page(at: 0)
    }

    private func normalizePageToA4(_ page: PDFPage, targetSize: CGSize) -> PDFPage {
        let srcRect = page.bounds(for: .mediaBox)
        let data = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: targetSize)).pdfData { ctx in
            ctx.beginPage()
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: targetSize))
            let scale = min(targetSize.width / max(srcRect.width, 1), targetSize.height / max(srcRect.height, 1))
            let drawW = srcRect.width * scale
            let drawH = srcRect.height * scale
            let offsetX = (targetSize.width - drawW) / 2
            let offsetY = (targetSize.height - drawH) / 2

            ctx.cgContext.saveGState()
            ctx.cgContext.translateBy(x: offsetX, y: offsetY + drawH)
            ctx.cgContext.scaleBy(x: scale, y: -scale)
            page.draw(with: .mediaBox, to: ctx.cgContext)
            ctx.cgContext.restoreGState()
        }
        return PDFDocument(data: data)?.page(at: 0) ?? page
    }

    private func makePDFPage(from image: UIImage, fitA4: Bool, a4Size: CGSize) -> PDFPage? {
        let bounds = fitA4 ? CGRect(origin: .zero, size: a4Size) : CGRect(origin: .zero, size: image.size)
        let data = UIGraphicsPDFRenderer(bounds: bounds).pdfData { ctx in
            ctx.beginPage()
            UIColor.white.setFill()
            ctx.fill(bounds)
            let scale = min(bounds.width / max(image.size.width, 1), bounds.height / max(image.size.height, 1))
            let w = image.size.width * scale
            let h = image.size.height * scale
            let drawRect = CGRect(x: (bounds.width - w) / 2, y: (bounds.height - h) / 2, width: w, height: h)
            image.draw(in: drawRect)
        }
        return PDFDocument(data: data)?.page(at: 0)
    }

    private func makeTextPDFPage(text: String, pageSize: CGSize) -> PDFPage? {
        let bounds = CGRect(origin: .zero, size: pageSize)
        let data = UIGraphicsPDFRenderer(bounds: bounds).pdfData { ctx in
            ctx.beginPage()
            let insetRect = bounds.insetBy(dx: 36, dy: 42)
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 12),
                .foregroundColor: UIColor.black
            ]
            NSAttributedString(string: text, attributes: attrs).draw(in: insetRect)
        }
        return PDFDocument(data: data)?.page(at: 0)
    }

    private func rotateImage(_ image: UIImage, degrees: Int) -> UIImage {
        let norm = ((degrees % 360) + 360) % 360
        guard norm != 0 else { return image }
        let radians = CGFloat(norm) * .pi / 180
        let rotatedSize = (norm == 90 || norm == 270)
            ? CGSize(width: image.size.height, height: image.size.width)
            : image.size
        return UIGraphicsImageRenderer(size: rotatedSize).image { ctx in
            ctx.cgContext.translateBy(x: rotatedSize.width / 2, y: rotatedSize.height / 2)
            ctx.cgContext.rotate(by: radians)
            image.draw(in: CGRect(x: -image.size.width / 2, y: -image.size.height / 2, width: image.size.width, height: image.size.height))
        }
    }
}
