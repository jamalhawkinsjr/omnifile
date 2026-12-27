import Foundation
import SwiftUI
import UIKit

enum PDFFontCategory: String, CaseIterable, Identifiable {
    case sansSerif = "Sans-Serif"
    case serif = "Serif"
    case monospace = "Monospace"
    case display = "Script & Display"

    var id: String { rawValue }
}

enum FontMatchQuality: String, Hashable, Codable {
    case exact = "Exact Font Match"
    case closeMatch = "Matched Similar Font"
    case ocrDetected = "OCR Estimated Font"
    case manual = "Custom Selected"
}

/// Comprehensive catalog of 25 crisp fonts built natively into iOS 17+ & iPadOS 17+.
enum PDFFontFamily: String, CaseIterable, Identifiable, Hashable, Codable {
    // Sans-Serif (11)
    case sfPro = "SF Pro"
    case helveticaNeue = "Helvetica Neue"
    case arial = "Arial"
    case avenirNext = "Avenir Next"
    case verdana = "Verdana"
    case trebuchetMS = "Trebuchet MS"
    case futura = "Futura"
    case gillSans = "Gill Sans"
    case optima = "Optima"
    case dinAlternate = "DIN Alternate"
    case arialRounded = "Arial Rounded"

    // Serif (9)
    case timesNewRoman = "Times New Roman"
    case georgia = "Georgia"
    case palatino = "Palatino"
    case baskerville = "Baskerville"
    case charter = "Charter"
    case hoeflerText = "Hoefler Text"
    case didot = "Didot"
    case bodoni72 = "Bodoni 72"
    case iowanOldStyle = "Iowan Old Style"

    // Monospace (2)
    case courierNew = "Courier New"
    case menlo = "Menlo"

    // Script & Display (3)
    case noteworthy = "Noteworthy"
    case snellRoundhand = "Snell Roundhand"
    case markerFelt = "Marker Felt"

    var id: String { rawValue }
    var displayName: String { rawValue }

    var category: PDFFontCategory {
        switch self {
        case .sfPro, .helveticaNeue, .arial, .avenirNext, .verdana, .trebuchetMS,
             .futura, .gillSans, .optima, .dinAlternate, .arialRounded:
            return .sansSerif
        case .timesNewRoman, .georgia, .palatino, .baskerville, .charter,
             .hoeflerText, .didot, .bodoni72, .iowanOldStyle:
            return .serif
        case .courierNew, .menlo:
            return .monospace
        case .noteworthy, .snellRoundhand, .markerFelt:
            return .display
        }
    }

    /// Resolves the exact native UIFont (with Bold / Italic traits) for both SwiftUI preview & CoreGraphics PDF drawing.
    func uiFont(size: CGFloat, isBold: Bool, isItalic: Bool) -> UIFont {
        if self == .sfPro {
            return systemFontWithTraits(size: size, isBold: isBold, isItalic: isItalic)
        }

        if let exact = postScriptName(isBold: isBold, isItalic: isItalic),
           let font = UIFont(name: exact, size: size) {
            return font
        }

        // Fall back to family descriptor + symbolic traits
        let baseDescriptor = UIFontDescriptor(fontAttributes: [.family: uiKitFamilyName])
        var traits: UIFontDescriptor.SymbolicTraits = []
        if isBold { traits.insert(.traitBold) }
        if isItalic { traits.insert(.traitItalic) }
        if !traits.isEmpty, let styled = baseDescriptor.withSymbolicTraits(traits) {
            let candidate = UIFont(descriptor: styled, size: size)
            return candidate
        }
        if let regular = UIFont(name: regularFallbackPostScript, size: size) {
            return regular
        }
        return systemFontWithTraits(size: size, isBold: isBold, isItalic: isItalic)
    }

    private var uiKitFamilyName: String {
        switch self {
        case .arialRounded: return "Arial Rounded MT Bold"
        case .bodoni72: return "Bodoni 72"
        default: return rawValue
        }
    }

