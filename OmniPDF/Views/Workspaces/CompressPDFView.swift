import SwiftUI
import UniformTypeIdentifiers

struct CompressPDFView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.horizontalSizeClass) private var sizeClass

    @State private var selectedFile: WorkspaceFile?
    @State private var preset: CompressionPreset = .recommended
    @State private var showFileImporter = false
    @State private var isProcessing = false
    @State private var progress: Double = 0
    @State private var errorMessage: String?

    var body: some View {
        Group {
            if sizeClass == .regular {
                HStack(spacing: 0) {
                    previewStage
                    Divider()
                    optionsPanel.frame(width: 340)
                }
            } else {
                VStack(spacing: 0) {
                    previewStage
                    Divider()
                    optionsPanel
                }
            }
        }
        .background(OmniTheme.canvasBackground)
        .navigationTitle("Compress PDF")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showFileImporter) {
            DocumentPickerSheet(contentTypes: .omniPDFCompatible, allowsMultipleSelection: false) { urls in
                if let imported = appState.importToSandbox(urls: urls).first {
                    if imported.format == .pdf {
                        selectedFile = imported
                    } else {
                        errorMessage = "Please select a valid PDF file."
                    }
                }
            }
        }
        .alert("Compression Error", isPresented: .constant(errorMessage != nil)) {
            Button("OK") { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
        .onAppear {
            if let pending = appState.pendingImportedURLs.first, FileFormat.detect(from: pending) == .pdf {
                selectedFile = WorkspaceFile(url: pending)
                appState.pendingImportedURLs.removeAll()
            }
        }
    }

    private var previewStage: some View {
        VStack(spacing: 18) {
            Spacer()
            if let file = selectedFile {
                VStack(spacing: 12) {
                    PDFPageThumbnailView(
                        item: MergePageItem(sourceURL: file.url, sourceName: file.name, sourceFormat: .pdf, pageIndex: 0)
                    )
                    .frame(width: 170)

                    Text(file.name)
                        .font(.subheadline.weight(.bold))
                        .lineLimit(1)

                    let estBytes = Int64(Double(file.fileSizeBytes) * (1.0 - Double(preset.estimatedReductionPercent) / 100.0))
                    Text("\(file.formattedSize) → est. \(ByteCountFormatter.string(fromByteCount: max(estBytes, 1024), countStyle: .file))")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(OmniTheme.green)

                    Button("Choose Different PDF") {
                        showFileImporter = true
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(OmniTheme.brandRed)
                }
                .padding(20)
                .background(OmniTheme.cardSurface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(OmniTheme.subtleBorder, lineWidth: 1))
            } else {
                Image(systemName: "arrow.down.right.and.arrow.up.left")
                    .font(.system(size: 46))
                    .foregroundStyle(OmniTheme.green)
                Text("Select a PDF file to compress")
                    .font(.headline.weight(.bold))
                Text("Reduce file size cleanly for email, WhatsApp, or upload.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button("Select PDF File") {
                    showFileImporter = true
                }
                .buttonStyle(PrimaryRedButtonStyle())
                .frame(maxWidth: 240)
            }

            if isProcessing {
                VStack(spacing: 6) {
                    ProgressView(value: progress)
                        .tint(OmniTheme.brandRed)
                        .frame(maxWidth: 260)
                    Text("Compressing pages… \(Int(progress * 100))%")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }

    private var optionsPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Compression level")
                .font(.headline.weight(.bold))

            ForEach(CompressionPreset.allCases) { option in
                let isSelected = (preset == option)
                Button {
                    preset = option
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(option.rawValue)
                                .font(.caption.weight(.heavy))
                                .foregroundStyle(OmniTheme.brandRed)
                            Spacer()
                            if isSelected {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(OmniTheme.brandRed)
                            }
                        }
                        Text(option.subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(OmniTheme.canvasBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(isSelected ? OmniTheme.brandRed : OmniTheme.subtleBorder, lineWidth: isSelected ? 2 : 1)
                    )
                }
                .buttonStyle(.plain)
            }

            if sizeClass == .regular {
                Spacer()
            }

            Button {
                compressNow()
            } label: {
                Text(isProcessing ? "Compressing..." : "Compress PDF →")
            }
            .buttonStyle(PrimaryRedButtonStyle(isDisabled: selectedFile == nil || isProcessing))
            .disabled(selectedFile == nil || isProcessing)
        }
        .padding(18)
        .background(OmniTheme.cardSurface)
    }

    private func compressNow() {
        guard let file = selectedFile else { return }
        isProcessing = true
        progress = 0
        Task {
            defer { isProcessing = false }
            do {
                let stem = file.url.deletingPathExtension().lastPathComponent
                let outURL = appState.uniqueDestinationURL(for: "\(stem)_compressed.pdf")
                let resultURL = try await PDFCompressionEngine.shared.compress(
                    sourceURL: file.url,
                    preset: preset,
                    outputURL: outURL
                ) { pct in
                    Task { @MainActor in
                        progress = pct
                    }
                }
                appState.refreshRecentFiles()
                appState.activeResult = CompletedOperationResult(
                    title: "PDF compressed!",
                    subtitle: resultURL.lastPathComponent,
                    outputURLs: [resultURL],
                    originalSizeBytes: file.fileSizeBytes,
                    finalSizeBytes: WorkspaceFile(url: resultURL).fileSizeBytes
                )
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
