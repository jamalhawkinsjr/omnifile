import Foundation
import SwiftUI
import Observation

@MainActor
@Observable
final class AppState {
    var navigationPath: [ToolWorkspaceDestination] = []
    var selectedTab: MobileTab = .tools
    var recentFiles: [WorkspaceFile] = []
    var activeResult: CompletedOperationResult?
    var cloudWorkerEndpoint: String = UserDefaults.standard.string(forKey: "cloudWorkerEndpoint") ?? "" {
        didSet {
            UserDefaults.standard.set(cloudWorkerEndpoint, forKey: "cloudWorkerEndpoint")
        }
    }
    var pendingImportedURLs: [URL] = []

    enum MobileTab: Int, Hashable {
        case tools = 0
        case files = 1
        case scan = 2
        case convert = 3
    }

    static let workspaceDirectory: URL = {
        let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let dir = base.appendingPathComponent("OmniPDF_Files", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    static let vaultDirectory: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = base.appendingPathComponent("OmniPDF_Vault", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    init() {
        refreshRecentFiles()
        ingestSharedGroupFiles()
    }

    func openTool(_ destination: ToolWorkspaceDestination) {
        selectedTab = .tools
        navigationPath = [destination]
    }

    func goHome() {
        activeResult = nil
        navigationPath = []
    }

    func importToSandbox(urls: [URL]) -> [WorkspaceFile] {
        var imported: [WorkspaceFile] = []
        try? FileManager.default.createDirectory(at: Self.workspaceDirectory, withIntermediateDirectories: true)

        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }

            let filename = url.lastPathComponent.isEmpty ? "Imported_\(Int(Date().timeIntervalSince1970))" : url.lastPathComponent
            let dest = uniqueDestinationURL(for: filename, in: Self.workspaceDirectory)

            if url.standardizedFileURL == dest.standardizedFileURL {
                imported.append(WorkspaceFile(url: dest))
                continue
            }

            do {
                try FileManager.default.copyItem(at: url, to: dest)
                imported.append(WorkspaceFile(url: dest))
            } catch {
                // Fallback: coordinate & copy raw bytes (handles cloud/provider temp files cleanly)
                var coordinatedError: NSError?
                var copiedBytes = false
                NSFileCoordinator().coordinate(readingItemAt: url, options: .withoutChanges, error: &coordinatedError) { readableURL in
                    if let data = try? Data(contentsOf: readableURL) {
                        if (try? data.write(to: dest, options: .atomic)) != nil {
                            copiedBytes = true
                        }
                    }
                }
                if copiedBytes {
                    imported.append(WorkspaceFile(url: dest))
                } else if let data = try? Data(contentsOf: url), (try? data.write(to: dest, options: .atomic)) != nil {
                    imported.append(WorkspaceFile(url: dest))
                } else if FileManager.default.fileExists(atPath: url.path) {
                    imported.append(WorkspaceFile(url: url))
                }
            }
        }
        refreshRecentFiles()
        return imported
    }

    func uniqueDestinationURL(for filename: String, in directory: URL = AppState.workspaceDirectory) -> URL {
        let baseURL = directory.appendingPathComponent(filename)
        if !FileManager.default.fileExists(atPath: baseURL.path) {
            return baseURL
        }
        let stem = baseURL.deletingPathExtension().lastPathComponent
        let ext = baseURL.pathExtension
        var counter = 2
        while true {
            let candidateName = ext.isEmpty ? "\(stem)_\(counter)" : "\(stem)_\(counter).\(ext)"
            let candidate = directory.appendingPathComponent(candidateName)
            if !FileManager.default.fileExists(atPath: candidate.path) {
                return candidate
            }
            counter += 1
        }
    }

    func refreshRecentFiles() {
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: Self.workspaceDirectory,
            includingPropertiesForKeys: [.creationDateKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        )) ?? []
        recentFiles = urls
            .map { WorkspaceFile(url: $0) }
            .sorted { $0.createdAt > $1.createdAt }
    }

    func deleteFile(_ file: WorkspaceFile) {
        try? FileManager.default.removeItem(at: file.url)
        refreshRecentFiles()
    }

    /// Picks up files handed off from OmniPDFShareExtension via shared App Group container.
    func ingestSharedGroupFiles() {
        guard let groupURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.com.omnipdf.studio") else {
            return
        }
        let inbox = groupURL.appendingPathComponent("SharedInbox", isDirectory: true)
        guard let sharedItems = try? FileManager.default.contentsOfDirectory(at: inbox, includingPropertiesForKeys: nil) else {
            return
        }
        for item in sharedItems {
            let dest = uniqueDestinationURL(for: item.lastPathComponent)
            try? FileManager.default.moveItem(at: item, to: dest)
            pendingImportedURLs.append(dest)
        }
        if !sharedItems.isEmpty {
            refreshRecentFiles()
        }
    }
}
