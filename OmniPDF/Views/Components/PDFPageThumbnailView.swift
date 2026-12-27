import SwiftUI
import PDFKit

/// Renders a crisp asynchronous thumbnail for any PDF page, image, or document item.
struct PDFPageThumbnailView: View {
    let item: MergePageItem
    @State private var thumbnail: UIImage?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.white)
                .shadow(color: .black.opacity(0.08), radius: 4, y: 2)

            if item.isBlankPage {
                Text("Blank Page")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.gray)
            } else if let thumbnail {
                Image(uiImage: thumbnail)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .rotationEffect(.degrees(Double(item.rotationDegrees)))
                    .padding(4)
            } else {
                VStack(spacing: 4) {
                    Image(systemName: "doc.fill")
                        .font(.title2)
                        .foregroundStyle(OmniTheme.brandRed)
                    Text(item.sourceFormat.displayName)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.gray)
                }
            }
        }
        .aspectRatio(3 / 4, contentMode: .fit)
        .task(id: item.id) {
            thumbnail = await loadThumbnail()
        }
    }

    private func loadThumbnail() async -> UIImage? {
        guard !item.isBlankPage else { return nil }
        return await Task.detached(priority: .utility) {
            if item.sourceFormat == .pdf,
               let doc = PDFDocument(url: item.sourceURL),
               let page = doc.page(at: item.pageIndex) {
                return page.thumbnail(of: CGSize(width: 240, height: 320), for: .mediaBox)
            }
            if item.sourceFormat.category == .image {
                return UIImage(contentsOfFile: item.sourceURL.path)
            }
            return nil
        }.value
    }
}
