import SwiftUI
import UniformTypeIdentifiers

struct MergeOrganizeView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.horizontalSizeClass) private var sizeClass

    @State private var mode: OrganizeMode
    @State private var pages: [MergePageItem] = []
    @State private var showFileImporter = false
    @State private var addPageNumbers = false
    @State private var matchA4Width = true
    @State private var splitRangeText = ""
    @State private var cropMarginPoints: Double = 0
    @State private var isProcessing = false
    @State private var errorMessage: String?

    init(initialMode: OrganizeMode = .merge) {
        _mode = State(initialValue: initialMode)
    }

    var body: some View {
        Group {
            if sizeClass == .regular {
                HStack(spacing: 0) {
                    canvasArea
                    Divider()
                    actionPanel
                        .frame(width: 320)
                }
            } else {
                VStack(spacing: 0) {
                    canvasArea
                    Divider()
                    actionPanel
                }
            }
        }
        .background(OmniTheme.canvasBackground)
        .navigationTitle(mode.rawValue)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Mode", selection: $mode) {
                    ForEach(OrganizeMode.allCases, id: \.self) { m in
                        Text(m.rawValue).tag(m)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 340)
            }
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.pdf, .image, .plainText, .rtf, .html],
            allowsMultipleSelection: true
        ) { result in
            if case .success(let urls) = result {
                let imported = appState.importToSandbox(urls: urls)
                let newItems = PDFEngine.shared.expandToPageItems(from: imported.map(\.url))
                pages.append(contentsOf: newItems)
            }
        }
        .alert("Error", isPresented: .constant(errorMessage != nil)) {
            Button("OK") { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
        .onAppear {
            if !appState.pendingImportedURLs.isEmpty {
                let expanded = PDFEngine.shared.expandToPageItems(from: appState.pendingImportedURLs)
                pages.append(contentsOf: expanded)
                appState.pendingImportedURLs.removeAll()
            }
        }
    }

    private var canvasArea: some View {
        ZStack(alignment: .topTrailing) {
            if pages.isEmpty {
                VStack(spacing: 16) {
                    Spacer()
                    Image(systemName: "doc.on.doc.fill")
                        .font(.system(size: 48))
                        .foregroundStyle(OmniTheme.brandRed)
                    Text("Select PDF files, photos, or documents")
                        .font(.headline.weight(.bold))
                    Text("Drag & reorder pages, rotate, crop, or split them cleanly.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button("Select Files") {
                        showFileImporter = true
                    }
                    .buttonStyle(PrimaryRedButtonStyle())
                    .frame(maxWidth: 240)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding()
            } else {
                ScrollView {
                    let cols = Array(repeating: GridItem(.flexible(), spacing: 14), count: sizeClass == .regular ? 3 : 2)
                    LazyVGrid(columns: cols, spacing: 14) {
                        ForEach(Array(pages.enumerated()), id: \.element.id) { index, item in
                            pageCard(item: item, index: index)
                        }
                    }
                    .padding(20)
                }
            }

            // Iconic iLovePDF Floating Red "+" Button
            if !pages.isEmpty {
                VStack(spacing: 10) {
                    Button {
                        showFileImporter = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 48, height: 48)
                            .background(OmniTheme.brandRed, in: Circle())
                            .shadow(color: OmniTheme.brandRed.opacity(0.35), radius: 8, y: 4)
                    }
                    .buttonStyle(.plain)

                    Button {
                        pages.append(
                            MergePageItem(
                                sourceURL: URL(fileURLWithPath: "/dev/null"),
                                sourceName: "Blank Page",
                                sourceFormat: .pdf,
                                pageIndex: 0,
                                isBlankPage: true
                            )
                        )
                    } label: {
                        Image(systemName: "doc.badge.plus")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.primary)
                            .frame(width: 40, height: 40)
                            .background(OmniTheme.cardSurface, in: Circle())
                            .overlay(Circle().stroke(OmniTheme.subtleBorder, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
                .padding(16)
            }
        }
    }

    private func pageCard(item: MergePageItem, index: Int) -> some View {
        VStack(spacing: 8) {
            HStack {
                Text("#\(index + 1)")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(item.isBlankPage ? "BLANK" : item.sourceFormat.displayName)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(OmniTheme.brandRed, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            }

            PDFPageThumbnailView(item: item)

            VStack(spacing: 2) {
                Text(item.sourceName)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                Text(item.isBlankPage ? "A4 Blank" : "Page \(item.pageIndex + 1) · \(item.rotationDegrees)°")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 6) {
                miniAction("arrow.left") { movePage(at: index, offset: -1) }
                miniAction("arrow.right") { movePage(at: index, offset: 1) }
                miniAction("rotate.right") {
                    pages[index].rotationDegrees = (pages[index].rotationDegrees + 90) % 360
                }
                miniAction("trash", tint: OmniTheme.brandRed) {
                    pages.remove(at: index)
                }
            }
        }
        .padding(10)
        .background(OmniTheme.cardSurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(OmniTheme.subtleBorder, lineWidth: 1))
    }

    private func miniAction(_ symbol: String, tint: Color = .primary, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.caption.weight(.semibold))
                .foregroundStyle(tint)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
                .background(OmniTheme.canvasBackground, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var actionPanel: some View {
        VStack(alignment: .leading, spacing: 16) {
            if sizeClass == .regular {
                Text(mode.rawValue)
                    .font(.title3.weight(.bold))
                Divider()
            }

            if mode == .split {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Page Ranges (e.g. 1-3, 5, 7-9)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    TextField("Leave empty to split every page", text: $splitRangeText)
                        .textFieldStyle(.roundedBorder)
                }
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    Toggle("Match A4 page width", isOn: $matchA4Width)
                        .font(.subheadline)
                    Toggle("Add page numbers", isOn: $addPageNumbers)
                        .font(.subheadline)

                    if mode == .organize {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("Crop Margins")
                                    .font(.subheadline)
                                Spacer()
                                Text("\(Int(cropMarginPoints)) pt")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            Slider(value: $cropMarginPoints, in: 0...72, step: 4)
                        }
                    }
                }
            }

            if sizeClass == .regular {
                Spacer()
            }

            Button {
                executeAction()
            } label: {
                if isProcessing {
                    ProgressView().tint(.white)
                } else {
                    Text(primaryCTA)
                }
            }
            .buttonStyle(PrimaryRedButtonStyle(isDisabled: pages.isEmpty || isProcessing))
            .disabled(pages.isEmpty || isProcessing)
        }
        .padding(18)
        .background(OmniTheme.cardSurface)
    }

    private var primaryCTA: String {
        switch mode {
        case .merge: return "Merge \(pages.count) Pages →"
        case .split: return "Split PDF →"
        case .organize: return "Save Organized PDF →"
        }
    }

    private func movePage(at index: Int, offset: Int) {
        let target = index + offset
        guard target >= 0, target < pages.count else { return }
        pages.swapAt(index, target)
    }

    private func executeAction() {
        isProcessing = true
        Task {
            defer { isProcessing = false }
            do {
                if mode == .split {
                    guard let firstPDF = pages.first(where: { $0.sourceFormat == .pdf && !$0.isBlankPage }) else {
                        throw PDFEngineError.invalidDocument
                    }
                    let outputs = try PDFEngine.shared.split(
                        sourceURL: firstPDF.sourceURL,
                        rangeExpression: splitRangeText,
                        outputDirectory: AppState.workspaceDirectory
                    )
                    appState.refreshRecentFiles()
                    let totalBytes = outputs.reduce(Int64(0)) { $0 + WorkspaceFile(url: $1).fileSizeBytes }
                    appState.activeResult = CompletedOperationResult(
                        title: "PDF split complete!",
                        subtitle: "Created \(outputs.count) separate PDF file(s)",
                        outputURLs: outputs,
                        originalSizeBytes: nil,
                        finalSizeBytes: totalBytes
                    )
                } else {
                    let filename = mode == .merge ? "Merged_Document.pdf" : "Organized_Document.pdf"
                    let outURL = appState.uniqueDestinationURL(for: filename)
                    var produced = try PDFEngine.shared.merge(
                        items: pages,
                        addPageNumbers: addPageNumbers,
                        matchA4Width: matchA4Width,
                        outputURL: outURL
                    )
                    if mode == .organize && cropMarginPoints > 0 {
                        let croppedURL = appState.uniqueDestinationURL(for: "Cropped_Document.pdf")
                        produced = try PDFEngine.shared.cropMargins(
                            sourceURL: produced,
                            insetPoints: CGFloat(cropMarginPoints),
                            outputURL: croppedURL
                        )
                    }
                    appState.refreshRecentFiles()
                    appState.activeResult = CompletedOperationResult(
                        title: "\(mode.rawValue) complete!",
                        subtitle: "\(produced.lastPathComponent) · \(pages.count) pages",
                        outputURLs: [produced],
                        originalSizeBytes: nil,
                        finalSizeBytes: WorkspaceFile(url: produced).fileSizeBytes
                    )
                }
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