    private var regularFallbackPostScript: String {
        switch self {
        case .sfPro: return ".SFUI-Regular"
        case .helveticaNeue: return "HelveticaNeue"
        case .arial: return "ArialMT"
        case .avenirNext: return "AvenirNext-Regular"
        case .verdana: return "Verdana"
        case .trebuchetMS: return "TrebuchetMS"
        case .futura: return "Futura-Medium"
        case .gillSans: return "GillSans"
        case .optima: return "Optima-Regular"
        case .dinAlternate: return "DINAlternate-Bold"
        case .arialRounded: return "ArialRoundedMTBold"
        case .timesNewRoman: return "TimesNewRomanPSMT"
        case .georgia: return "Georgia"
        case .palatino: return "Palatino-Roman"
        case .baskerville: return "Baskerville"
        case .charter: return "Charter-Roman"
        case .hoeflerText: return "HoeflerText-Regular"
        case .didot: return "Didot"
        case .bodoni72: return "BodoniSvtyTwoITCTT-Book"
        case .iowanOldStyle: return "IowanOldStyle-Roman"
        case .courierNew: return "CourierNewPSMT"
        case .menlo: return "Menlo-Regular"
        case .noteworthy: return "Noteworthy-Light"
        case .snellRoundhand: return "SnellRoundhand"
        case .markerFelt: return "MarkerFelt-Thin"
        }
    }

    private func postScriptName(isBold: Bool, isItalic: Bool) -> String? {
        switch self {
        case .helveticaNeue:
            if isBold && isItalic { return "HelveticaNeue-BoldItalic" }
            if isBold { return "HelveticaNeue-Bold" }
            if isItalic { return "HelveticaNeue-Italic" }
            return "HelveticaNeue"
        case .arial:
            if isBold && isItalic { return "Arial-BoldItalicMT" }
            if isBold { return "Arial-BoldMT" }
            if isItalic { return "Arial-ItalicMT" }
            return "ArialMT"
        case .avenirNext:
            if isBold && isItalic { return "AvenirNext-BoldItalic" }
            if isBold { return "AvenirNext-Bold" }
            if isItalic { return "AvenirNext-Italic" }
            return "AvenirNext-Regular"
        case .verdana:
            if isBold && isItalic { return "Verdana-BoldItalic" }
            if isBold { return "Verdana-Bold" }
            if isItalic { return "Verdana-Italic" }
            return "Verdana"
        case .trebuchetMS:
            if isBold && isItalic { return "Trebuchet-BoldItalic" }
            if isBold { return "TrebuchetMS-Bold" }
            if isItalic { return "TrebuchetMS-Italic" }
            return "TrebuchetMS"
        case .futura:
            if isBold { return "Futura-Bold" }
            if isItalic { return "Futura-MediumItalic" }
            return "Futura-Medium"
        case .gillSans:
            if isBold && isItalic { return "GillSans-BoldItalic" }
            if isBold { return "GillSans-Bold" }
            if isItalic { return "GillSans-Italic" }
            return "GillSans"
        case .optima:
            if isBold && isItalic { return "Optima-BoldItalic" }
            if isBold { return "Optima-Bold" }
            if isItalic { return "Optima-Italic" }
            return "Optima-Regular"
        case .timesNewRoman:
            if isBold && isItalic { return "TimesNewRomanPS-BoldItalicMT" }
            if isBold { return "TimesNewRomanPS-BoldMT" }
            if isItalic { return "TimesNewRomanPS-ItalicMT" }
            return "TimesNewRomanPSMT"
        case .georgia:
            if isBold && isItalic { return "Georgia-BoldItalic" }
            if isBold { return "Georgia-Bold" }
            if isItalic { return "Georgia-Italic" }
            return "Georgia"
        case .palatino:
            if isBold && isItalic { return "Palatino-BoldItalic" }
            if isBold { return "Palatino-Bold" }
            if isItalic { return "Palatino-Italic" }
            return "Palatino-Roman"
        case .baskerville:
            if isBold && isItalic { return "Baskerville-BoldItalic" }
            if isBold { return "Baskerville-Bold" }
            if isItalic { return "Baskerville-Italic" }
            return "Baskerville"
        case .charter:
            if isBold && isItalic { return "Charter-BoldItalic" }
            if isBold { return "Charter-Bold" }
            if isItalic { return "Charter-Italic" }
            return "Charter-Roman"
        case .hoeflerText:
            if isBold && isItalic { return "HoeflerText-BlackItalic" }
            if isBold { return "HoeflerText-Black" }
            if isItalic { return "HoeflerText-Italic" }
            return "HoeflerText-Regular"
        case .didot:
            if isBold { return "Didot-Bold" }
            if isItalic { return "Didot-Italic" }
            return "Didot"
        case .bodoni72:
            if isBold { return "BodoniSvtyTwoITCTT-Bold" }
            if isItalic { return "BodoniSvtyTwoITCTT-BookIta" }
            return "BodoniSvtyTwoITCTT-Book"
        case .iowanOldStyle:
            if isBold && isItalic { return "IowanOldStyle-BoldItalic" }
            if isBold { return "IowanOldStyle-Bold" }
            if isItalic { return "IowanOldStyle-Italic" }
            return "IowanOldStyle-Roman"
        case .courierNew:
            if isBold && isItalic { return "CourierNewPS-BoldItalicMT" }
            if isBold { return "CourierNewPS-BoldMT" }
            if isItalic { return "CourierNewPS-ItalicMT" }
            return "CourierNewPSMT"
        case .menlo:
            if isBold && isItalic { return "Menlo-BoldItalic" }
            if isBold { return "Menlo-Bold" }
            if isItalic { return "Menlo-Italic" }
            return "Menlo-Regular"
        case .noteworthy:
            return isBold ? "Noteworthy-Bold" : "Noteworthy-Light"
        case .snellRoundhand:
            return isBold ? "SnellRoundhand-Bold" : "SnellRoundhand"
        case .markerFelt:
            return isBold ? "MarkerFelt-Wide" : "MarkerFelt-Thin"
        default:
            return nil
        }
    }

