import SwiftUI
import CoreText

/// Clean, searchable 25-font picker displaying the identified PDF font at the top and rendering every font live.
struct FontPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    let selectedFamily: PDFFontFamily
    let detectedPDFOriginalName: String?
    let matchQuality: FontMatchQuality
    let isBold: Bool
    let isItalic: Bool
    let onSelect: (PDFFontFamily) -> Void

    @State private var searchText = ""

    private func filteredFonts(in category: PDFFontCategory) -> [PDFFontFamily] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return PDFFontFamily.allCases.filter { font in
            font.category == category && (q.isEmpty || font.displayName.lowercased().contains(q))
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if let original = detectedPDFOriginalName, !original.isEmpty {
                    Section("Detected PDF Font") {
                        HStack(spacing: 12) {
                            Image(systemName: "textformat.abc")
                                .font(.title3)
                                .foregroundStyle(OmniTheme.brandRed)
                                .frame(width: 34, height: 34)
                                .background(OmniTheme.brandRed.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))

                            VStack(alignment: .leading, spacing: 2) {
                                Text(original)
                                    .font(.subheadline.weight(.bold))
                                HStack(spacing: 6) {
                                    Text(matchQuality.rawValue)
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(matchQuality == .exact ? OmniTheme.green : OmniTheme.blue)
                                    Text("→ \(selectedFamily.displayName)")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }

                ForEach(PDFFontCategory.allCases) { category in
                    let fonts = filteredFonts(in: category)
                    if !fonts.isEmpty {
                        Section(category.rawValue) {
                            ForEach(fonts) { family in
                                Button {
                                    onSelect(family)
                                    dismiss()
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(family.displayName)
                                                .font(Font(family.uiFont(size: 17, isBold: isBold, isItalic: isItalic) as CTFont))
                                                .foregroundStyle(.primary)
                                            Text("The quick brown fox jumps · 0123456789")
                                                .font(Font(family.uiFont(size: 12, isBold: false, isItalic: false) as CTFont))
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                        }
                                        Spacer()
                                        if family == selectedFamily {
                                            Image(systemName: "checkmark.circle.fill")
                                                .foregroundStyle(OmniTheme.brandRed)
                                        }
                                    }
                                    .padding(.vertical, 2)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .searchable(text: $searchText, prompt: "Search 25 fonts (Arial, Times, Georgia...)")
            .navigationTitle("Choose Font")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
