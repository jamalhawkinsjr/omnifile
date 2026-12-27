import UIKit
import UniformTypeIdentifiers

/// Share Sheet Extension allowing users to send files, photos, or videos directly from Safari, Files, Mail, Photos, or WhatsApp into OmniPDF.
final class ShareViewController: UIViewController {
    private let appGroupID = "group.com.omnipdf.studio"

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        handleIncomingItems()
    }

    private func handleIncomingItems() {
        guard let extensionItems = extensionContext?.inputItems as? [NSExtensionItem] else {
            finish()
            return
        }

        let providers = extensionItems.flatMap { $0.attachments ?? [] }
        guard !providers.isEmpty,
              let groupURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) else {
            finish()
            return
        }

        let inbox = groupURL.appendingPathComponent("SharedInbox", isDirectory: true)
        try? FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)

        let group = DispatchGroup()
        for provider in providers {
            guard let typeId = provider.registeredTypeIdentifiers.first else { continue }
            group.enter()
            provider.loadFileRepresentation(forTypeIdentifier: typeId) { url, _ in
                defer { group.leave() }
                guard let url else { return }
                let dest = inbox.appendingPathComponent("\(Int(Date().timeIntervalSince1970))_\(url.lastPathComponent)")
                try? FileManager.default.copyItem(at: url, to: dest)
            }
        }

        group.notify(queue: .main) { [weak self] in
            self?.openHostApp()
            self?.finish()
        }
    }

    private func openHostApp() {
        guard let url = URL(string: "omnipdf://import") else { return }
        let selector = NSSelectorFromString("openURL:")
        var responder: UIResponder? = self
        while let current = responder {
            if current.responds(to: selector) {
                _ = current.perform(selector, with: url)
                return
            }
            responder = current.next
        }
    }

    private func finish() {
        extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
    }
}