    private func systemFontWithTraits(size: CGFloat, isBold: Bool, isItalic: Bool) -> UIFont {
        var traits: UIFontDescriptor.SymbolicTraits = []
        if isBold { traits.insert(.traitBold) }
        if isItalic { traits.insert(.traitItalic) }
        let base = UIFont.systemFont(ofSize: size, weight: isBold ? .bold : .regular)
        if let desc = base.fontDescriptor.withSymbolicTraits(traits) {
            return UIFont(descriptor: desc, size: size)
        }
        return base
    }
}

/// Maps any embedded PDF font name (e.g. "ABCDEF+Calibri-Bold", "TimesNewRomanPSMT", "ArialMT")
/// to an exact installed iOS font or closest metric-compatible PDFFontFamily.
enum PDFFontMatcher {
    struct MatchResult {
        let family: PDFFontFamily
        let exactInstalledPostScriptName: String?
        let cleanedOriginalName: String
        let isBold: Bool
        let isItalic: Bool
        let quality: FontMatchQuality
    }

    static func cleanPDFSubsetPrefix(_ rawName: String) -> String {
        // Embedded PDF fonts often start with a 6-uppercase-letter subset tag like "BCDFEE+Calibri-Bold"
        if let plusIdx = rawName.firstIndex(of: "+") {
            let prefix = rawName[..<plusIdx]
            if prefix.count == 6 && prefix.allSatisfy({ $0.isUppercase && $0.isASCII }) {
                return String(rawName[rawName.index(after: plusIdx)...])
            }
        }
        return rawName
    }

