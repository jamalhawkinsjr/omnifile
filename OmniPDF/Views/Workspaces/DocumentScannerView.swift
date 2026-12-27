import SwiftUI
import VisionKit
import PDFKit

struct DocumentScannerLauncherView: View {
    @Environment(AppState.self) private var appState
    @State private var showCamera = false
    @State private var autoOCR = true
    @State private var isProcessingOCR = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: "camera.viewfinder")
                .font(.system(size: 56))
                .foregroundStyle(OmniTheme.brandRed)

            Text("Scan Paper Documents to PDF")
                .font(.title3.weight(.bold))

            Text("Uses Apple VisionKit with automatic edge detection, perspective correction, and optional multi-language searchable OCR.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 400)

            Toggle("Make scanned PDF searchable (OCR)", isOn: $autoOCR)
                .frame(maxWidth: 320)
                .padding(.vertical, 6)

            if isProcessingOCR {
                ProgressView("Running Vision OCR on scanned pages…")
            } else {
                Button("Open Document Scanner") {
                    if VNDocumentCameraViewController.isSupported {
                        showCamera = true
                    } else {
                        errorMessage = "Document Scanner camera is only available on a physical iPhone or iPad."
                    }
                }
                .buttonStyle(PrimaryRedButtonStyle())
                .frame(maxWidth: 260)
            }
            Spacer()
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(OmniTheme.canvasBackground)
        .navigationTitle("Scan to PDF")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showCamera) {
            DocumentScannerView { pdfURL in
                handleScannedPDF(pdfURL)
            }
        }
        .alert("Scanner Unavailable", isPresented: .constant(errorMessage != nil)) {
            Button("OK") { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func handleScannedPDF(_ rawPDFURL: URL) {
        if !autoOCR {
            appState.refreshRecentFiles()
            appState.activeResult = CompletedOperationResult(
                title: "Document scanned!",
                subtitle: rawPDFURL.lastPathComponent,
                outputURLs: [rawPDFURL],
                originalSizeBytes: nil,
                finalSizeBytes: WorkspaceFile(url: rawPDFURL).fileSizeBytes
            )
            return
        }

        isProcessingOCR = true
        Task {
            defer { isProcessingOCR = false }
            do {
                let ocrURL = appState.uniqueDestinationURL(for: "Scanned_OCR_\(Int(Date().timeIntervalSince1970)).pdf")
                let result = try await PDFOCREngine.shared.recognize(
                    sourceURL: rawPDFURL,
                    createSearchablePDF: true,
                    outputPDFURL: ocrURL
                ) { _ in }
                let finalURL = result.searchablePDFURL ?? rawPDFURL
                appState.refreshRecentFiles()
                appState.activeResult = CompletedOperationResult(
                    title: "Scanned & OCR complete!",
                    subtitle: "\(result.pageCount) searchable page(s) saved",
                    outputURLs: [finalURL],
                    originalSizeBytes: nil,
                    finalSizeBytes: WorkspaceFile(url: finalURL).fileSizeBytes
                )
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

struct DocumentScannerView: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss
    let onScanComplete: (URL) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(dismiss: dismiss, onScanComplete: onScanComplete)
    }

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let controller = VNDocumentCameraViewController()
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ uiViewController: VNDocumentCameraViewController, context: Context) {}

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let dismiss: DismissAction
        let onScanComplete: (URL) -> Void

        init(dismiss: DismissAction, onScanComplete: @escaping (URL) -> Void) {
            self.dismiss = dismiss
            self.onScanComplete = onScanComplete
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            let doc = PDFDocument()
            for idx in 0..<scan.pageCount {
                let image = scan.imageOfPage(at: idx)
                if let page = PDFPage(image: image) {
                    doc.insert(page, at: doc.pageCount)
                }
            }
            let outURL = AppState.workspaceDirectory.appendingPathComponent("Scan_\(Int(Date().timeIntervalSince1970)).pdf")
            doc.write(to: outURL)
            dismiss()
            onScanComplete(outURL)
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
            dismiss()
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) {
            dismiss()
        }
    }
}
