import SwiftUI

struct ContentView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var showScannerSheet = false

    var body: some View {
        @Bindable var state = appState

        Group {
            if sizeClass == .regular {
                // iPadOS: Clean iLovePDF-style top header + full-width adaptive navigation
                NavigationStack(path: $state.navigationPath) {
                    VStack(spacing: 0) {
                        iPadTopHeader
                        Divider()
                        ToolsHomeView()
                    }
                    .background(OmniTheme.canvasBackground)
                    .navigationDestination(for: ToolWorkspaceDestination.self) { dest in
                        workspaceView(for: dest)
                    }
                }
            } else {
                // iOS (iPhone): Clean 4-Tab Bar (Tools, Files, Scan, Convert)
                TabView(selection: $state.selectedTab) {
                    NavigationStack(path: $state.navigationPath) {
                        ToolsHomeView()
                            .navigationDestination(for: ToolWorkspaceDestination.self) { dest in
                                workspaceView(for: dest)
                            }
                    }
                    .tabItem {
                        Label("Tools", systemImage: "square.grid.2x2.fill")
                    }
                    .tag(AppState.MobileTab.tools)

                    NavigationStack {
                        FilesBrowserView()
                    }
                    .tabItem {
                        Label("Files", systemImage: "folder.fill")
                    }
                    .tag(AppState.MobileTab.files)

                    NavigationStack {
                        DocumentScannerLauncherView()
                    }
                    .tabItem {
                        Label("Scan", systemImage: "camera.viewfinder")
                    }
                    .tag(AppState.MobileTab.scan)

                    NavigationStack {
                        UniversalConverterView(initialCategory: nil, presetTarget: nil)
                    }
                    .tabItem {
                        Label("Convert", systemImage: "arrow.triangle.2.circlepath")
                    }
                    .tag(AppState.MobileTab.convert)
                }
            }
        }
        .sheet(item: $state.activeResult) { result in
            ResultDoneView(result: result)
        }
        .sheet(isPresented: $showScannerSheet) {
            DocumentScannerView { scannedURL in
                appState.refreshRecentFiles()
                appState.activeResult = CompletedOperationResult(
                    title: "Scan to PDF complete!",
                    subtitle: scannedURL.lastPathComponent,
                    outputURLs: [scannedURL],
                    originalSizeBytes: nil,
                    finalSizeBytes: WorkspaceFile(url: scannedURL).fileSizeBytes
                )
            }
        }
    }

    private var iPadTopHeader: some View {
        HStack(spacing: 20) {
            Button {
                appState.goHome()
            } label: {
                HStack(spacing: 8) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(OmniTheme.brandRed)
                            .frame(width: 32, height: 32)
                        Image(systemName: "heart.fill")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.white)
                    }
                    Text("Omni")
                        .font(.system(size: 19, weight: .heavy))
                        .foregroundStyle(.primary)
                    + Text("PDF")
                        .font(.system(size: 19, weight: .heavy))
                        .foregroundStyle(OmniTheme.brandRed)
                }
            }
            .buttonStyle(.plain)

            Spacer()

            HStack(spacing: 8) {
                headerQuickLink("MERGE PDF") { appState.openTool(.mergeOrganize(initialMode: .merge)) }
                headerQuickLink("COMPRESS PDF") { appState.openTool(.compress) }
                headerQuickLink("EDIT PDF") { appState.openTool(.editor(initialMode: .annotate)) }
                headerQuickLink("CONVERT ANY FILE") { appState.openTool(.universalConverter()) }
                headerQuickLink("SCAN") { showScannerSheet = true }
            }

            Spacer()

            NavigationLink {
                FilesBrowserView()
            } label: {
                Label("My Files", systemImage: "folder.fill")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(OmniTheme.canvasBackground, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(OmniTheme.subtleBorder, lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .background(OmniTheme.cardSurface)
    }

    private func headerQuickLink(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.bold))
                .foregroundStyle(.primary)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func workspaceView(for destination: ToolWorkspaceDestination) -> some View {
        switch destination {
        case .mergeOrganize(let mode):
            MergeOrganizeView(initialMode: mode)
        case .compress:
            CompressPDFView()
        case .editor(let mode):
            PDFEditorView(initialMode: mode)
        case .universalConverter(let category, let preset):
            UniversalConverterView(initialCategory: category, presetTarget: preset)
        case .security(let mode):
            SecurityToolsView(initialMode: mode)
        case .scanner:
            DocumentScannerLauncherView()
        }
    }
}