    static func match(rawFontName: String, traits: UIFontDescriptor.SymbolicTraits = []) -> MatchResult {
        let cleaned = cleanPDFSubsetPrefix(rawFontName).trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = cleaned.lowercased()

        let isBold = traits.contains(.traitBold)
            || lower.contains("bold") || lower.contains("black") || lower.contains("heavy")
            || lower.contains("semibold") || lower.contains("demi") || lower.contains("-bd")
        let isItalic = traits.contains(.traitItalic)
            || lower.contains("italic") || lower.contains("oblique") || lower.contains("slant") || lower.contains("-it")

        // 1. Check if the exact PostScript font is installed directly on iOS/iPadOS!
        let exactPS: String? = (UIFont(name: cleaned, size: 12) != nil) ? cleaned : nil

        // 2. Match to our 25-font catalog (exact family first, then closest metric-equivalent)
        let mapped: (PDFFontFamily, Bool) = {
            if lower.contains("times") { return (.timesNewRoman, true) }
            if lower.contains("arialrounded") { return (.arialRounded, true) }
            if lower.contains("arial") { return (.arial, true) }
            if lower.contains("helvetica") { return (.helveticaNeue, true) }
            if lower.contains("avenir") { return (.avenirNext, true) }
            if lower.contains("verdana") { return (.verdana, true) }
            if lower.contains("trebuchet") { return (.trebuchetMS, true) }
            if lower.contains("futura") { return (.futura, true) }
            if lower.contains("gillsans") || lower.contains("gill sans") { return (.gillSans, true) }
            if lower.contains("optima") { return (.optima, true) }
            if lower.contains("din") { return (.dinAlternate, true) }
            if lower.contains("georgia") { return (.georgia, true) }
            if lower.contains("palatino") || lower.contains("bookantiqua") { return (.palatino, lower.contains("palatino")) }
            if lower.contains("baskerville") { return (.baskerville, true) }
            if lower.contains("charter") { return (.charter, true) }
            if lower.contains("hoefler") { return (.hoeflerText, true) }
            if lower.contains("didot") { return (.didot, true) }
            if lower.contains("bodoni") { return (.bodoni72, true) }
            if lower.contains("iowan") { return (.iowanOldStyle, true) }
            if lower.contains("courier") { return (.courierNew, true) }
            if lower.contains("menlo") || lower.contains("monaco") { return (.menlo, lower.contains("menlo")) }
            if lower.contains("noteworthy") { return (.noteworthy, true) }
            if lower.contains("snell") { return (.snellRoundhand, true) }
            if lower.contains("marker") { return (.markerFelt, true) }

            // High-accuracy cross-platform Office / Google / Linux PDF font equivalents
            if lower.contains("calibri") || lower.contains("carlito") || lower.contains("segoe") || lower.contains("inter") || lower.contains("sfpro") || lower.contains("sfui") {
                return (.sfPro, lower.contains("sfpro") || lower.contains("sfui"))
            }
            if lower.contains("roboto") || lower.contains("opensans") || lower.contains("lato") || lower.contains("noto") || lower.contains("aptos") || lower.contains("liberation sans") {
                return (.helveticaNeue, false)
            }
            if lower.contains("tahoma") || lower.contains("dejavusans") { return (.verdana, false) }
            if lower.contains("montserrat") || lower.contains("centurygothic") || lower.contains("poppins") { return (.futura, false) }
            if lower.contains("cambria") || lower.contains("caladea") || lower.contains("constantia") || lower.contains("merriweather") { return (.charter, false) }
            if lower.contains("garamond") || lower.contains("minion") || lower.contains("caslon") { return (.baskerville, false) }
            if lower.contains("consolas") || lower.contains("fira") || lower.contains("jetbrains") || lower.contains("mono") || lower.contains("code") { return (.menlo, false) }
            if lower.contains("serif") || lower.contains("roman") { return (.timesNewRoman, false) }
            if lower.contains("comic") || lower.contains("hand") { return (.noteworthy, false) }
            return (.helveticaNeue, false)
        }()

        let quality: FontMatchQuality = (exactPS != nil || mapped.1) ? .exact : .closeMatch
        return MatchResult(
            family: mapped.0,
            exactInstalledPostScriptName: exactPS,
            cleanedOriginalName: cleaned.isEmpty ? mapped.0.displayName : cleaned,
            isBold: isBold,
            isItalic: isItalic,
            quality: quality
        )
    }
}

enum PDFTextAlignmentOption: String, CaseIterable, Identifiable, Hashable, Codable {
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
    static let black = RGBAColor(r: 0.06, g: 0.06, b: 0.06, a: 1)
    static let charcoal = RGBAColor(r: 0.20, g: 0.22, b: 0.25, a: 1)
    static let darkGray = RGBAColor(r: 0.42, g: 0.45, b: 0.50, a: 1)
    static let brandRed = RGBAColor(r: 0.898, g: 0.196, b: 0.176, a: 1)
    static let navyBlue = RGBAColor(r: 0.09, g: 0.27, b: 0.62, a: 1)
    static let royalBlue = RGBAColor(r: 0.17, g: 0.49, b: 0.91, a: 1)
    static let forestGreen = RGBAColor(r: 0.12, g: 0.56, b: 0.28, a: 1)

    static let presets: [(name: String, value: RGBAColor)] = [
        ("Black", .black),
        ("Charcoal", .charcoal),
        ("Gray", .darkGray),
        ("Navy", .navyBlue),
        ("Blue", .royalBlue),
        ("Red", .brandRed),
        ("Green", .forestGreen),
        ("White", .white)
    ]

    init(r: Double, g: Double, b: Double, a: Double = 1.0) {
        self.r = r; self.g = g; self.b = b; self.a = a
    }

