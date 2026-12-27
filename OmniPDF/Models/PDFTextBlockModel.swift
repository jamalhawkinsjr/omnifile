import Foundation
import SwiftUI
import UIKit

enum PDFFontFamily: String, CaseIterable, Identifiable, Hashable {
    case sans = "Helvetica"
    case serif = "Times"
    case mono = "Courier"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .sans: return "Sans"
        case .serif: return "Serif"
        case .mono: return "Mono"
        }
    }

    func uiFont(size: CGFloat, isBold: Bool, isItalic: Bool) -> UIFont {
        let baseName: String
        switch self {
        case .sans:
            if isBold && isItalic { baseName = "HelveticaNeue-BoldItalic" }
            else if isBold { baseName = "HelveticaNeue-Bold" }
            else if isItalic { baseName = "HelveticaNeue-Italic" }
            else { baseName = "HelveticaNeue" }
        case .serif:
            if isBold && isItalic { baseName = "TimesNewRomanPS-BoldItalicMT" }
            else if isBold { baseName = "TimesNewRomanPS-BoldMT" }
            else if isItalic { baseName = "TimesNewRomanPS-ItalicMT" }
            else { baseName = "TimesNewRomanPSMT" }
        case .mono:
            if isBold && isItalic { baseName = "Courier-BoldOblique" }
            else if isBold { baseName = "Courier-Bold" }
            else if isItalic { baseName = "Courier-Oblique" }
            else { baseName = "Courier" }
        }
        if let font = UIFont(name: baseName, size: size) {
            return font
        }
        var traits: UIFontDescriptor.SymbolicTraits = []
        if isBold { traits.insert(.traitBold) }
        if isItalic { traits.insert(.traitItalic) }
        let base = UIFont.systemFont(ofSize: size)
        if let desc = base.fontDescriptor.withSymbolicTraits(traits) {
            return UIFont(descriptor: desc, size: size)
        }
        return base
    }
}

enum PDFTextAlignmentOption: String, CaseIterable, Identifiable, Hashable {
    case left = "Left"
    case center = "Center"
    case right = "Right"

    var id: String { rawValue }

    var symbolName: String {
        switch self {
        case .left: return "text.alignleft"
        case .center: return "text.aligncenter"
        case .right: return "text.alignright"
        }
    }

    var nsAlignment: NSTextAlignment {
        switch self {
        case .left: return .left
        case .center: return .center
        case .right: return .right
        }
    }

    var swiftUIAlignment: TextAlignment {
        switch self {
        case .left: return .leading
        case .center: return .center
        case .right: return .trailing
        }
    }
}

struct RGBAColor: Hashable, Codable {
    var r: Double
    var g: Double
    var b: Double
    var a: Double

    static let white = RGBAColor(r: 1, g: 1, b: 1, a: 1)
    static let black = RGBAColor(r: 0.08, g: 0.08, b: 0.08, a: 1)
    static let darkGray = RGBAColor(r: 0.30, g: 0.33, b: 0.38, a: 1)
    static let brandRed = RGBAColor(r: 0.898, g: 0.196, b: 0.176, a: 1)
    static let navyBlue = RGBAColor(r: 0.10, g: 0.34, b: 0.78, a: 1)
    static let forestGreen = RGBAColor(r: 0.12, g: 0.56, b: 0.28, a: 1)

    static let presets: [(name: String, value: RGBAColor)] = [
        ("Black", .black),
        ("Gray", .darkGray),
        ("Red", .brandRed),
        ("Blue", .navyBlue),
        ("Green", .forestGreen)
    ]

    var uiColor: UIColor {
        UIColor(red: r, green: g, blue: b, alpha: a)
    }

    var swiftUIColor: Color {
        Color(red: r, green: g, blue: b, opacity: a)
    }
}

/// Represents either an existing text block detected on a PDF page or a newly inserted text block,
/// enabling Adobe Acrobat-style tap-to-edit, restyle, move, delete, and seamless vector PDF replacement.
struct EditablePDFTextBlock: Identifiable, Hashable {
    let id: UUID
    let pageIndex: Int
    /// Original normalized rect (0...1, top-left origin) used to seamlessly mask original PDF text.
    let originalNormalizedRect: CGRect
    /// Current normalized rect (0...1, top-left origin) where edited text will be drawn.
    var currentNormalizedRect: CGRect
    let originalText: String
    var text: String
    var fontFamily: PDFFontFamily
    var fontSize: CGFloat
    var isBold: Bool
    var isItalic: Bool
    var isUnderlined: Bool
    var alignment: PDFTextAlignmentOption
    var textColor: RGBAColor
    /// Auto-sampled page background color behind the original text block (so edits blend seamlessly even on colored cells).
    var backgroundColor: RGBAColor
    let isNewBlock: Bool
    var isDeleted: Bool
    let isFromOCR: Bool

    var hasChanges: Bool {
        if isNewBlock { return !isDeleted && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        if isDeleted { return true }
        return text != originalText || currentNormalizedRect != originalNormalizedRect || styleWasEdited
    }

    var styleWasEdited: Bool = false

    init(
        id: UUID = UUID(),
        pageIndex: Int,
        originalNormalizedRect: CGRect,
        currentNormalizedRect: CGRect? = nil,
        originalText: String,
        text: String? = nil,
        fontFamily: PDFFontFamily = .sans,
        fontSize: CGFloat = 13,
        isBold: Bool = false,
        isItalic: Bool = false,
        isUnderlined: Bool = false,
        alignment: PDFTextAlignmentOption = .left,
        textColor: RGBAColor = .black,
        backgroundColor: RGBAColor = .white,
        isNewBlock: Bool = false,
        isDeleted: Bool = false,
        isFromOCR: Bool = false
    ) {
        self.id = id
        self.pageIndex = pageIndex
        self.originalNormalizedRect = originalNormalizedRect
        self.currentNormalizedRect = currentNormalizedRect ?? originalNormalizedRect
        self.originalText = originalText
        self.text = text ?? originalText
        self.fontFamily = fontFamily
        self.fontSize = fontSize
        self.isBold = isBold
        self.isItalic = isItalic
        self.isUnderlined = isUnderlined
        self.alignment = alignment
        self.textColor = textColor
        self.backgroundColor = backgroundColor
        self.isNewBlock = isNewBlock
        self.isDeleted = isDeleted
        self.isFromOCR = isFromOCR
    }

    mutating func resetToOriginal() {
        text = originalText
        currentNormalizedRect = originalNormalizedRect
        isDeleted = false
        styleWasEdited = false
    }
}
