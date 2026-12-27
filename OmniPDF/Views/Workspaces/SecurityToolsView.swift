import SwiftUI
import UniformTypeIdentifiers
import LocalAuthentication

struct SecurityToolsView: View {
    @Environment(AppState.self) private var appState
    @State private var mode: SecurityMode
    @State private var selectedFile: WorkspaceFile?
    @State private var userPassword = ""
    @State private var ownerPassword = ""
    @State private var flattenPDF = true
    @State private var showFileImporter = false
    @State private var vaultUnlocked = false
    @State private var vaultFiles: [WorkspaceFile] = []
    @State private var errorMessage: String?

    init(initialMode: SecurityMode = .protect) {
        _mode = State(initialValue: initialMode)
    }

    var body: some View {
        Form {
            Section {
                Picker("Security Tool", selection: $mode) {
                    ForEach(SecurityMode.allCases, id: \.self) { m in
                        Text(m.rawValue).tag(m)
                    }
                }
                .pickerStyle(.segmented)
            }

            if mode == .vault {
                vaultSection
            } else {
                Section("PDF Document") {
                    if let file = selectedFile {
                        HStack {
                            Image(systemName: "doc.fill").foregroundStyle(OmniTheme.brandRed)
                            VStack(alignment: .leading) {
                                Text(file.name).font(.subheadline.weight(.semibold))
                                Text(file.formattedSize).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("Change") { showFileImporter = true }
                        }
                    } else {
                        Button("Select PDF File") { showFileImporter = true }
                            .foregroundStyle(OmniTheme.brandRed)
                            .fontWeight(.semibold)
                    }
                }

                if mode == .protect {
                    Section("AES-256 Encryption") {
                        SecureField("Open Password (required to view)", text: $userPassword)
                        SecureField("Owner Password (optional)", text: $ownerPassword)
                    }
                } else if mode == .unlock {
                    Section("Unlock Password") {
                        SecureField("Current PDF Password", text: $userPassword)
                    }
                } else if mode == .metadata {
                    Section("Privacy & Optimization") {
                        Toggle("Flatten annotations & form fields", isOn: $flattenPDF)
                        Text("Removes hidden Author, Creator, Subject, and Keywords metadata from the PDF.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Section {
                    Button {
                        runSecurityAction()
                    } label: {
                        Text(actionTitle)
                    }
                    .buttonStyle(PrimaryRedButtonStyle(isDisabled: selectedFile == nil))
                    .disabled(selectedFile == nil)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
            }
        }
        .navigationTitle(mode.rawValue)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showFileImporter) {
            DocumentPickerSheet(contentTypes: .omniPDFCompatible, allowsMultipleSelection: false) { urls in
                if let imported = appState.importToSandbox(urls: urls).first {
                    if mode == .vault && vaultUnlocked {
                        let dest = appState.uniqueDestinationURL(for: imported.name, in: AppState.vaultDirectory)
                        try? FileManager.default.moveItem(at: imported.url, to: dest)
                        loadVaultFiles()
                    } else if imported.format == .pdf {
                        selectedFile = imported
                    } else {
                        errorMessage = "Please select a valid PDF file."
                    }
                }
            }
        }
        .alert("Security Error", isPresented: .constant(errorMessage != nil)) {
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

    @ViewBuilder
    private var vaultSection: some View {
        if !vaultUnlocked {
            Section {
                VStack(spacing: 14) {
                    Image(systemName: "faceid")
                        .font(.system(size: 44))
                        .foregroundStyle(OmniTheme.brandRed)
                    Text("Private Document Vault")
                        .font(.headline.weight(.bold))
                    Text("Authenticate with Face ID, Touch ID, or device passcode to open hidden documents.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button("Unlock Vault") {
                        authenticateVault()
                    }
                    .buttonStyle(PrimaryRedButtonStyle())
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
            }
        } else {
            Section("Vault Documents") {
                Button("+ Move PDF into Vault") {
                    showFileImporter = true
                }
                .foregroundStyle(OmniTheme.brandRed)
                .fontWeight(.semibold)

                if vaultFiles.isEmpty {
                    Text("No files inside your private vault yet.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(vaultFiles) { file in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(file.name).font(.subheadline.weight(.semibold))
                                Text(file.formattedSize).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            ShareLink(item: file.url) {
                                Image(systemName: "square.and.arrow.up")
                            }
                        }
                    }
                }
            }
        }
    }

    private var actionTitle: String {
        switch mode {
        case .protect: return "Encrypt & Protect PDF →"
        case .unlock: return "Unlock PDF →"
        case .metadata: return "Strip Metadata & Save →"
        case .vault: return "Unlock Vault"
        }
    }

    private func runSecurityAction() {
        guard let file = selectedFile else { return }
        let stem = file.url.deletingPathExtension().lastPathComponent
        do {
            let outputURL: URL
            switch mode {
            case .protect:
                guard !userPassword.isEmpty else {
                    errorMessage = "Please enter a password."
                    return
                }
                outputURL = try PDFEngine.shared.protectPDF(
                    sourceURL: file.url,
                    userPassword: userPassword,
                    ownerPassword: ownerPassword,
                    outputURL: appState.uniqueDestinationURL(for: "\(stem)_protected.pdf")
                )
            case .unlock:
                outputURL = try PDFEngine.shared.unlockPDF(
                    sourceURL: file.url,
                    password: userPassword,
                    outputURL: appState.uniqueDestinationURL(for: "\(stem)_unlocked.pdf")
                )
            case .metadata:
                outputURL = try PDFEngine.shared.stripMetadataAndFlatten(
                    sourceURL: file.url,
                    flatten: flattenPDF,
                    outputURL: appState.uniqueDestinationURL(for: "\(stem)_clean.pdf")
                )
            case .vault:
                return
            }

            appState.refreshRecentFiles()
            appState.activeResult = CompletedOperationResult(
                title: "\(mode.rawValue) complete!",
                subtitle: outputURL.lastPathComponent,
                outputURLs: [outputURL],
                originalSizeBytes: nil,
                finalSizeBytes: WorkspaceFile(url: outputURL).fileSizeBytes
            )
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func authenticateVault() {
        let context = LAContext()
        var err: NSError?
        if context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &err) {
            context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Unlock your OmniPDF private vault") { success, authErr in
                Task { @MainActor in
                    if success {
                        vaultUnlocked = true
                        loadVaultFiles()
                    } else if let authErr {
                        errorMessage = authErr.localizedDescription
                    }
                }
            }
        } else {
            errorMessage = err?.localizedDescription ?? "Biometric authentication unavailable."
        }
    }

    private func loadVaultFiles() {
        let urls = (try? FileManager.default.contentsOfDirectory(at: AppState.vaultDirectory, includingPropertiesForKeys: nil)) ?? []
        vaultFiles = urls.map { WorkspaceFile(url: $0) }
    }
}
