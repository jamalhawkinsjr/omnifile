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
        case signature
        case watermark
        case ocrResult
        var id: Int { hashValue }
    }

    @State private var activeTool: ActiveTool
    @State private var selectedFile: WorkspaceFile?
    @State private var pdfDocument: PDFDocument?
    @State private var currentPageIndex: Int = 0
    @State private var currentPageAspectRatio: CGFloat = 595.2 / 841.8

    // Acrobat-style direct text editing state (per page)
    @State private var textBlocksByPage: [Int: [EditablePDFTextBlock]] = [:]
    @State private var selectedBlockID: UUID?
    @State private var isExtractingText = false
    @State private var showTextOutlines = true
    @State private var dragStartRect: CGRect?

    // Pencil, Redaction & Signature overlays
    @State private var canvasView = PKCanvasView()
    @State private var drawingsByPage: [Int: PKDrawing] = [:]
    @State private var redactionsByPage: [Int: [PDFRedactionOverlay]] = [:]
    @State private var signatureImage: UIImage?
    @State private var signaturePageIndex: Int?

    // Tool Sheets & Inputs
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
                                acrobatTextInspectorPanel
                                    .frame(width: 310)
                            }
                        }
                    } else {
                        VStack(spacing: 0) {
                            documentCanvasStage(doc: doc)
                            if activeTool == .editText {
                                Divider()
                                acrobatTextInspectorPanel
                                    .frame(maxHeight: selectedBlockBinding != nil ? 285 : 88)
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
                        // Auto-wrap picked image into a 1-page PDF so it can be edited/signed/OCR'd immediately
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

    // MARK: - Subviews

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
        .frame(width: 92)
        .background(OmniTheme.cardSurface)
    }

    private func documentCanvasStage(doc: PDFDocument) -> some View {
        VStack(spacing: 10) {
            // Subtle Acrobat Helper Banner when in Edit Text mode
            if activeTool == .editText {
                HStack(spacing: 8) {
                    if isExtractingText {
                        ProgressView().scaleEffect(0.8)
                        Text("Detecting editable text blocks on page \(currentPageIndex + 1)...")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Image(systemName: "textbox")
                            .foregroundStyle(OmniTheme.blue)
                            .font(.caption.weight(.bold))
                        Text(currentBlocks.isEmpty ? "Tap '+ Add Text' to insert text" : "Tap any blue box to edit existing text · Drag to move")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    Button {
                        showTextOutlines.toggle()
                    } label: {
                        Image(systemName: showTextOutlines ? "eye.fill" : "eye.slash")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 14)
                .padding(.top, 8)
            }

            // Interactive PDF Sheet + Overlays
            GeometryReader { outerGeo in
                let maxW = max(outerGeo.size.width - 24, 120)
                let maxH = max(outerGeo.size.height - 16, 160)
                let fittedW = min(maxW, maxH * currentPageAspectRatio)
                let fittedH = fittedW / currentPageAspectRatio

                ZStack {
                    SinglePDFPageRepresentable(document: doc, pageIndex: currentPageIndex)
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .shadow(color: .black.opacity(0.12), radius: 10, y: 4)

                    // Acrobat-Style Live Edited Text & Dashed Selection Boxes
                    acrobatTextOverlayLayer(canvasSize: CGSize(width: fittedW, height: fittedH), doc: doc)

                    // Live Apple PencilKit Drawing Layer
                    PencilCanvasRepresentable(
                        canvasView: $canvasView,
                        inkColor: activeTool == .redact ? .black : .systemBlue,
                        inkWidth: activeTool == .redact ? 18 : 3,
                        showToolPicker: activeTool == .pencil
                    )
                    .allowsHitTesting(activeTool == .pencil)

                    // Redactions & Signature previews
                    ZStack(alignment: .topLeading) {
                        ForEach(redactionsByPage[currentPageIndex] ?? []) { red in
                            Rectangle()
                                .fill(Color.black)
                                .frame(
                                    width: red.normalizedRect.width * fittedW,
                                    height: red.normalizedRect.height * fittedH
                                )
                                .offset(
                                    x: red.normalizedRect.minX * fittedW,
                                    y: red.normalizedRect.minY * fittedH
                                )
                        }

                        if let sig = signatureImage, signaturePageIndex == currentPageIndex {
                            Image(uiImage: sig)
                                .resizable()
                                .scaledToFit()
                                .frame(width: fittedW * 0.34, height: fittedH * 0.12)
                                .offset(x: fittedW * 0.55, y: fittedH * 0.78)
                        }
                    }
                    .frame(width: fittedW, height: fittedH, alignment: .topLeading)
                    .allowsHitTesting(false)
                }
                .frame(width: fittedW, height: fittedH)
                .position(x: outerGeo.size.width / 2, y: outerGeo.size.height / 2)
            }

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
            .padding(.vertical, 7)
            .background(OmniTheme.cardSurface, in: Capsule())
            .overlay(Capsule().stroke(OmniTheme.subtleBorder, lineWidth: 1))
            .padding(.bottom, 10)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Renders Acrobat-style live masked replacements + tappable/draggable dashed text bounding boxes directly over the PDF page.
    private func acrobatTextOverlayLayer(canvasSize: CGSize, doc: PDFDocument) -> some View {
        let pageMediaWidth = doc.page(at: currentPageIndex)?.bounds(for: .mediaBox).width ?? 595.2
        let scaleFactor = canvasSize.width / max(pageMediaWidth, 1)

        return ZStack(alignment: .topLeading) {
            // Pass 1: Mask original rects for edited/moved/deleted text blocks so live preview matches final PDF 1:1
            ForEach(currentBlocks) { block in
                if block.hasChanges && !block.isNewBlock {
                    let origW = block.originalNormalizedRect.width * canvasSize.width + 4
                    let origH = block.originalNormalizedRect.height * canvasSize.height + 4
                    Rectangle()
                        .fill(block.backgroundColor.swiftUIColor)
                        .frame(width: origW, height: origH)
                        .offset(
                            x: block.originalNormalizedRect.minX * canvasSize.width - 2,
                            y: block.originalNormalizedRect.minY * canvasSize.height - 2
                        )
                }
            }

            // Pass 2: Interactive text blocks (live preview text + Acrobat dashed border + drag gesture)
            ForEach(currentBlocks) { block in
                if !block.isDeleted {
                    let isSelected = (selectedBlockID == block.id && activeTool == .editText)
                    let boxW = max(block.currentNormalizedRect.width * canvasSize.width, 32)
                    let boxH = max(block.currentNormalizedRect.height * canvasSize.height, 16)
                    let posX = block.currentNormalizedRect.minX * canvasSize.width
                    let posY = block.currentNormalizedRect.minY * canvasSize.height

                    ZStack(alignment: .topLeading) {
                        if block.hasChanges {
                            Text(block.text)
                                .font(Font(block.fontFamily.uiFont(
                                    size: max(block.fontSize * scaleFactor, 7),
                                    isBold: block.isBold,
                                    isItalic: block.isItalic
                                ) as CTFont))
                                .underline(block.isUnderlined)
                                .foregroundStyle(block.textColor.swiftUIColor)
                                .multilineTextAlignment(block.alignment.swiftUIAlignment)
                                .frame(minWidth: boxW, alignment: block.alignment == .center ? .center : (block.alignment == .right ? .trailing : .leading))
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        if activeTool == .editText && (showTextOutlines || isSelected) {
                            RoundedRectangle(cornerRadius: 2)
                                .strokeBorder(
                                    isSelected ? OmniTheme.brandRed : OmniTheme.blue.opacity(0.65),
                                    style: StrokeStyle(lineWidth: isSelected ? 1.8 : 1.0, dash: isSelected ? [] : [3, 2])
                                )
                                .background(
                                    (isSelected ? OmniTheme.brandRed.opacity(0.06) : OmniTheme.blue.opacity(0.03))
                                )
                                .frame(minWidth: boxW, minHeight: boxH)
                        }
                    }
                    .frame(minWidth: boxW, minHeight: boxH, alignment: .topLeading)
                    .contentShape(Rectangle())
                    .offset(x: posX, y: posY)
                    .onTapGesture {
                        guard activeTool == .editText else { return }
                        selectedBlockID = block.id
                    }
                    .gesture(
                        DragGesture(minimumDistance: 4)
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
                                updated.origin.x = min(max(0, start.origin.x + dx), 1.0 - start.width)
                                updated.origin.y = min(max(0, start.origin.y + dy), 1.0 - start.height)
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

    // MARK: - Adobe Acrobat-Style Text Formatting Inspector

    private var acrobatTextInspectorPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let binding = selectedBlockBinding {
                let block = binding.wrappedValue
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(block.isNewBlock ? "New Text Box" : "Edit PDF Text")
                            .font(.subheadline.weight(.bold))
                        Text(block.isFromOCR ? "Detected via Vision OCR" : (block.isNewBlock ? "Vector PDF text" : "Matched original PDF font & background"))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if !block.isNewBlock && block.hasChanges {
                        Button("Reset") {
                            binding.wrappedValue.resetToOriginal()
                        }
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
                            .padding(6)
                            .background(OmniTheme.canvasBackground, in: RoundedRectangle(cornerRadius: 8))
                    }
                    .buttonStyle(.plain)
                }

                // Inline Text Editor (Live-synced onto PDF page)
                TextEditor(text: binding.text)
                    .font(.subheadline)
                    .frame(height: sizeClass == .regular ? 110 : 62)
                    .padding(6)
                    .background(OmniTheme.canvasBackground, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(OmniTheme.subtleBorder, lineWidth: 1))

                // Font Family + Font Size
                HStack(spacing: 8) {
                    Picker("Font", selection: Binding(
                        get: { binding.wrappedValue.fontFamily },
                        set: { binding.wrappedValue.fontFamily = $0; binding.wrappedValue.styleWasEdited = true }
                    )) {
                        ForEach(PDFFontFamily.allCases) { f in
                            Text(f.displayName).tag(f)
                        }
                    }
                    .pickerStyle(.segmented)

                    HStack(spacing: 4) {
                        Button {
                            binding.wrappedValue.fontSize = max(8, binding.wrappedValue.fontSize - 1)
                            binding.wrappedValue.styleWasEdited = true
                        } label: {
                            Image(systemName: "minus")
                                .font(.caption.weight(.bold))
                                .frame(width: 26, height: 26)
                                .background(OmniTheme.canvasBackground, in: RoundedRectangle(cornerRadius: 6))
                        }
                        .buttonStyle(.plain)

                        Text("\(Int(block.fontSize))pt")
                            .font(.caption.weight(.bold).monospacedDigit())
                            .frame(width: 36)

                        Button {
                            binding.wrappedValue.fontSize = min(48, binding.wrappedValue.fontSize + 1)
                            binding.wrappedValue.styleWasEdited = true
                        } label: {
                            Image(systemName: "plus")
                                .font(.caption.weight(.bold))
                                .frame(width: 26, height: 26)
                                .background(OmniTheme.canvasBackground, in: RoundedRectangle(cornerRadius: 6))
                        }
                        .buttonStyle(.plain)
                    }
                }

                // Bold / Italic / Underline / Alignment / Color Swatches
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        styleToggleButton(label: "B", active: block.isBold, bold: true) {
                            binding.wrappedValue.isBold.toggle()
                            binding.wrappedValue.styleWasEdited = true
                        }
                        styleToggleButton(label: "I", active: block.isItalic, italic: true) {
                            binding.wrappedValue.isItalic.toggle()
                            binding.wrappedValue.styleWasEdited = true
                        }
                        styleToggleButton(label: "U", active: block.isUnderlined, underline: true) {
                            binding.wrappedValue.isUnderlined.toggle()
                            binding.wrappedValue.styleWasEdited = true
                        }

                        Divider().frame(height: 20)

                        ForEach(PDFTextAlignmentOption.allCases) { align in
                            Button {
                                binding.wrappedValue.alignment = align
                                binding.wrappedValue.styleWasEdited = true
                            } label: {
                                Image(systemName: align.symbolName)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(block.alignment == align ? .white : .primary)
                                    .frame(width: 28, height: 28)
                                    .background(block.alignment == align ? OmniTheme.brandRed : OmniTheme.canvasBackground, in: RoundedRectangle(cornerRadius: 7))
                            }
                            .buttonStyle(.plain)
                        }

                        Divider().frame(height: 20)

                        ForEach(RGBAColor.presets, id: \.name) { swatch in
                            Button {
                                binding.wrappedValue.textColor = swatch.value
                                binding.wrappedValue.styleWasEdited = true
                            } label: {
                                Circle()
                                    .fill(swatch.value.swiftUIColor)
                                    .frame(width: 22, height: 22)
                                    .overlay(
                                        Circle()
                                            .stroke(block.textColor == swatch.value ? OmniTheme.brandRed : Color.gray.opacity(0.35), lineWidth: block.textColor == swatch.value ? 2.5 : 1)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                if sizeClass == .regular {
                    Divider()
                    Button {
                        insertNewTextBlock()
                    } label: {
                        Label("Add New Text Block", systemImage: "plus.circle.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(OmniTheme.brandRed)
                    }
                    .buttonStyle(.plain)
                    Spacer()
                }
            } else {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Acrobat Edit Text")
                            .font(.subheadline.weight(.bold))
                        Text(modifiedBlockCount > 0 ? "\(modifiedBlockCount) text edit(s) pending save" : "Tap any blue text box on the PDF to edit, re-style, move, or delete.")
                            .font(.caption)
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
                if sizeClass == .regular {
                    Spacer()
                }
            }
        }
        .padding(14)
        .background(OmniTheme.cardSurface)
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

    private var emptySelectionView: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "doc.text.fill")
                .font(.system(size: 46))
                .foregroundStyle(OmniTheme.purple)
            Text("Edit PDF text like Adobe Acrobat")
                .font(.headline.weight(.bold))
                .multilineTextAlignment(.center)
            Text("Tap existing PDF text to edit, change font/size/color, move, or delete — plus Apple Pencil, signatures, redaction, and OCR.")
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

    // MARK: - Actions & Page Lifecycle

    private func loadPDF(file: WorkspaceFile) {
        selectedFile = file
        let doc = PDFDocument(url: file.url)
        pdfDocument = doc
        currentPageIndex = 0
        drawingsByPage = [:]
        textBlocksByPage = [:]
        redactionsByPage = [:]
        selectedBlockID = nil
        canvasView.drawing = PKDrawing()
        updateAspectRatio(doc: doc, pageIndex: 0)
        if activeTool == .editText {
            extractBlocksForCurrentPageIfNeeded()
        }
    }

    private func updateAspectRatio(doc: PDFDocument?, pageIndex: Int) {
        if let rect = doc?.page(at: pageIndex)?.bounds(for: .mediaBox), rect.width > 0, rect.height > 0 {
            currentPageAspectRatio = rect.width / rect.height
        } else {
            currentPageAspectRatio = 595.2 / 841.8
        }
    }

    private func switchPage(to newIndex: Int) {
        drawingsByPage[currentPageIndex] = canvasView.drawing
        currentPageIndex = newIndex
        selectedBlockID = nil
        canvasView.drawing = drawingsByPage[newIndex] ?? PKDrawing()
        updateAspectRatio(doc: pdfDocument, pageIndex: newIndex)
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
            isExtractingText = false
        }
    }

    private func insertNewTextBlock() {
        let count = textBlocksByPage[currentPageIndex]?.filter(\.isNewBlock).count ?? 0
        let newRect = CGRect(x: 0.14, y: min(0.18 + Double(count) * 0.08, 0.80), width: 0.55, height: 0.05)
        let block = EditablePDFTextBlock(
            pageIndex: currentPageIndex,
            originalNormalizedRect: newRect,
            originalText: "",
            text: "New Text",
            fontFamily: .sans,
            fontSize: 15,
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

private struct SinglePDFPageRepresentable: UIViewRepresentable {
    let document: PDFDocument
    let pageIndex: Int

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePage
        view.backgroundColor = .white
        view.isUserInteractionEnabled = false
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
