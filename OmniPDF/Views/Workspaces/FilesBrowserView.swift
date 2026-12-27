import SwiftUI
import UniformTypeIdentifiers

struct FilesBrowserView: View {
    @Environment(AppState.self) private var appState
    @State private var showFileImporter = false
    @State private var searchQuery = ""

    private var filteredFiles: [WorkspaceFile] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return appState.recentFiles }
        return appState.recentFiles.filter { $0.name.lowercased().contains(q) }
    }

    var body: some View {
        Group {
            if filteredFiles.isEmpty {
                ContentUnavailableView {
                    Label("No Files Yet", systemImage: "folder")
                } description: {
                    Text("Import PDFs, photos, videos, or documents from Files & iCloud Drive.")
                } actions: {
                    Button("Import Files") {
                        showFileImporter = true
                    }
                    .buttonStyle(PrimaryRedButtonStyle())
                    .frame(maxWidth: 220)
                }
            } else {
                List {
                    ForEach(filteredFiles) { file in
                        HStack(spacing: 12) {
                            Text(file.format.displayName)
                                .font(.caption2.weight(.heavy))
                                .foregroundStyle(.white)
                                .frame(width: 44, height: 40)
                                .background(badgeColor(for: file.format), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                            VStack(alignment: .leading, spacing: 3) {
                                Text(file.name)
                                    .font(.subheadline.weight(.semibold))
                                    .lineLimit(1)
                                Text("\(file.formattedSize) · \(file.createdAt.formatted(date: .abbreviated, time: .shortened))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            Menu {
                                if file.format == .pdf {
                                    Button("Edit / Sign / OCR") {
                                        appState.pendingImportedURLs = [file.url]
                                        appState.openTool(.editor(initialMode: .annotate))
                                    }
                                    Button("Compress PDF") {
                                        appState.pendingImportedURLs = [file.url]
                                        appState.openTool(.compress)
                                    }
                                    Button("Protect / Unlock") {
                                        appState.pendingImportedURLs = [file.url]
                                        appState.openTool(.security(initialMode: .protect))
                                    }
                                }
                                Button("Merge into PDF") {
                                    appState.pendingImportedURLs = [file.url]
                                    appState.openTool(.mergeOrganize(initialMode: .merge))
                                }
                                Button("Convert Format") {
                                    appState.pendingImportedURLs = [file.url]
                                    appState.openTool(.universalConverter())
                                }
                                Divider()
                                ShareLink(item: file.url) {
                                    Label("Share / Export", systemImage: "square.and.arrow.up")
                                }
                                Button("Delete", role: .destructive) {
                                    appState.deleteFile(file)
                                }
                            } label: {
                                Image(systemName: "ellipsis.circle")
                                    .font(.title3)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .onDelete { offsets in
                        for idx in offsets {
                            appState.deleteFile(filteredFiles[idx])
                        }
                    }
                }
            }
        }
        .searchable(text: $searchQuery, prompt: "Search my files")
        .navigationTitle("My Files")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showFileImporter = true
                } label: {
                    Label("Import", systemImage: "plus")
                        .foregroundStyle(OmniTheme.brandRed)
                }
            }
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.item],
            allowsMultipleSelection: true
        ) { result in
            if case .success(let urls) = result {
                _ = appState.importToSandbox(urls: urls)
            }
        }
        .onAppear {
            appState.refreshRecentFiles()
        }
    }

    private func badgeColor(for format: FileFormat) -> Color {
        switch format.category {
        case .document: return format == .pdf ? OmniTheme.brandRed : OmniTheme.blue
        case .image: return OmniTheme.orange
        case .video: return OmniTheme.blue
        case .audio: return OmniTheme.teal
        case .archive, .data, .threeDEbook: return OmniTheme.indigo
        }
    }
}
