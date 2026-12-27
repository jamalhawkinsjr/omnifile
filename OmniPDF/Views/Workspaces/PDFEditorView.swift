import SwiftUI
import PDFKit
import PencilKit
import UniformTypeIdentifiers

struct PDFEditorView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.horizontalSizeClass) private var sizeClass

    enum ActiveTool: String, CaseIterable {
        case view = "View"
        case pencil = "Apple Pencil"
        case text = "Add Text"
        case sign = "Sign"
        case redact = "Redact"
        case watermark = "Watermark"
        case ocr = "OCR"
    }

    @State private var activeTool: ActiveTool
    @State private var selectedFile: WorkspaceFile?
    @State private var pdfDocument: PDFDocument?
    @State private var currentPageIndex: Int = 0
    @State private var showFileImporter = false

    // Overlays stored per page
    @State private var canvasView = PKCanvasView()
    @State private var drawingsByPage: [Int: PKDrawing] = [:]
    @State private var textBoxesByPage: [Int: [PDFTextBoxOverlay]] = [:]
    @State private var redactionsByPage: [Int: [PDFRedactionOverlay]] = [:]
    @State private var signatureImage: UIImage?
    @State private var signaturePageIndex: Int?

    // Tool Sheets & Inputs
    @State private var showSignatureSheet = false
    @State private var showAddTextAlert = false
    @State private var newTextInput = ""
    @State private var showWatermarkSheet = false
    @State private var watermarkText = "CONFIDENTIAL"
    @State private var ocrExtractedText: String?
    @State private var isProcessing = false
    @State private var errorMessage: String?

    init(initialMode: EditorLaunchMode = .annotate) {
        switch initialMode {
        case .annotate: _activeTool = State(initialValue: .pencil)
        case .sign: _activeTool = State(initialValue: .sign)
        case .watermark: _activeTool = State(initialValue: .watermark)
        case .ocr: _activeTool = State(initialValue: .ocr)
        case .redact: _activeTool = State(initialValue: .redact)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            if selectedFile != nil {
                topEditorToolbar
                Divider()
            }

            if let doc = pdfDocument, let file = selectedFile {
                HStack(spacing: 0) {
                    // Slim iPadOS Thumbnail Rail
                    if sizeClass == .regular {
                        ScrollView {
                            LazyVStack(spacing: 10) {
                                ForEach(0..<doc.pageCount, id: \.self) { idx in
                                    Button {
                                        switchPage(to: idx)
                                    } label: {
                                        VStack(spacing: 4) {
                                            PDFPageThumbnailView(
                                                item: MergePageItem(sourceURL: file.url, sourceName: file.name, sourceFormat: .pdf, pageIndex: idx)
                                            )
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                    .stroke(currentPageIndex == idx ? OmniTheme.brandRed : Color.clear, lineWidth: 2.5)
                                            )
                                            Text("\(idx + 1)")
                                                .font(.caption2.weight(.semibold))
                                                .foregroundStyle(currentPageIndex == idx ? OmniTheme.brandRed : .secondary)
                                        }
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(10)
                        }
                        .frame(width: 96)
                        .background(OmniTheme.cardSurface)
                        Divider()
                    }

                    // Main PDF Interactive Stage
                    VStack(spacing: 12) {
                        ZStack {
                            SinglePDFPageRepresentable(document: doc, pageIndex: currentPageIndex)
                                .background(Color.white)
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                .shadow(color: .black.opacity(0.12), radius: 10, y: 4)

                            // Live Apple PencilKit Drawing Layer
                            PencilCanvasRepresentable(
                                canvasView: $canvasView,
                                inkColor: activeTool == .redact ? .black : .systemBlue,
                                inkWidth: activeTool == .redact ? 18 : 3,
                                showToolPicker: activeTool == .pencil
                            )
                            .allowsHitTesting(activeTool == .pencil)

                            // Added Text, Redaction & Signature visual previews
                            GeometryReader { geo in
                                ForEach(textBoxesByPage[currentPageIndex] ?? []) { box in
                                    Text(box.text)
                                        .font(.system(size: box.fontSize, weight: .semibold))
                                        .foregroundStyle(.black)
                                        .padding(4)
                                        .background(Color.yellow.opacity(0.25), in: RoundedRectangle(cornerRadius: 4))
                                        .position(
                                            x: box.normalizedOrigin.x * geo.size.width,
                                            y: box.normalizedOrigin.y * geo.size.height
                                        )
                                }

                                ForEach(redactionsByPage[currentPageIndex] ?? []) { red in
                                    Rectangle()
                                        .fill(Color.black)
                                        .frame(
                                            width: red.normalizedRect.width * geo.size.width,
                                            height: red.normalizedRect.height * geo.size.height
                                        )
                                        .position(
                                            x: (red.normalizedRect.midX) * geo.size.width,
                                            y: (red.normalizedRect.midY) * geo.size.height
                                        )
                                }

                                if let sig = signatureImage, signaturePageIndex == currentPageIndex {
                                    Image(uiImage: sig)
                                        .resizable()
                                        .scaledToFit()
                                        .frame(width: geo.size.width * 0.34, height: geo.size.height * 0.12)
                                        .position(x: geo.size.width * 0.72, y: geo.size.height * 0.84)
                                }
                            }
                            .allowsHitTesting(false)
                        }
                        .aspectRatio(595.2 / 841.8, contentMode: .fit)
                        .padding(16)

                        // Bottom Page Switcher Bar
                        HStack(spacing: 16) {
                            Button {
                                switchPage(to: max(currentPageIndex - 1, 0))
                            } label: {
                                Image(systemName: "chevron.left")
                            }
                            .disabled(currentPageIndex == 0)

                            Text("Page \(currentPageIndex + 1) of \(doc.pageCount)")
                                .font(.caption.weight(.semibold))
                                .monospacedDigit()

                            Button {
                                switchPage(to: min(currentPageIndex + 1, doc.pageCount - 1))
                            } label: {
                                Image(systemName: "chevron.right")
                            }
                            .disabled(currentPageIndex >= doc.pageCount - 1)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(OmniTheme.cardSurface, in: Capsule())
                        .overlay(Capsule().stroke(OmniTheme.subtleBorder, lineWidth: 1))
                        .padding(.bottom, 12)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else {
                emptySelectionView
            }
        }
        .background(OmniTheme.canvasBackground)
        .navigationTitle("Edit & Sign PDF")
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.pdf],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result,
               let imported = appState.importToSandbox(urls: urls).first {
                loadPDF(file: imported)
            }
        }
        .sheet(isPresented: $showSignatureSheet) {
            SignaturePadSheet { img in
                signatureImage = img
                signaturePageIndex = currentPageIndex
            }
        }
        .sheet(isPresented: $showWatermarkSheet) {
            watermarkSheet
        }
        .sheet(isPresented: .constant(ocrExtractedText != nil)) {
            ocrResultSheet
        }
        .alert("Add Text Box", isPresented: $showAddTextAlert) {
            TextField("Enter text to place on page", text: $newTextInput)
            Button("Add") {
                if !newTextInput.trimmingCharacters(in: .whitespaces).isEmpty {
                    let count = (textBoxesByPage[currentPageIndex]?.count ?? 0)
                    let box = PDFTextBoxOverlay(
                        text: newTextInput,
                        normalizedOrigin: CGPoint(x: 0.35, y: min(0.25 + Double(count) * 0.08, 0.8)),
                        fontSize: 16,
                        colorHex: "#000000"
                    )
                    textBoxesByPage[currentPageIndex, default: []].append(box)
                    newTextInput = ""
                }
            }
            Button("Cancel", role: .cancel) { newTextInput = "" }
        }
        .alert("Editor Error", isPresented: .constant(errorMessage != nil)) {
            Button("OK") { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
        .onAppear {
            if let pending = appState.pendingImportedURLs.first, FileFormat.detect(from: pending) == .pdf {
                loadPDF(file: WorkspaceFile(url: pending))
                appState.pendingImportedURLs.removeAll()
            }
        }
    }

    private var emptySelectionView: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "pencil.and.outline")
                .font(.system(size: 46))
                .foregroundStyle(OmniTheme.purple)
            Text("Select a PDF to edit, sign, redact, or OCR")
                .font(.headline.weight(.bold))
                .multilineTextAlignment(.center)
            Text("Full Apple Pencil support, signatures, watermarks, permanent redaction, and Vision OCR.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
            Button("Select PDF File") {
                showFileImporter = true
            }
            .buttonStyle(PrimaryRedButtonStyle())
            .frame(maxWidth: 240)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }

    private var topEditorToolbar: some View {
        HStack(spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(ActiveTool.allCases, id: \.self) { tool in
                        let selected = (activeTool == tool)
                        Button {
                            handleToolSelection(tool)
                        } label: {
                            Text(tool.rawValue)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(selected ? .white : .primary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(selected ? OmniTheme.brandRed : OmniTheme.canvasBackground)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Button {
                saveEditedPDF()
            } label: {
                if isProcessing {
                    ProgressView().tint(.white)
                } else {
                    Text("Save PDF →")
                        .font(.caption.weight(.bold))
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(OmniTheme.brandRed, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .disabled(isProcessing)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(OmniTheme.cardSurface)
    }

    private var watermarkSheet: some View {
        NavigationStack {
            Form {
                Section("Watermark Text") {
                    TextField("CONFIDENTIAL", text: $watermarkText)
                }
                Section {
                    Button("Apply Watermark to All Pages") {
                        showWatermarkSheet = false
                        applyWatermark()
                    }
                    .foregroundStyle(OmniTheme.brandRed)
                    .fontWeight(.bold)
                }
            }
            .navigationTitle("Add Watermark")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showWatermarkSheet = false }
                }
            }
        }
    }

    private var ocrResultSheet: some View {
        NavigationStack {
            ScrollView {
                Text(ocrExtractedText ?? "")
                    .font(.body)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
            }
            .navigationTitle("OCR Extracted Text")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Copy All") {
                        UIPasteboard.general.string = ocrExtractedText
                    }
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { ocrExtractedText = nil }
                }
            }
        }
    }

    private func loadPDF(file: WorkspaceFile) {
        selectedFile = file
        pdfDocument = PDFDocument(url: file.url)
        currentPageIndex = 0
        drawingsByPage = [:]
        textBoxesByPage = [:]
        redactionsByPage = [:]
        canvasView.drawing = PKDrawing()
    }

    private func switchPage(to newIndex: Int) {
        drawingsByPage[currentPageIndex] = canvasView.drawing
        currentPageIndex = newIndex
        canvasView.drawing = drawingsByPage[newIndex] ?? PKDrawing()
    }

    private func handleToolSelection(_ tool: ActiveTool) {
        activeTool = tool
        switch tool {
        case .text:
            showAddTextAlert = true
        case .sign:
            showSignatureSheet = true
        case .redact:
            let count = redactionsByPage[currentPageIndex]?.count ?? 0
            let box = PDFRedactionOverlay(
                normalizedRect: CGRect(x: 0.15, y: min(0.32 + Double(count) * 0.08, 0.8), width: 0.52, height: 0.045)
            )
            redactionsByPage[currentPageIndex, default: []].append(box)
        case .watermark:
            showWatermarkSheet = true
        case .ocr:
            runOCR()
        default:
            break
        }
    }

    private func saveEditedPDF() {
        guard let file = selectedFile else { return }
        drawingsByPage[currentPageIndex] = canvasView.drawing
        isProcessing = true
        Task {
            defer { isProcessing = false }
            do {
                let stem = file.url.deletingPathExtension().lastPathComponent
                let outURL = appState.uniqueDestinationURL(for: "\(stem)_edited.pdf")
                let saved = try PDFEngine.shared.saveEdits(
                    sourceURL: file.url,
                    drawingsByPage: drawingsByPage,
                    textBoxesByPage: textBoxesByPage,
                    redactionsByPage: redactionsByPage,
                    signatureImage: signatureImage,
                    signaturePageIndex: signaturePageIndex,
                    signatureNormalizedRect: CGRect(x: 0.55, y: 0.78, width: 0.34, height: 0.12),
                    outputURL: outURL
                )
                appState.refreshRecentFiles()
                appState.activeResult = CompletedOperationResult(
                    title: "PDF edits saved!",
                    subtitle: saved.lastPathComponent,
                    outputURLs: [saved],
                    originalSizeBytes: nil,
                    finalSizeBytes: WorkspaceFile(url: saved).fileSizeBytes
                )
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func applyWatermark() {
        guard let file = selectedFile else { return }
        isProcessing = true
        Task {
            defer { isProcessing = false }
            do {
                let stem = file.url.deletingPathExtension().lastPathComponent
                let outURL = appState.uniqueDestinationURL(for: "\(stem)_watermarked.pdf")
                let saved = try PDFEngine.shared.addWatermark(sourceURL: file.url, text: watermarkText, outputURL: outURL)
                appState.refreshRecentFiles()
                appState.activeResult = CompletedOperationResult(
                    title: "Watermark applied!",
                    subtitle: saved.lastPathComponent,
                    outputURLs: [saved],
                    originalSizeBytes: nil,
                    finalSizeBytes: WorkspaceFile(url: saved).fileSizeBytes
                )
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func runOCR() {
        guard let file = selectedFile else { return }
        isProcessing = true
        Task {
            defer { isProcessing = false }
            do {
                let stem = file.url.deletingPathExtension().lastPathComponent
                let outURL = appState.uniqueDestinationURL(for: "\(stem)_searchable_OCR.pdf")
                let res = try await PDFOCREngine.shared.recognize(
                    sourceURL: file.url,
                    createSearchablePDF: true,
                    outputPDFURL: outURL
                ) { _ in }
                appState.refreshRecentFiles()
                if let searchable = res.searchablePDFURL {
                    appState.activeResult = CompletedOperationResult(
                        title: "Searchable OCR PDF ready!",
                        subtitle: "Recognized text across \(res.pageCount) page(s)",
                        outputURLs: [searchable],
                        originalSizeBytes: nil,
                        finalSizeBytes: WorkspaceFile(url: searchable).fileSizeBytes
                    )
                } else {
                    ocrExtractedText = res.extractedText
                }
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

private struct SinglePDFPageRepresentable: UIViewRepresentable {
    let document: PDFDocument
    let pageIndex: Int

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePage
        view.backgroundColor = .white
        return view
    }

    func updateUIView(_ uiView: PDFView, context: Context) {
        if uiView.document !== document {
            uiView.document = document
        }
        if let page = document.page(at: pageIndex), uiView.currentPage !== page {
            uiView.go(to: page)
        }
    }
}
