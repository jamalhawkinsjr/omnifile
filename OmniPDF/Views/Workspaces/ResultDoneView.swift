import SwiftUI

/// Authentic iLovePDF-style completion screen with green checkmark, size delta, Share/Save to Files, and quick tool chaining.
struct ResultDoneView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    let result: CompletedOperationResult

    var body: some View {
        NavigationStack {
            VStack(spacing: 22) {
                Spacer()

                ZStack {
                    Circle()
                        .fill(OmniTheme.green)
                        .frame(width: 76, height: 76)
                    Image(systemName: "checkmark")
                        .font(.system(size: 34, weight: .bold))
                        .foregroundStyle(.white)
                }

                VStack(spacing: 6) {
                    Text(result.title)
                        .font(.title2.weight(.heavy))
                        .multilineTextAlignment(.center)

                    Text(result.subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)

                    if let before = result.originalSizeBytes, before > 0 {
                        let beforeStr = ByteCountFormatter.string(fromByteCount: before, countStyle: .file)
                        let afterStr = ByteCountFormatter.string(fromByteCount: result.finalSizeBytes, countStyle: .file)
                        let pct = Int(round((1.0 - (Double(result.finalSizeBytes) / Double(before))) * 100))
                        Text("\(beforeStr) → \(afterStr)" + (pct > 0 ? " (-\(pct)%)" : ""))
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(OmniTheme.green)
                            .padding(.top, 2)
                    } else {
                        Text(ByteCountFormatter.string(fromByteCount: result.finalSizeBytes, countStyle: .file))
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal)

                VStack(spacing: 12) {
                    if let firstURL = result.outputURLs.first {
                        ShareLink(items: result.outputURLs) {
                            Label(
                                result.outputURLs.count > 1 ? "Share / Save \(result.outputURLs.count) Files" : "Save to Files / Share",
                                systemImage: "square.and.arrow.up"
                            )
                            .font(.headline.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 15)
                            .background(OmniTheme.brandRed, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }

                        // Chain output directly into another PDF tool if output is a PDF
                        if FileFormat.detect(from: firstURL) == .pdf {
                            VStack(spacing: 8) {
                                Text("Continue with this PDF:")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .padding(.top, 8)
                                HStack(spacing: 8) {
                                    chainButton("Compress") {
                                        appState.pendingImportedURLs = [firstURL]
                                        dismiss()
                                        appState.openTool(.compress)
                                    }
                                    chainButton("Edit / Sign") {
                                        appState.pendingImportedURLs = [firstURL]
                                        dismiss()
                                        appState.openTool(.editor(initialMode: .annotate))
                                    }
                                    chainButton("Protect") {
                                        appState.pendingImportedURLs = [firstURL]
                                        dismiss()
                                        appState.openTool(.security(initialMode: .protect))
                                    }
                                }
                            }
                        }
                    }
                }
                .frame(maxWidth: 420)
                .padding(.horizontal, 24)

                Spacer()

                Button("Back to All Tools") {
                    dismiss()
                    appState.goHome()
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.bottom, 16)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(OmniTheme.canvasBackground)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func chainButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(OmniTheme.cardSurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(OmniTheme.subtleBorder, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}
