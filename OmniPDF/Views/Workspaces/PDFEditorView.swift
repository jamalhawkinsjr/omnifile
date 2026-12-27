import SwiftUI
import PDFKit
import PencilKit
import CoreText
import UniformTypeIdentifiers

struct PDFEditorView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.horizontalSizeClass) private var sizeClass

    enum ActiveTool: String, CaseIterable {
        case editText = "Edit Text"
        case pencil = "Apple Pencil"
        case sign = "Sign"
        case redact = "Redact"
        case watermark = "Watermark"
        case ocr = "OCR"
    }

    enum ActiveSheet: Identifiable {
        case filePicker
        case fontPicker
        case signature
        case watermark
        case ocrResult
        var id: Int { hashValue }
    }

    @State private var activeTool: ActiveTool
    @State private var selectedFile: WorkspaceFile?
    @State private var pdfDocument: PDFDocument?
    @State private var currentPageIndex: Int = 0
    @State private var currentPageCropSize: CGSize = CGSize(width: 595.2, height: 841.8)
    @State private var renderedPageImage: UIImage?
    @State private var zoomScale: CGFloat = 1.0

    // Acrobat-style direct text editing state (per page)
    @State private var textBlocksByPage: [Int: [EditablePDFTextBlock]] = [:]
    @State private var selectedBlockID: UUID?
    @State private var isExtractingText = false
    @State private var showTextOutlines = true
    @State private var showCompactStyleDrawer = false
    @State private var dragStartRect: CGRect?

    // Pencil, Redaction & Signature overlays
    @State private var canvasView = PKCanvasView()
    @State private var drawingsByPage: [Int: PKDrawing] = [:]
    @State private var redactionsByPage: [Int: [PDFRedactionOverlay]] = [:]
    @State private var signatureImage: UIImage?
    @State private var signaturePageIndex: Int?

    // Unified sheet & status
    @State private var activeSheet: ActiveSheet?
    @State private var watermarkText = "CONFIDENTIAL"
    @State private var ocrExtractedText: String?
    @State private var isProcessing = false
    @State private var errorMessage: String?

    init(initialMode: EditorLaunchMode = .annotate) {
        switch initialMode {
        case .annotate: _activeTool = State(initialValue: .editText)
        case .sign: _activeTool = State(initialValue: .sign)
        case .watermark: _activeTool = State(initialValue: .watermark)
        case .ocr: _activeTool = State(initialValue: .ocr)
        case .redact: _activeTool = State(initialValue: .redact)
        }
    }

    private var currentBlocks: [EditablePDFTextBlock] {
        textBlocksByPage[currentPageIndex] ?? []
    }

    private var selectedBlockBinding: Binding<EditablePDFTextBlock>? {
        guard let selectedID = selectedBlockID,
              let idx = textBlocksByPage[currentPageIndex]?.firstIndex(where: { $0.id == selectedID }) else {
            return nil
        }
        return Binding(
            get: { textBlocksByPage[currentPageIndex]![idx] },
            set: { updated in
                var list = textBlocksByPage[currentPageIndex] ?? []
                if idx < list.count {
                    list[idx] = updated
                    textBlocksByPage[currentPageIndex] = list
                }
            }
        )
    }

    private var modifiedBlockCount: Int {
        textBlocksByPage.values.flatMap { $0 }.filter(\.hasChanges).count
    }

    private var currentAspectRatio: CGFloat {
        guard currentPageCropSize.height > 0 else { return 595.2 / 841.8 }
        return currentPageCropSize.width / currentPageCropSize.height
    }

    var body: some View {
        VStack(spacing: 0) {
            if selectedFile != nil {
                topEditorToolbar
                Divider()
            }

            if let doc = pdfDocument, let file = selectedFile {
                Group {
                    if sizeClass == .regular {
                        HStack(spacing: 0) {
                            pageThumbnailRail(doc: doc, file: file)
                            Divider()
                            documentCanvasStage(doc: doc)
                            if activeTool == .editText {
                                Divider()
                                iPadTypographyInspector
                                    .frame(width: 316)
                            }
                        }
                    } else {
                        VStack(spacing: 0) {
                            documentCanvasStage(doc: doc)
                            if activeTool == .editText {
                                Divider()
                                iPhoneCompactEditDock
                            }
                        }
                    }
                }
            } else {
                emptySelectionView
            }
        }
        .background(OmniTheme.canvasBackground)
        .navigationTitle("Edit & Sign PDF")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .filePicker:
                DocumentPickerSheet(contentTypes: .omniPDFCompatible, allowsMultipleSelection: false) { urls in
                    guard let imported = appState.importToSandbox(urls: urls).first else { return }
                    if imported.format == .pdf {
                        loadPDF(file: imported)
                    } else if imported.format.category == .image {
                        let outURL = appState.uniqueDestinationURL(for: imported.url.deletingPathExtension().lastPathComponent + ".pdf")
                        if let pdfURL = try? ImageConverterEngine.shared.convertImage(
                            sourceURL: imported.url,
                            to: .pdf,
                            quality: .high,
                            stripMetadata: false,
                            outputURL: outURL
                        ) {
                            appState.refreshRecentFiles()
                            loadPDF(file: WorkspaceFile(url: pdfURL))
                        } else {
                            errorMessage = "Unable to open the selected image as PDF."
                        }
                    } else {
                        errorMessage = "Please select a PDF file (or an image to edit as PDF)."
                    }
                }
            case .fontPicker:
                if let binding = selectedBlockBinding {
                    let b = binding.wrappedValue
                    FontPickerSheet(
                        selectedFamily: b.fontFamily,
                        detectedPDFOriginalName: b.detectedPDFOriginalFontName,
                        matchQuality: b.fontMatchQuality,
                        isBold: b.isBold,
                        isItalic: b.isItalic
                    ) { chosenFamily in
                        var updated = binding.wrappedValue
                        updated.fontFamily = chosenFamily
                        updated.exactPostScriptFontName = nil
                        updated.fontMatchQuality = .manual
                        updated.styleWasEdited = true
                        binding.wrappedValue = updated
                    }
                }
            case .signature:
                SignaturePadSheet { img in
                    signatureImage = img
                    signaturePageIndex = currentPageIndex
                }
            case .watermark:
                watermarkSheet
            case .ocrResult:
                ocrResultSheet
            }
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

    // MARK: - Pixel-Exact Document Stage (0.00px Overlay Alignment + Smooth Zoom)

    private func pageThumbnailRail(doc: PDFDocument, file: WorkspaceFile) -> some View {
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
        .frame(width: 90)
        .background(OmniTheme.cardSurface)
    }

    private func documentCanvasStage(doc: PDFDocument) -> some View {
        VStack(spacing: 0) {
            // Crisp Zoom + Page Canvas
            GeometryReader { outerGeo in
                let baseMaxW = max(outerGeo.size.width - 28, 180)
                let baseMaxH = max(outerGeo.size.height - 20, 220)
                let baseW = min(baseMaxW, baseMaxH * currentAspectRatio)
                let baseH = baseW / currentAspectRatio
                let pageW = baseW * zoomScale
                let pageH = baseH * zoomScale

                ScrollView([.horizontal, .vertical], showsIndicators: true) {
                    ZStack {
                        // Crisp pixel-exact cropBox PDF bitmap (eliminates PDFView internal margin misalignment!)
                        if let img = renderedPageImage {
                            Image(uiImage: img)
                                .resizable()
                                .interpolation(.high)
                                .frame(width: pageW, height: pageH)
                        } else {
                            Rectangle()
                                .fill(Color.white)
                                .frame(width: pageW, height: pageH)
                                .overlay(ProgressView())
                        }

                        // Pixel-aligned Acrobat Direct Text Layer
                        acrobatTextOverlayLayer(canvasSize: CGSize(width: pageW, height: pageH))

                        // Apple PencilKit Drawing Layer
                        PencilCanvasRepresentable(
                            canvasView: $canvasView,
                            inkColor: activeTool == .redact ? .black : .systemBlue,
                            inkWidth: activeTool == .redact ? 18 : 3,
                            showToolPicker: activeTool == .pencil
                        )
                        .frame(width: pageW, height: pageH)
                        .allowsHitTesting(activeTool == .pencil)

                        // Redactions & Signature previews
                        ZStack(alignment: .topLeading) {
                            ForEach(redactionsByPage[currentPageIndex] ?? []) { red in
                                Rectangle()
                                    .fill(Color.black)
                                    .frame(width: red.normalizedRect.width * pageW, height: red.normalizedRect.height * pageH)
                                    .offset(x: red.normalizedRect.minX * pageW, y: red.normalizedRect.minY * pageH)
                            }
                            if let sig = signatureImage, signaturePageIndex == currentPageIndex {
                                Image(uiImage: sig)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: pageW * 0.34, height: pageH * 0.12)
                                    .offset(x: pageW * 0.55, y: pageH * 0.78)
                            }
                        }
                        .frame(width: pageW, height: pageH, alignment: .topLeading)
                        .allowsHitTesting(false)
                    }
                    .frame(width: pageW, height: pageH)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .shadow(color: .black.opacity(0.14), radius: 10, y: 4)
                    .frame(
                        minWidth: outerGeo.size.width,
                        minHeight: outerGeo.size.height
                    )
                    .contentShape(Rectangle())
                    .onTapGesture {
                        // Tap empty page margin to cleanly deselect active text block
                        selectedBlockID = nil
                        showCompactStyleDrawer = false
                    }
                }
            }

            // Sleek Bottom Status / Page / Zoom Bar
            HStack(spacing: 12) {
                // Page Switcher
                HStack(spacing: 10) {
                    Button {
                        switchPage(to: max(currentPageIndex - 1, 0))
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.caption.weight(.bold))
                    }
                    .disabled(currentPageIndex == 0)

                    Text("\(currentPageIndex + 1) / \(doc.pageCount)")
                        .font(.caption.weight(.semibold).monospacedDigit())

                    Button {
                        switchPage(to: min(currentPageIndex + 1, doc.pageCount - 1))
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.bold))
                    }
                    .disabled(currentPageIndex >= doc.pageCount - 1)
                }

                Divider().frame(height: 14)

                // Zoom Controls
                HStack(spacing: 8) {
                    Button {
                        withAnimation(.easeOut(duration: 0.15)) { zoomScale = max(1.0, zoomScale - 0.25) }
                    } label: {
                        Image(systemName: "minus.magnifyingglass").font(.caption)
                    }
                    .disabled(zoomScale <= 1.0)

                    Text("\(Int(zoomScale * 100))%")
                        .font(.caption2.weight(.semibold).monospacedDigit())
                        .frame(width: 36)

                    Button {
                        withAnimation(.easeOut(duration: 0.15)) { zoomScale = min(2.5, zoomScale + 0.25) }
                    } label: {
                        Image(systemName: "plus.magnifyingglass").font(.caption)
                    }
                    .disabled(zoomScale >= 2.5)
                }

                if activeTool == .editText {
                    Divider().frame(height: 14)
                    if isExtractingText {
                        ProgressView().scaleEffect(0.7)
                    } else {
                        Button {
                            showTextOutlines.toggle()
                        } label: {
                            Image(systemName: showTextOutlines ? "square.dashed" : "eye.slash")
                                .font(.caption)
                                .foregroundStyle(showTextOutlines ? OmniTheme.blue : .secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(OmniTheme.cardSurface, in: Capsule())
            .overlay(Capsule().stroke(OmniTheme.subtleBorder, lineWidth: 1))
            .padding(.vertical, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Clean, razor-sharp, text-hugging overlay: every box matches the exact size of its text with zero excess whitespace.
    private func acrobatTextOverlayLayer(canvasSize: CGSize) -> some View {
        let scaleFactor = canvasSize.width / max(currentPageCropSize.width, 1)

        return ZStack(alignment: .topLeading) {
            // Pass 1: Mask out original PDF text tightly for modified/moved/deleted blocks
            ForEach(currentBlocks) { block in
                if block.hasChanges && !block.isNewBlock {
                    let origW = block.originalNormalizedRect.width * canvasSize.width + 2
                    let origH = block.originalNormalizedRect.height * canvasSize.height + 1.5
                    Rectangle()
                        .fill(block.backgroundColor.swiftUIColor)
                        .frame(width: origW, height: origH)
                        .offset(
                            x: block.originalNormalizedRect.minX * canvasSize.width - 1,
                            y: block.originalNormalizedRect.minY * canvasSize.height - 0.75
                        )
                }
            }

            // Pass 2: Tight text-hugging boxes + live preview text
            ForEach(currentBlocks) { block in
                if !block.isDeleted {
                    let isSelected = (selectedBlockID == block.id && activeTool == .editText)
                    let posX = block.currentNormalizedRect.minX * canvasSize.width
                    let posY = block.currentNormalizedRect.minY * canvasSize.height
                    let maxAllowedW = max(canvasSize.width - posX - 6, 40)
                    let origW = max(block.currentNormalizedRect.width * canvasSize.width, 12)
                    let origH = max(block.currentNormalizedRect.height * canvasSize.height, 10)

                    Group {
                        if block.hasChanges || block.isNewBlock {
                            // Hug the exact edited/new text tightly (no giant fixed box!)
                            Text(block.text.isEmpty ? " " : block.text)
                                .font(Font(block.resolvedUIFont(scale: scaleFactor) as CTFont))
                                .underline(block.isUnderlined)
                                .foregroundStyle(block.textColor.swiftUIColor)
                                .lineSpacing(0)
                                .multilineTextAlignment(block.alignment.swiftUIAlignment)
                                .fixedSize(horizontal: !block.text.contains("\n") && measuredTextWidth(block, scale: scaleFactor) <= maxAllowedW, vertical: true)
                                .frame(maxWidth: maxAllowedW, alignment: block.alignment == .center ? .center : (block.alignment == .right ? .trailing : .leading))
                                .padding(.horizontal, 1.5)
                                .padding(.vertical, 0.5)
                                .overlay {
                                    if activeTool == .editText && (showTextOutlines || isSelected) {
                                        RoundedRectangle(cornerRadius: 1.5)
                                            .stroke(isSelected ? OmniTheme.brandRed : Color.gray.opacity(0.32), lineWidth: isSelected ? 1.3 : 0.6)
                                            .background(isSelected ? OmniTheme.brandRed.opacity(0.05) : Color.clear)
                                    }
                                }
                        } else {
                            // Unedited existing PDF text: hug the exact character-tight glyph rect
                            Color.clear
                                .frame(width: origW, height: origH)
                                .overlay {
                                    if activeTool == .editText && (showTextOutlines || isSelected) {
                                        RoundedRectangle(cornerRadius: 1.5)
                                            .stroke(isSelected ? OmniTheme.brandRed : Color.gray.opacity(0.30), lineWidth: isSelected ? 1.3 : 0.6)
                                            .background(isSelected ? OmniTheme.brandRed.opacity(0.05) : Color.clear)
                                    }
                                }
                        }
                    }
                    .contentShape(Rectangle())
                    .offset(x: posX, y: posY)
                    .onTapGesture {
                        guard activeTool == .editText else { return }
                        selectedBlockID = block.id
                    }
                    .gesture(
                        DragGesture(minimumDistance: 5)
                            .onChanged { value in
                                guard activeTool == .editText else { return }
                                if selectedBlockID != block.id {
                                    selectedBlockID = block.id
                                }
                                if dragStartRect == nil {
                                    dragStartRect = block.currentNormalizedRect
                                }
                                guard let start = dragStartRect,
                                      let idx = textBlocksByPage[currentPageIndex]?.firstIndex(where: { $0.id == block.id }) else { return }
                                let dx = value.translation.width / max(canvasSize.width, 1)
                                let dy = value.translation.height / max(canvasSize.height, 1)
                                var updated = start
                                updated.origin.x = min(max(0, start.origin.x + dx), 0.96)
                                updated.origin.y = min(max(0, start.origin.y + dy), 0.96)
                                textBlocksByPage[currentPageIndex]?[idx].currentNormalizedRect = updated
                            }
                            .onEnded { _ in
                                dragStartRect = nil
                            }
                    )
                }
            }
        }
        .frame(width: canvasSize.width, height: canvasSize.height, alignment: .topLeading)
        .allowsHitTesting(activeTool == .editText)
    }

    private func measuredTextWidth(_ block: EditablePDFTextBlock, scale: CGFloat) -> CGFloat {
        let font = block.resolvedUIFont(scale: scale)
        let size = (block.text as NSString).size(withAttributes: [.font: font])
        return ceil(size.width) + 4
    }

    // MARK: - Neat iPadOS Right Typography Inspector

    private var iPadTypographyInspector: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let binding = selectedBlockBinding {
                    let block = binding.wrappedValue

                    // Header + Reset / Delete
                    HStack {
                        Text(block.isNewBlock ? "New Text" : "Edit Text")
                            .font(.headline.weight(.bold))
                        Spacer()
                        if !block.isNewBlock && block.hasChanges {
                            Button("Reset") { binding.wrappedValue.resetToOriginal() }
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(OmniTheme.blue)
                        }
                        Button {
                            binding.wrappedValue.isDeleted = true
                            selectedBlockID = nil
                        } label: {
                            Image(systemName: "trash")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(OmniTheme.brandRed)
                                .padding(7)
                                .background(OmniTheme.canvasBackground, in: RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                    }

                    // Detected Original PDF Font Identification Badge
                    if let detected = block.detectedPDFOriginalFontName, !block.isNewBlock {
                        HStack(spacing: 8) {
                            Image(systemName: block.fontMatchQuality == .exact ? "checkmark.seal.fill" : "sparkles")
                                .font(.caption)
                                .foregroundStyle(block.fontMatchQuality == .exact ? OmniTheme.green : OmniTheme.blue)
                            VStack(alignment: .leading, spacing: 1) {
                                Text("PDF Font: \(detected)")
                                    .font(.caption2.weight(.bold))
                                    .lineLimit(1)
                                Text(block.fontMatchQuality.rawValue)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                        .padding(9)
                        .background(OmniTheme.canvasBackground, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }

                    // Inline Text Editor
                    TextEditor(text: binding.text)
                        .font(.subheadline)
                        .frame(height: 110)
                        .padding(8)
                        .background(OmniTheme.canvasBackground, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(OmniTheme.subtleBorder, lineWidth: 1))

                    // Font Picker Button (25 Fonts!) + Size Stepper
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Font & Size")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)

                        Button {
                            activeSheet = .fontPicker
                        } label: {
                            HStack {
                                Text(block.fontFamily.displayName)
                                    .font(Font(block.fontFamily.uiFont(size: 14, isBold: block.isBold, isItalic: block.isItalic) as CTFont))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                Spacer()
                                Text("25 fonts")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                Image(systemName: "chevron.up.chevron.down")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(OmniTheme.canvasBackground, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(OmniTheme.subtleBorder, lineWidth: 1))
                        }
                        .buttonStyle(.plain)

                        HStack(spacing: 8) {
                            fontSizeStepper(binding: binding)
                            Spacer()
                            styleRow(binding: binding)
                        }
                    }

                    // Alignment & Color Swatches
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Alignment & Color")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)

                        alignmentRow(binding: binding)
                        colorSwatchRow(binding: binding)
                    }

                    Divider()

                    Button {
                        insertNewTextBlock()
                    } label: {
                        Label("Add New Text Box", systemImage: "plus.circle.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(OmniTheme.brandRed)
                    }
                    .buttonStyle(.plain)
                } else {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Edit PDF Text")
                            .font(.headline.weight(.bold))
                        Text(modifiedBlockCount > 0
                             ? "\(modifiedBlockCount) edit(s) ready to save. Tap any text on the page to keep editing."
                             : "Tap any text on the PDF to edit it with its automatically matched font, or drag to reposition.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)

                        Button {
                            insertNewTextBlock()
                        } label: {
                            Label("Add New Text Box", systemImage: "plus")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(OmniTheme.brandRed, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(16)
        }
        .background(OmniTheme.cardSurface)
    }

    // MARK: - Compact, Uncluttered iPhone Edit Dock (Keeps PDF Canvas Spacious!)

    private var iPhoneCompactEditDock: some View {
        VStack(spacing: 10) {
            if let binding = selectedBlockBinding {
                let block = binding.wrappedValue

                // Row 1: Inline Text Input + Style Drawer Toggle + Delete
                HStack(spacing: 8) {
                    TextField("Edit text...", text: binding.text, axis: .vertical)
                        .lineLimit(1...3)
                        .font(.subheadline)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(OmniTheme.canvasBackground, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(OmniTheme.subtleBorder, lineWidth: 1))

                    Button {
                        withAnimation(.easeOut(duration: 0.18)) {
                            showCompactStyleDrawer.toggle()
                        }
                    } label: {
                        Image(systemName: "textformat")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(showCompactStyleDrawer ? .white : .primary)
                            .frame(width: 36, height: 36)
                            .background(showCompactStyleDrawer ? OmniTheme.brandRed : OmniTheme.canvasBackground, in: RoundedRectangle(cornerRadius: 9))
                    }
                    .buttonStyle(.plain)

                    Button {
                        binding.wrappedValue.isDeleted = true
                        selectedBlockID = nil
                        showCompactStyleDrawer = false
                    } label: {
                        Image(systemName: "trash")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(OmniTheme.brandRed)
                            .frame(width: 36, height: 36)
                            .background(OmniTheme.canvasBackground, in: RoundedRectangle(cornerRadius: 9))
                    }
                    .buttonStyle(.plain)
                }

                // Row 2: Quick Font Badge Button + Size Stepper + Reset
                HStack(spacing: 8) {
                    Button {
                        activeSheet = .fontPicker
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: block.fontMatchQuality == .exact ? "checkmark.seal.fill" : "textformat.abc")
                                .font(.caption2)
                                .foregroundStyle(block.fontMatchQuality == .exact ? OmniTheme.green : OmniTheme.brandRed)
                            Text(block.fontFamily.displayName)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Image(systemName: "chevron.down")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(OmniTheme.canvasBackground, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(OmniTheme.subtleBorder, lineWidth: 1))
                    }
                    .buttonStyle(.plain)

                    fontSizeStepper(binding: binding)

                    Spacer()

                    if !block.isNewBlock && block.hasChanges {
                        Button("Reset") { binding.wrappedValue.resetToOriginal() }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(OmniTheme.blue)
                    }
                }

                // Expandable Formatting Drawer (B/I/U, Align, Colors, Detected Font Info)
                if showCompactStyleDrawer {
                    VStack(alignment: .leading, spacing: 8) {
                        if let orig = block.detectedPDFOriginalFontName, !block.isNewBlock {
                            Text("Detected PDF font: \(orig) (\(block.fontMatchQuality.rawValue))")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        HStack {
                            styleRow(binding: binding)
                            Spacer()
                            alignmentRow(binding: binding)
                        }
                        colorSwatchRow(binding: binding)
                    }
                    .padding(.top, 2)
                }
            } else {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Tap text on PDF to edit")
                            .font(.caption.weight(.bold))
                        Text(modifiedBlockCount > 0 ? "\(modifiedBlockCount) edit(s) pending · Auto font match on" : "Auto-detects PDF font & background color")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        insertNewTextBlock()
                    } label: {
                        Label("Add Text", systemImage: "plus")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(OmniTheme.brandRed, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(OmniTheme.cardSurface)
    }

    // MARK: - Reusable Typography Controls

    private func fontSizeStepper(binding: Binding<EditablePDFTextBlock>) -> some View {
        HStack(spacing: 4) {
            Button {
                binding.wrappedValue.fontSize = max(7, binding.wrappedValue.fontSize - 1)
                binding.wrappedValue.styleWasEdited = true
            } label: {
                Image(systemName: "minus")
                    .font(.caption2.weight(.bold))
                    .frame(width: 26, height: 26)
                    .background(OmniTheme.canvasBackground, in: RoundedRectangle(cornerRadius: 6))
            }
            .buttonStyle(.plain)

            Text("\(Int(binding.wrappedValue.fontSize))pt")
                .font(.caption.weight(.bold).monospacedDigit())
                .frame(width: 34)

            Button {
                binding.wrappedValue.fontSize = min(56, binding.wrappedValue.fontSize + 1)
                binding.wrappedValue.styleWasEdited = true
            } label: {
                Image(systemName: "plus")
                    .font(.caption2.weight(.bold))
                    .frame(width: 26, height: 26)
                    .background(OmniTheme.canvasBackground, in: RoundedRectangle(cornerRadius: 6))
            }
            .buttonStyle(.plain)
        }
    }

    private func styleRow(binding: Binding<EditablePDFTextBlock>) -> some View {
        let block = binding.wrappedValue
        return HStack(spacing: 5) {
            styleToggleButton(label: "B", active: block.isBold, bold: true) {
                binding.wrappedValue.isBold.toggle()
                binding.wrappedValue.exactPostScriptFontName = nil
                binding.wrappedValue.styleWasEdited = true
            }
            styleToggleButton(label: "I", active: block.isItalic, italic: true) {
                binding.wrappedValue.isItalic.toggle()
                binding.wrappedValue.exactPostScriptFontName = nil
                binding.wrappedValue.styleWasEdited = true
            }
            styleToggleButton(label: "U", active: block.isUnderlined, underline: true) {
                binding.wrappedValue.isUnderlined.toggle()
                binding.wrappedValue.styleWasEdited = true
            }
        }
    }

    private func alignmentRow(binding: Binding<EditablePDFTextBlock>) -> some View {
        HStack(spacing: 5) {
            ForEach(PDFTextAlignmentOption.allCases) { align in
                let isSelected = (binding.wrappedValue.alignment == align)
                Button {
                    binding.wrappedValue.alignment = align
                    binding.wrappedValue.styleWasEdited = true
                } label: {
                    Image(systemName: align.symbolName)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isSelected ? .white : .primary)
                        .frame(width: 28, height: 28)
                        .background(isSelected ? OmniTheme.brandRed : OmniTheme.canvasBackground, in: RoundedRectangle(cornerRadius: 7))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func colorSwatchRow(binding: Binding<EditablePDFTextBlock>) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7) {
                ForEach(RGBAColor.presets, id: \.name) { swatch in
                    let isSelected = (binding.wrappedValue.textColor == swatch.value)
                    Button {
                        binding.wrappedValue.textColor = swatch.value
                        binding.wrappedValue.styleWasEdited = true
                    } label: {
                        Circle()
                            .fill(swatch.value.swiftUIColor)
                            .frame(width: 23, height: 23)
                            .overlay(
                                Circle()
                                    .stroke(isSelected ? OmniTheme.brandRed : Color.gray.opacity(0.4), lineWidth: isSelected ? 2.5 : 1)
                            )
                    }
                    .buttonStyle(.plain)
                }

                ColorPicker("", selection: Binding(
                    get: { binding.wrappedValue.textColor.swiftUIColor },
                    set: { newColor in
                        binding.wrappedValue.textColor = RGBAColor(uiColor: UIColor(newColor))
                        binding.wrappedValue.styleWasEdited = true
                    }
                ), supportsOpacity: false)
                .labelsHidden()
                .frame(width: 28, height: 28)
            }
        }
    }

    private func styleToggleButton(
        label: String,
        active: Bool,
        bold: Bool = false,
        italic: Bool = false,
        underline: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(label)
                .font(.caption.weight(bold ? .heavy : .semibold))
                .italic(italic)
                .underline(underline)
                .foregroundStyle(active ? .white : .primary)
                .frame(width: 28, height: 28)
                .background(active ? OmniTheme.brandRed : OmniTheme.canvasBackground, in: RoundedRectangle(cornerRadius: 7))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Empty State, Toolbar & Utility Sheets

    private var emptySelectionView: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "doc.text.fill")
                .font(.system(size: 46))
                .foregroundStyle(OmniTheme.purple)
            Text("Edit PDF text like Adobe Acrobat")
                .font(.headline.weight(.bold))
                .multilineTextAlignment(.center)
            Text("Automatically identifies original PDF fonts, offers 25 built-in fonts, matches backgrounds seamlessly, plus Apple Pencil, Sign, Redact & OCR.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 440)
            Button("Select PDF File") {
                activeSheet = .filePicker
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
                    Text(modifiedBlockCount > 0 ? "Save (\(modifiedBlockCount)) →" : "Save PDF →")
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
                        activeSheet = nil
                        applyWatermark()
                    }
                    .foregroundStyle(OmniTheme.brandRed)
                    .fontWeight(.bold)
                }
            }
            .navigationTitle("Add Watermark")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { activeSheet = nil }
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
                    Button("Close") { activeSheet = nil }
                }
            }
        }
    }

    // MARK: - Lifecycle & Actions

    private func loadPDF(file: WorkspaceFile) {
        selectedFile = file
        let doc = PDFDocument(url: file.url)
        pdfDocument = doc
        currentPageIndex = 0
        zoomScale = 1.0
        drawingsByPage = [:]
        textBlocksByPage = [:]
        redactionsByPage = [:]
        selectedBlockID = nil
        showCompactStyleDrawer = false
        canvasView.drawing = PKDrawing()
        prepareCurrentPage(doc: doc, pageIndex: 0)
    }

    private func switchPage(to newIndex: Int) {
        drawingsByPage[currentPageIndex] = canvasView.drawing
        currentPageIndex = newIndex
        selectedBlockID = nil
        showCompactStyleDrawer = false
        canvasView.drawing = drawingsByPage[newIndex] ?? PKDrawing()
        prepareCurrentPage(doc: pdfDocument, pageIndex: newIndex)
    }

    private func prepareCurrentPage(doc: PDFDocument?, pageIndex: Int) {
        guard let doc else { return }
        if let crop = doc.page(at: pageIndex)?.bounds(for: .cropBox), crop.width > 0, crop.height > 0 {
            currentPageCropSize = crop.size
        } else {
            currentPageCropSize = CGSize(width: 595.2, height: 841.8)
        }

        renderedPageImage = nil
        Task {
            let img = await PDFTextExtractorEngine.shared.renderCrispPageImage(document: doc, pageIndex: pageIndex, scale: 2.5)
            if currentPageIndex == pageIndex {
                renderedPageImage = img
            }
        }

        if activeTool == .editText {
            extractBlocksForCurrentPageIfNeeded()
        }
    }

    private func extractBlocksForCurrentPageIfNeeded() {
        guard let doc = pdfDocument else { return }
        if textBlocksByPage[currentPageIndex] != nil { return }
        let targetPage = currentPageIndex
        isExtractingText = true
        Task {
            let blocks = await PDFTextExtractorEngine.shared.extractBlocks(from: doc, pageIndex: targetPage)
            if textBlocksByPage[targetPage] == nil {
                textBlocksByPage[targetPage] = blocks
            }
            if currentPageIndex == targetPage {
                isExtractingText = false
            }
        }
    }

    private func insertNewTextBlock() {
        let count = textBlocksByPage[currentPageIndex]?.filter(\.isNewBlock).count ?? 0
        let defaultFont = currentBlocks.first?.fontFamily ?? .helveticaNeue
        let defaultSize = currentBlocks.first?.fontSize ?? 14
        let sample = "New Text"
        let measured = (sample as NSString).size(withAttributes: [.font: defaultFont.uiFont(size: defaultSize, isBold: false, isItalic: false)])
        let normW = min(max(measured.width / max(currentPageCropSize.width, 1), 0.05), 0.5)
        let normH = min(max(measured.height / max(currentPageCropSize.height, 1), 0.015), 0.1)
        let newRect = CGRect(x: 0.14, y: min(0.18 + Double(count) * 0.05, 0.85), width: normW, height: normH)
        let block = EditablePDFTextBlock(
            pageIndex: currentPageIndex,
            originalNormalizedRect: newRect,
            originalText: "",
            text: sample,
            fontFamily: defaultFont,
            exactPostScriptFontName: nil,
            detectedPDFOriginalFontName: nil,
            fontMatchQuality: .manual,
            fontSize: defaultSize,
            isBold: false,
            isItalic: false,
            isUnderlined: false,
            alignment: .left,
            textColor: .black,
            backgroundColor: .white,
            isNewBlock: true
        )
        textBlocksByPage[currentPageIndex, default: []].append(block)
        selectedBlockID = block.id
    }

    private func handleToolSelection(_ tool: ActiveTool) {
        activeTool = tool
        switch tool {
        case .editText:
            extractBlocksForCurrentPageIfNeeded()
        case .sign:
            activeSheet = .signature
        case .redact:
            let count = redactionsByPage[currentPageIndex]?.count ?? 0
            let box = PDFRedactionOverlay(
                normalizedRect: CGRect(x: 0.15, y: min(0.32 + Double(count) * 0.08, 0.8), width: 0.52, height: 0.045)
            )
            redactionsByPage[currentPageIndex, default: []].append(box)
        case .watermark:
            activeSheet = .watermark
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
                    editedTextBlocksByPage: textBlocksByPage,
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
                    activeSheet = .ocrResult
                }
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
