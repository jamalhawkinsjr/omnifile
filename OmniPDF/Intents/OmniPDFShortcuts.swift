import AppIntents
import Foundation
import UniformTypeIdentifiers

struct MergePDFsIntent: AppIntent {
    static var title: LocalizedStringResource = "Merge PDFs in OmniPDF"
    static var description = IntentDescription("Combines multiple PDFs or images into a single PDF document.")

    @Parameter(title: "Files", supportedTypeIdentifiers: ["com.adobe.pdf", "public.image"])
    var files: [IntentFile]

    func perform() async throws -> some IntentResult & ReturnsValue<IntentFile> {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        var inputURLs: [URL] = []
        for (idx, file) in files.enumerated() {
            let ext = file.type?.preferredFilenameExtension ?? "pdf"
            let url = tempDir.appendingPathComponent("input_\(idx).\(ext)")
            try file.data.write(to: url)
            inputURLs.append(url)
        }

        let items = PDFEngine.shared.expandToPageItems(from: inputURLs)
        let outURL = tempDir.appendingPathComponent("Merged_Shortcut.pdf")
        let produced = try PDFEngine.shared.merge(items: items, addPageNumbers: false, matchA4Width: true, outputURL: outURL)
        let outData = try Data(contentsOf: produced)
        return .result(value: IntentFile(data: outData, filename: "Merged.pdf", type: .pdf))
    }
}

struct CompressPDFIntent: AppIntent {
    static var title: LocalizedStringResource = "Compress PDF in OmniPDF"
    static var description = IntentDescription("Compresses a PDF file on-device using Recommended quality.")

    @Parameter(title: "PDF File", supportedTypeIdentifiers: ["com.adobe.pdf"])
    var file: IntentFile

    func perform() async throws -> some IntentResult & ReturnsValue<IntentFile> {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        let inputURL = tempDir.appendingPathComponent("source.pdf")
        try file.data.write(to: inputURL)

        let outURL = tempDir.appendingPathComponent("Compressed.pdf")
        let produced = try await PDFCompressionEngine.shared.compress(
            sourceURL: inputURL,
            preset: .recommended,
            outputURL: outURL
        ) { _ in }
        let outData = try Data(contentsOf: produced)
        return .result(value: IntentFile(data: outData, filename: "Compressed.pdf", type: .pdf))
    }
}

struct OmniPDFShortcutsProvider: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: MergePDFsIntent(),
            phrases: ["Merge PDFs with \(.applicationName)"],
            shortTitle: "Merge PDFs",
            systemImageName: "doc.on.doc.fill"
        )
        AppShortcut(
            intent: CompressPDFIntent(),
            phrases: ["Compress PDF with \(.applicationName)"],
            shortTitle: "Compress PDF",
            systemImageName: "arrow.down.right.and.arrow.up.left"
        )
    }
}
