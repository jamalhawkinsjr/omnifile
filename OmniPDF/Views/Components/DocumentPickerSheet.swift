import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Reliable UIKit document picker using `asCopy: true` so every file (On My iPhone/iPad, iCloud Drive,
/// Downloads, Google Drive, OneDrive, USB-C) is selectable and copied cleanly into the app's readable container
/// without SwiftUI `.fileImporter` sheet-collision or ESign security-scope failures.
struct DocumentPickerSheet: UIViewControllerRepresentable {
    let contentTypes: [UTType]
    let allowsMultipleSelection: Bool
    let onPick: ([URL]) -> Void

    init(
        contentTypes: [UTType] = [.item, .data, .content],
        allowsMultipleSelection: Bool = false,
        onPick: @escaping ([URL]) -> Void
    ) {
        self.contentTypes = contentTypes
        self.allowsMultipleSelection = allowsMultipleSelection
        self.onPick = onPick
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onPick: onPick)
    }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: contentTypes, asCopy: true)
        picker.allowsMultipleSelection = allowsMultipleSelection
        picker.shouldShowFileExtensions = true
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPick: ([URL]) -> Void

        init(onPick: @escaping ([URL]) -> Void) {
            self.onPick = onPick
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            guard !urls.isEmpty else { return }
            DispatchQueue.main.async {
                self.onPick(urls)
            }
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {}
    }
}

extension Array where Element == UTType {
    /// Broad content types using .data/.content so PDFs & images are always tappable while folders remain browsable.
    static let omniPDFCompatible: [UTType] = [.pdf, .data, .content, .image]
    /// Universal content types allowing selection of any file format while keeping folders browsable.
    static let omniAllFiles: [UTType] = [.data, .content, .pdf, .image, .movie, .audio, .archive, .text]
}
