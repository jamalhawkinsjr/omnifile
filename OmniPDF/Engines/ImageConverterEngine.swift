import Foundation
import ImageIO
import UniformTypeIdentifiers
import UIKit
import PDFKit

enum ConverterEngineError: LocalizedError {
    case unsupportedConversion(String, String)
    case readFailed(String)
    case writeFailed(String)
    case cloudWorkerNotConfigured(String)
    case serverError(String)

    var errorDescription: String? {
        switch self {
        case .unsupportedConversion(let from, let to):
            return "Conversion from \(from) to \(to) is not supported natively. Configure an optional Cloud Worker in Settings for full Office/Legacy format support."
        case .readFailed(let msg): return "Failed to read input: \(msg)"
        case .writeFailed(let msg): return "Failed to write output: \(msg)"
        case .cloudWorkerNotConfigured(let pair):
            return "\(pair) requires the optional Hybrid Cloud Worker (LibreOffice/FFmpeg/Calibre). Set your server URL in Settings or deploy the included OptionalCloudWorker Docker container."
        case .serverError(let msg): return "Cloud Worker error: \(msg)"
        }
    }
}

final class ImageConverterEngine {
    static let shared = ImageConverterEngine()
    private init() {}

    /// Converts an image file between HEIC, JPG, PNG, TIFF, BMP, GIF, or to PDF, with optional EXIF/GPS stripping.
    func convertImage(
        sourceURL: URL,
        to target: FileFormat,
        quality: OutputQualityPreset,
        stripMetadata: Bool,
        outputURL: URL
    ) throws -> URL {
        if target == .pdf {
            guard let image = UIImage(contentsOfFile: sourceURL.path) else {
                throw ConverterEngineError.readFailed("Invalid image file.")
            }
            let bounds = CGRect(origin: .zero, size: image.size)
            let pdfData = UIGraphicsPDFRenderer(bounds: bounds).pdfData { ctx in
                ctx.beginPage()
                image.draw(in: bounds)
            }
            try pdfData.write(to: outputURL, options: .atomic)
            return outputURL
        }

        guard let source = CGImageSourceCreateWithURL(sourceURL as CFURL, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw ConverterEngineError.readFailed("Unable to decode image via ImageIO.")
        }

        let targetUTType: UTType
        switch target {
        case .jpg: targetUTType = .jpeg
        case .png: targetUTType = .png
        case .heic: targetUTType = .heic
        case .tiff: targetUTType = .tiff
        case .bmp: targetUTType = .bmp
        case .gif: targetUTType = .gif
        default:
            throw ConverterEngineError.unsupportedConversion(FileFormat.detect(from: sourceURL).displayName, target.displayName)
        }

        guard let destination = CGImageDestinationCreateWithURL(outputURL as CFURL, targetUTType.identifier as CFString, 1, nil) else {
            throw ConverterEngineError.writeFailed("Unable to initialize ImageIO destination for \(target.displayName).")
        }

        var properties: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: quality.compressionQuality
        ]

        if !stripMetadata, let srcProps = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] {
            for (k, v) in srcProps where k != kCGImageDestinationLossyCompressionQuality {
                properties[k] = v
            }
        } else if stripMetadata {
            properties[kCGImagePropertyGPSDictionary] = kCFNull
            properties[kCGImagePropertyExifDictionary] = kCFNull
        }

        CGImageDestinationAddImage(destination, cgImage, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            throw ConverterEngineError.writeFailed("ImageIO failed to encode \(target.displayName).")
        }
        return outputURL
    }

    /// Exports every page of a PDF as individual images (PNG/JPG/HEIC/TIFF) in `outputDirectory`.
    func pdfToImages(
        sourceURL: URL,
        target: FileFormat,
        quality: OutputQualityPreset,
        dpi: CGFloat = 150,
        outputDirectory: URL
    ) throws -> [URL] {
        guard let doc = PDFDocument(url: sourceURL) else {
            throw PDFEngineError.invalidDocument
        }
        let stem = sourceURL.deletingPathExtension().lastPathComponent
        let scale = dpi / 72.0
        var results: [URL] = []

        for idx in 0..<doc.pageCount {
            guard let page = doc.page(at: idx) else { continue }
            let rect = page.bounds(for: .mediaBox)
            let px = CGSize(width: max(rect.width * scale, 1), height: max(rect.height * scale, 1))
            let fmt = UIGraphicsImageRendererFormat()
            fmt.scale = 1.0
            let rendered = UIGraphicsImageRenderer(size: px, format: fmt).image { ctx in
                UIColor.white.setFill()
                ctx.fill(CGRect(origin: .zero, size: px))
                ctx.cgContext.scaleBy(x: scale, y: scale)
                ctx.cgContext.translateBy(x: 0, y: rect.height)
                ctx.cgContext.scaleBy(x: 1.0, y: -1.0)
                page.draw(with: .mediaBox, to: ctx.cgContext)
            }

            let tempPNG = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
            guard let pngData = rendered.pngData() else { continue }
            try pngData.write(to: tempPNG)
            defer { try? FileManager.default.removeItem(at: tempPNG) }

            let outURL = outputDirectory.appendingPathComponent("\(stem)_page_\(idx + 1).\(target.fileExtension)")
            if FileManager.default.fileExists(atPath: outURL.path) {
                try? FileManager.default.removeItem(at: outURL)
            }
            let final = try convertImage(sourceURL: tempPNG, to: target, quality: quality, stripMetadata: true, outputURL: outURL)
            results.append(final)
        }
        return results
    }
}
