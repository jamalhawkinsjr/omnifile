import Foundation

/// Optional Hybrid Cloud Worker client for proprietary/heavy conversions (DOCX/XLSX/PPTX/EPUB/MKV/MP3/7Z/RAR)
/// backed by the included self-hosted Docker worker (LibreOffice + FFmpeg + Pandoc + Calibre + Ghostscript).
final class CloudConversionService {
    static let shared = CloudConversionService()
    private init() {}

    func convert(
        sourceURL: URL,
        targetFormat: FileFormat,
        endpointBaseURL: String,
        outputURL: URL
    ) async throws -> URL {
        let trimmed = endpointBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let endpoint = URL(string: trimmed.hasSuffix("/") ? "\(trimmed)convert" : "\(trimmed)/convert") else {
            let src = FileFormat.detect(from: sourceURL).displayName
            throw ConverterEngineError.cloudWorkerNotConfigured("\(src) → \(targetFormat.displayName)")
        }

        let boundary = "Boundary-\(UUID().uuidString)"
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 180

        let fileData = try Data(contentsOf: sourceURL)
        var body = Data()
        body.append(Data("--\(boundary)\r\n".utf8))
        body.append(Data("Content-Disposition: form-data; name=\"target_format\"\r\n\r\n".utf8))
        body.append(Data("\(targetFormat.fileExtension)\r\n".utf8))

        body.append(Data("--\(boundary)\r\n".utf8))
        body.append(Data("Content-Disposition: form-data; name=\"file\"; filename=\"\(sourceURL.lastPathComponent)\"\r\n".utf8))
        body.append(Data("Content-Type: application/octet-stream\r\n\r\n".utf8))
        body.append(fileData)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))

        request.httpBody = body

        let (responseData, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let msg = String(data: responseData, encoding: .utf8) ?? "Unexpected server response"
            throw ConverterEngineError.serverError(msg)
        }

        try responseData.write(to: outputURL, options: .atomic)
        return outputURL
    }
}
