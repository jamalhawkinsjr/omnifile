import Foundation

final class UniversalConverterRouter {
    static let shared = UniversalConverterRouter()
    private init() {}

    /// Routes any supported file conversion to the optimal On-Device native Apple engine,
    /// falling back to the optional Hybrid Cloud Worker only when needed.
    func convert(
        sourceURL: URL,
        to target: FileFormat,
        quality: OutputQualityPreset,
        stripMetadata: Bool,
        preferOnDevice: Bool,
        cloudEndpoint: String,
        outputDirectory: URL
    ) async throws -> [URL] {
        let source = FileFormat.detect(from: sourceURL)
        let stem = sourceURL.deletingPathExtension().lastPathComponent
        let defaultOutput = outputDirectory.appendingPathComponent("\(stem)_converted.\(target.fileExtension)")
        if FileManager.default.fileExists(atPath: defaultOutput.path) {
            try? FileManager.default.removeItem(at: defaultOutput)
        }

        let mode = source.executionMode(to: target)
        if mode == .cloudWorker {
            let out = try await CloudConversionService.shared.convert(
                sourceURL: sourceURL,
                targetFormat: target,
                endpointBaseURL: cloudEndpoint,
                outputURL: defaultOutput
            )
            return [out]
        }

        // Dispatch to On-Device Native Apple Frameworks
        if source == .pdf && target.category == .image {
            return try ImageConverterEngine.shared.pdfToImages(
                sourceURL: sourceURL,
                target: target,
                quality: quality,
                outputDirectory: outputDirectory
            )
        }

        if source.category == .image {
            let out = try ImageConverterEngine.shared.convertImage(
                sourceURL: sourceURL,
                to: target,
                quality: quality,
                stripMetadata: stripMetadata,
                outputURL: defaultOutput
            )
            return [out]
        }

        if source.category == .video {
            let out = try await MediaConverterEngine.shared.convertVideo(
                sourceURL: sourceURL,
                to: target,
                quality: quality,
                outputURL: defaultOutput
            )
            return [out]
        }

        if source.category == .audio {
            let out = try await MediaConverterEngine.shared.convertAudio(
                sourceURL: sourceURL,
                to: target,
                outputURL: defaultOutput
            )
            return [out]
        }

        if source.category == .data {
            let out = try await MainActor.run {
                try DocumentDataEngine.shared.convertStructuredData(
                    sourceURL: sourceURL,
                    from: source,
                    to: target,
                    outputURL: defaultOutput
                )
            }
            return [out]
        }

        if source.category == .document {
            let out = try await MainActor.run {
                try DocumentDataEngine.shared.convertDocument(
                    sourceURL: sourceURL,
                    from: source,
                    to: target,
                    outputURL: defaultOutput
                )
            }
            return [out]
        }

        if source.category == .archive {
            let out = try Archive3DEngine.shared.compressOrPackage(
                sourceURLs: [sourceURL],
                to: target,
                outputURL: defaultOutput
            )
            return [out]
        }

        if source.category == .threeDEbook {
            let out = try Archive3DEngine.shared.convert3DModel(
                sourceURL: sourceURL,
                to: target,
                outputURL: defaultOutput
            )
            return [out]
        }

        throw ConverterEngineError.unsupportedConversion(source.displayName, target.displayName)
    }
}
