import SwiftUI

@main
struct OmniPDFApp: App {
    @State private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(appState)
                .tint(OmniTheme.brandRed)
                .onOpenURL { url in
                    if url.scheme == "omnipdf" {
                        appState.ingestSharedGroupFiles()
                        if !appState.pendingImportedURLs.isEmpty {
                            appState.openTool(.universalConverter())
                        }
                    } else {
                        let imported = appState.importToSandbox(urls: [url])
                        if let first = imported.first {
                            appState.pendingImportedURLs = [first.url]
                            if first.format == .pdf {
                                appState.openTool(.editor(initialMode: .annotate))
                            } else {
                                appState.openTool(.universalConverter())
                            }
                        }
                    }
                }
        }
        .commands {
            CommandGroup(after: .newItem) {
                Button("Merge PDF") {
                    appState.openTool(.mergeOrganize(initialMode: .merge))
                }
                .keyboardShortcut("m", modifiers: [.command])

                Button("Compress PDF") {
                    appState.openTool(.compress)
                }
                .keyboardShortcut("p", modifiers: [.command, .shift])

                Button("Universal Convert") {
                    appState.openTool(.universalConverter())
                }
                .keyboardShortcut("k", modifiers: [.command])

                Button("Edit PDF") {
                    appState.openTool(.editor(initialMode: .annotate))
                }
                .keyboardShortcut("e", modifiers: [.command])
            }
        }
    }
}
