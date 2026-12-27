import SwiftUI

struct ToolsHomeView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var selectedCategory: ToolCategory = .all
    @State private var searchText: String = ""

    private var filteredTools: [ToolItem] {
        ToolItem.catalog.filter { tool in
            let matchesCategory = (selectedCategory == .all || tool.category == selectedCategory)
            let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let matchesQuery = q.isEmpty
                || tool.title.lowercased().contains(q)
                || tool.subtitle.lowercased().contains(q)
                || tool.keywords.contains(where: { $0.contains(q) })
            return matchesCategory && matchesQuery
        }
    }

    private var gridColumns: [GridItem] {
        let count = (sizeClass == .regular) ? 4 : 2
        return Array(repeating: GridItem(.flexible(), spacing: 14), count: count)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                // Clean iLovePDF-Style Hero Header
                VStack(spacing: 10) {
                    if sizeClass == .compact {
                        HStack(spacing: 8) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(OmniTheme.brandRed)
                                    .frame(width: 30, height: 30)
                                Image(systemName: "heart.fill")
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundStyle(.white)
                            }
                            Text("Omni")
                                .font(.title3.weight(.heavy))
                            + Text("PDF")
                                .font(.title3.weight(.heavy))
                                .foregroundStyle(OmniTheme.brandRed)
                            Spacer()
                        }
                        .padding(.bottom, 2)
                    }

                    Text("Every tool you need for PDFs & any file")
                        .font(sizeClass == .regular ? .system(size: 30, weight: .heavy) : .title2.weight(.heavy))
                        .multilineTextAlignment(sizeClass == .regular ? .center : .leading)
                        .frame(maxWidth: .infinity, alignment: sizeClass == .regular ? .center : .leading)

                    Text("Merge, split, compress, edit with Apple Pencil, sign, OCR, and convert 45+ file formats privately on your device.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(sizeClass == .regular ? .center : .leading)
                        .frame(maxWidth: 620, alignment: sizeClass == .regular ? .center : .leading)

                    // Search Bar
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(.secondary)
                        TextField("Search tools or formats (Merge, HEIC, MP4, Sign...)", text: $searchText)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        if !searchText.isEmpty {
                            Button {
                                searchText = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .background(OmniTheme.cardSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(OmniTheme.subtleBorder, lineWidth: 1))
                    .frame(maxWidth: 460)
                    .padding(.top, 4)
                }

                // Category Filter Pills
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(ToolCategory.allCases) { category in
                            let isSelected = (selectedCategory == category)
                            Button {
                                withAnimation(.easeOut(duration: 0.15)) {
                                    selectedCategory = category
                                }
                            } label: {
                                Text(category.rawValue)
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(isSelected ? .white : .primary)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background(
                                        Capsule()
                                            .fill(isSelected ? OmniTheme.brandRed : OmniTheme.cardSurface)
                                    )
                                    .overlay(
                                        Capsule()
                                            .stroke(isSelected ? Color.clear : OmniTheme.subtleBorder, lineWidth: 1)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 2)
                }

                // Color-Coded Tool Grid (Iconic iLovePDF Style)
                LazyVGrid(columns: gridColumns, spacing: 14) {
                    ForEach(filteredTools) { tool in
                        Button {
                            appState.openTool(tool.destination)
                        } label: {
                            ToolCardTile(tool: tool)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, sizeClass == .regular ? 28 : 16)
            .padding(.vertical, 20)
        }
        .background(OmniTheme.canvasBackground)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .navigationBar)
    }
}

private struct ToolCardTile: View {
    let tool: ToolItem

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(tool.colorHex.color)
                    .frame(width: 44, height: 44)
                Image(systemName: tool.symbolName)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.white)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(tool.title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Text(tool.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: 132, alignment: .topLeading)
        .padding(16)
        .background(OmniTheme.cardSurface, in: RoundedRectangle(cornerRadius: OmniTheme.cornerRadiusCard, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: OmniTheme.cornerRadiusCard, style: .continuous)
                .stroke(OmniTheme.subtleBorder, lineWidth: 1)
        )
    }
}