    init(uiColor: UIColor) {
        var rr: CGFloat = 0, gg: CGFloat = 0, bb: CGFloat = 0, aa: CGFloat = 1
        if uiColor.getRed(&rr, green: &gg, blue: &bb, alpha: &aa) {
            self.r = Double(rr); self.g = Double(gg); self.b = Double(bb); self.a = Double(aa)
        } else {
            self.r = 0.06; self.g = 0.06; self.b = 0.06; self.a = 1
        }
    }

    var uiColor: UIColor {
        UIColor(red: r, green: g, blue: b, alpha: a)
    }

    var swiftUIColor: Color {
        Color(red: r, green: g, blue: b, opacity: a)
    }
}

/// Represents either an existing text block detected on a PDF page or a newly inserted text block,
/// preserving exact identified PDF font metadata and auto-sampled page background color.
struct EditablePDFTextBlock: Identifiable, Hashable {
    let id: UUID
    let pageIndex: Int
    /// Original normalized rect (0...1, top-left origin in cropBox coordinates) used to cleanly mask old text.
    let originalNormalizedRect: CGRect
    /// Current normalized rect (0...1, top-left origin in cropBox coordinates) where edited text is drawn.
    var currentNormalizedRect: CGRect
    let originalText: String
    var text: String
    var fontFamily: PDFFontFamily
    /// Exact installed iOS PostScript font name detected from the PDF (cleared once user manually chooses another family/style).
    var exactPostScriptFontName: String?
    /// Human-readable font name originally identified inside the PDF (e.g. "Calibri-Bold" or "TimesNewRomanPSMT").
    let detectedPDFOriginalFontName: String?
    var fontMatchQuality: FontMatchQuality
    var fontSize: CGFloat
    var isBold: Bool
    var isItalic: Bool
    var isUnderlined: Bool
    var alignment: PDFTextAlignmentOption
    var textColor: RGBAColor
    var backgroundColor: RGBAColor
    let isNewBlock: Bool
    var isDeleted: Bool
    let isFromOCR: Bool
    var styleWasEdited: Bool = false

    // Original style snapshot for clean Reset
    private let origFontFamily: PDFFontFamily
    private let origExactPS: String?
    private let origFontSize: CGFloat
    private let origBold: Bool
    private let origItalic: Bool
    private let origUnderlined: Bool
    private let origTextColor: RGBAColor

    var hasChanges: Bool {
        if isNewBlock { return !isDeleted && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        if isDeleted { return true }
        return text != originalText || currentNormalizedRect != originalNormalizedRect || styleWasEdited
    }

    func resolvedUIFont(scale: CGFloat = 1.0) -> UIFont {
        let scaledSize = max(fontSize * scale, 6)
        if !styleWasEdited, let exact = exactPostScriptFontName, let exactFont = UIFont(name: exact, size: scaledSize) {
            return exactFont
        }
        return fontFamily.uiFont(size: scaledSize, isBold: isBold, isItalic: isItalic)
    }

    init(
        id: UUID = UUID(),
        pageIndex: Int,
        originalNormalizedRect: CGRect,
        currentNormalizedRect: CGRect? = nil,
        originalText: String,
        text: String? = nil,
        fontFamily: PDFFontFamily = .helveticaNeue,
        exactPostScriptFontName: String? = nil,
        detectedPDFOriginalFontName: String? = nil,
        fontMatchQuality: FontMatchQuality = .manual,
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
        self.exactPostScriptFontName = exactPostScriptFontName
        self.detectedPDFOriginalFontName = detectedPDFOriginalFontName
        self.fontMatchQuality = fontMatchQuality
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

        self.origFontFamily = fontFamily
        self.origExactPS = exactPostScriptFontName
        self.origFontSize = fontSize
        self.origBold = isBold
        self.origItalic = isItalic
        self.origUnderlined = isUnderlined
        self.origTextColor = textColor
    }

    mutating func resetToOriginal() {
        text = originalText
        currentNormalizedRect = originalNormalizedRect
        fontFamily = origFontFamily
        exactPostScriptFontName = origExactPS
        fontSize = origFontSize
        isBold = origBold
        isItalic = origItalic
        isUnderlined = origUnderlined
        textColor = origTextColor
        isDeleted = false
        styleWasEdited = false
    }
}
