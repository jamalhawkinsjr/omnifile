import SwiftUI
import UniformTypeIdentifiers

struct UniversalConverterView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.horizontalSizeClass) private var sizeClass

    let initialCategory: FileFormatCategory?
    let presetTarget: FileFormat?

    enum ActiveSheet: Identifiable {
        case filePicker
        case cloudSettings
        var id: Int { hashValue }
    }

    @State private var queue: [ConversionTaskItem] = []
    @State private var quality: OutputQualityPreset = .high
    @State private var stripMetadata = true
    @State private var preferOnDevice = true
    @State private var bundleAsZip = false
    @State private var activeSheet: ActiveSheet?
    @State private var isConverting = false
    @State private var errorMessage: String?

    var body: some View {
        Group {
            if sizeClass == .regular {
                HStack(spacing: 0) {
                    fileQueueStage
                    Divider()
                    settingsPanel.frame(width: 330)
                }
            } else {
                VStack(spacing: 0) {
                    fileQueueStage
                    Divider()
                    settingsPanel
                }
            }
        }
        .background(OmniTheme.canvasBackground)
        .navigationTitle("Universal Converter")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    activeSheet = .cloudSettings
                } label: {
                    Image(systemName: "server.rack")
                }
            }
        }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .filePicker:
                DocumentPickerSheet(contentTypes: .omniAllFiles, allowsMultipleSelection: true) { urls in
                    let imported = appState.importToSandbox(urls: urls)
                    for file in imported {
                        let target = (presetTarget != nil && file.format.supportedTargets.contains(presetTarget!))
                            ? presetTarget
                            : file.format.supportedTargets.first
                        queue.append(ConversionTaskItem(sourceFile: file, targetFormat: target))
                    }
                }
            case .cloudSettings:
                cloudWorkerSettingsSheet
            }
        }
        .alert("Conversion Error", isPresented: .constant(errorMessage != nil)) {
            Button("OK") { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
        .onAppear {
            if !appState.pendingImportedURLs.isEmpty {
                for url in appState.pendingImportedURLs {
                    let file = WorkspaceFile(url: url)
                    queue.append(ConversionTaskItem(sourceFile: file, targetFormat: presetTarget))
                }
                appState.pendingImportedURLs.removeAll()
            }
        }
    }

    private var fileQueueStage: some View {
        ZStack(alignment: .topTrailing) {
            if queue.isEmpty {
                VStack(spacing: 16) {
                    Spacer()
                    Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
                        .font(.system(size: 50))
                        .foregroundStyle(OmniTheme.brandRed)
                    Text("Convert any file format")
                        .font(.headline.weight(.bold))
                    Text("Documents, HEIC/PNG/JPG/TIFF, MOV/MP4/GIF, WAV/M4A/M4R, ZIP/TAR, JSON/YAML/XML/CSV, and 3D USDZ/OBJ/STL.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 440)
                    Button("Select Files to Convert") {
                        activeSheet = .filePicker
                    }
                    .buttonStyle(PrimaryRedButtonStyle())
                    .frame(maxWidth: 260)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding()
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach($queue) { $item in
                            conversionRow(item: $item)
                        }
                    }
                    .padding(18)
                }
            }

            if !queue.isEmpty {
                Button {
                    activeSheet = .filePicker
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 48, height: 48)
                        .background(OmniTheme.brandRed, in: Circle())
                        .shadow(color: OmniTheme.brandRed.opacity(0.35), radius: 8, y: 4)
                }
                .buttonStyle(.plain)
                .padding(16)
            }
        }
    }

    private func conversionRow(item: Binding<ConversionTaskItem>) -> some View {
        let wrapped = item.wrappedValue
        let mode = wrapped.sourceFile.format.executionMode(to: wrapped.targetFormat)

        return HStack(spacing: 12) {
            Text(wrapped.sourceFile.format.displayName)
                .font(.caption2.weight(.heavy))
                .foregroundStyle(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(OmniTheme.slate, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(wrapped.sourceFile.name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text(wrapped.sourceFile.formattedSize)
                    Text("·")
                    Text(mode.rawValue)
                        .foregroundStyle(mode == .onDevice ? OmniTheme.green : OmniTheme.orange)
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
            }

            Spacer()

            Text("to")
                .font(.caption)
                .foregroundStyle(.secondary)

            Picker("Target", selection: item.targetFormat) {
                ForEach(wrapped.sourceFile.format.supportedTargets) { fmt in
                    Text(fmt.displayName).tag(fmt)
                }
            }
            .pickerStyle(.menu)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(OmniTheme.canvasBackground, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            Button {
                queue.removeAll { $0.id == wrapped.id }
            } label: {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .background(OmniTheme.cardSurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(OmniTheme.subtleBorder, lineWidth: 1))
    }

    private var settingsPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Conversion Settings")
                .font(.headline.weight(.bold))

            VStack(alignment: .leading, spacing: 6) {
                Text("Output Quality")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Picker("Quality", selection: $quality) {
                    ForEach(OutputQualityPreset.allCases) { q in
                        Text(q.rawValue).tag(q)
                    }
                }
                .pickerStyle(.segmented)
            }

            Toggle("Strip EXIF / GPS metadata", isOn: $stripMetadata)
                .font(.subheadline)
            Toggle("Save all outputs as single ZIP", isOn: $bundleAsZip)
                .font(.subheadline)

            if sizeClass == .regular {
                Spacer()
            }

            Button {
                runBatchConversion()
            } label: {
                if isConverting {
                    ProgressView().tint(.white)
                } else {
                    Text("Convert \(queue.count) File\(queue.count == 1 ? "" : "s") →")
                }
            }
            .buttonStyle(PrimaryRedButtonStyle(isDisabled: queue.isEmpty || isConverting))
            .disabled(queue.isEmpty || isConverting)
        }
        .padding(18)
        .background(OmniTheme.cardSurface)
    }

    private var cloudWorkerSettingsSheet: some View {
        @Bindable var state = appState
        return NavigationStack {
            Form {
                Section("Optional Hybrid Cloud Worker") {
                    TextField("https://your-worker.example.com", text: $state.cloudWorkerEndpoint)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                Section {
                    Text("Most formats (PDF, HEIC/PNG/JPG, MOV/MP4/GIF, WAV/M4A/M4R, ZIP/TAR, JSON/YAML/CSV, USDZ/OBJ/STL) run 100% offline on-device. Connect the included OptionalCloudWorker Docker container only for complex proprietary formats like DOCX/XLSX/PPTX/EPUB/MKV/MP3.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Hybrid Worker Settings")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { activeSheet = nil }
                }
            }
        }
    }

    private func runBatchConversion() {
        isConverting = true
        Task {
            defer { isConverting = false }
            var producedURLs: [URL] = []
            do {
                for idx in queue.indices {
                    queue[idx].status = .running
                    let item = queue[idx]
                    let outputs = try await UniversalConverterRouter.shared.convert(
                        sourceURL: item.sourceFile.url,
                        to: item.targetFormat,
                        quality: quality,
                        stripMetadata: stripMetadata,
                        preferOnDevice: preferOnDevice,
                        cloudEndpoint: appState.cloudWorkerEndpoint,
                        outputDirectory: AppState.workspaceDirectory
                    )
                    queue[idx].status = .completed
                    queue[idx].outputURL = outputs.first
                    producedURLs.append(contentsOf: outputs)
                }

                if bundleAsZip && producedURLs.count > 1 {
                    let zipURL = appState.uniqueDestinationURL(for: "OmniPDF_Converted_Batch.zip")
                    let zipped = try Archive3DEngine.shared.createStandardZIP(from: producedURLs, outputURL: zipURL)
                    producedURLs = [zipped]
                }

                appState.refreshRecentFiles()
                let finalBytes = producedURLs.reduce(Int64(0)) { $0 + WorkspaceFile(url: $1).fileSizeBytes }
                appState.activeResult = CompletedOperationResult(
                    title: "Conversion complete!",
                    subtitle: "\(producedURLs.count) file(s) ready to save or share",
                    outputURLs: producedURLs,
                    originalSizeBytes: nil,
                    finalSizeBytes: finalBytes
                )
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
