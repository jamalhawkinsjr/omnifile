import SwiftUI

enum ToolCategory: String, CaseIterable, Identifiable, Hashable {
    case all = "All"
    case organize = "Organize PDF"
    case optimize = "Optimize"
    case pdfConvert = "Convert PDF"
    case edit = "Edit & Sign"
    case security = "Security"
    case anyFile = "Convert Any File"

    var id: String { rawValue }
}

enum ToolWorkspaceDestination: Hashable {
    case mergeOrganize(initialMode: OrganizeMode = .merge)
    case compress
    case editor(initialMode: EditorLaunchMode = .annotate)
    case universalConverter(initialCategory: FileFormatCategory? = nil, presetTarget: FileFormat? = nil)
    case security(initialMode: SecurityMode = .protect)
    case scanner
}

enum OrganizeMode: String, CaseIterable, Hashable {
    case merge = "Merge PDF"
    case split = "Split PDF"
    case organize = "Organize & Rotate"
}

enum EditorLaunchMode: String, CaseIterable, Hashable {
    case annotate = "Edit & Pencil"
    case sign = "Sign PDF"
    case watermark = "Watermark & Page #"
    case ocr = "OCR PDF"
    case redact = "Redact PDF"
}

enum SecurityMode: String, CaseIterable, Hashable {
    case protect = "Protect PDF"
    case unlock = "Unlock PDF"
    case metadata = "Metadata & Flatten"
    case vault = "Face ID Vault"
}

struct ToolItem: Identifiable, Hashable {
    let id: String
    let title: String
    let subtitle: String
    let symbolName: String
    let colorHex: ToolColor
    let category: ToolCategory
    let destination: ToolWorkspaceDestination
    let keywords: [String]

    enum ToolColor: Hashable {
        case red, green, blue, orange, coral, teal, purple, indigo, slate

        var color: Color {
            switch self {
            case .red: return OmniTheme.brandRed
            case .green: return OmniTheme.green
            case .blue: return OmniTheme.blue
            case .orange: return OmniTheme.orange
            case .coral: return OmniTheme.coral
            case .teal: return OmniTheme.teal
            case .purple: return OmniTheme.purple
            case .indigo: return OmniTheme.indigo
            case .slate: return OmniTheme.slate
            }
        }
    }

    static let catalog: [ToolItem] = [
        // Organize PDF
        ToolItem(
            id: "merge",
            title: "Merge PDF",
            subtitle: "Combine PDFs, photos & docs in the order you want.",
            symbolName: "doc.on.doc.fill",
            colorHex: .red,
            category: .organize,
            destination: .mergeOrganize(initialMode: .merge),
            keywords: ["combine", "join", "gabung", "merge"]
        ),
        ToolItem(
            id: "split",
            title: "Split PDF",
            subtitle: "Separate page ranges or extract specific pages into new PDFs.",
            symbolName: "rectangle.split.2x1.fill",
            colorHex: .red,
            category: .organize,
            destination: .mergeOrganize(initialMode: .split),
            keywords: ["split", "extract", "pisah", "cut"]
        ),
        ToolItem(
            id: "organize",
            title: "Organize & Rotate",
            subtitle: "Reorder, rotate, crop margins, duplicate, or delete pages.",
            symbolName: "square.grid.2x2.fill",
            colorHex: .red,
            category: .organize,
            destination: .mergeOrganize(initialMode: .organize),
            keywords: ["rotate", "reorder", "crop", "delete", "pages"]
        ),

        // Optimize
        ToolItem(
            id: "compress",
            title: "Compress PDF",
            subtitle: "Reduce file size while optimizing for best PDF quality.",
            symbolName: "arrow.down.right.and.arrow.up.left",
            colorHex: .green,
            category: .optimize,
            destination: .compress,
            keywords: ["compress", "shrink", "kompres", "size", "mb"]
        ),
        ToolItem(
            id: "ocr",
            title: "OCR PDF",
            subtitle: "Make scanned PDFs & photos searchable and copyable text.",
            symbolName: "doc.text.viewfinder",
            colorHex: .green,
            category: .optimize,
            destination: .editor(initialMode: .ocr),
            keywords: ["ocr", "scan", "text", "searchable", "vision"]
        ),
        ToolItem(
            id: "scanner",
            title: "Scan to PDF",
            subtitle: "Capture multi-page documents with auto perspective fix.",
            symbolName: "camera.viewfinder",
            colorHex: .green,
            category: .optimize,
            destination: .scanner,
            keywords: ["camera", "scan", "document", "paper"]
        ),

        // Edit & Sign
        ToolItem(
            id: "edit",
            title: "Edit PDF",
            subtitle: "Edit existing PDF text like Acrobat, style fonts, move & draw with Pencil.",
            symbolName: "pencil.and.outline",
            colorHex: .purple,
            category: .edit,
            destination: .editor(initialMode: .annotate),
            keywords: ["edit", "acrobat", "pencil", "draw", "annotate", "highlight", "text", "font"]
        ),
        ToolItem(
            id: "sign",
            title: "Sign PDF",
            subtitle: "Draw or save your signature and place it anywhere on PDF.",
            symbolName: "signature",
            colorHex: .purple,
            category: .edit,
            destination: .editor(initialMode: .sign),
            keywords: ["sign", "signature", "tanda tangan", "ttd"]
        ),
        ToolItem(
            id: "watermark",
            title: "Watermark & Page #",
            subtitle: "Stamp custom text, headers, footers, or page numbers.",
            symbolName: "drop.fill",
            colorHex: .purple,
            category: .edit,
            destination: .editor(initialMode: .watermark),
            keywords: ["watermark", "page numbers", "header", "footer", "stamp"]
        ),

        // Convert PDF
        ToolItem(
            id: "img2pdf",
            title: "JPG / HEIC to PDF",
            subtitle: "Convert iPhone HEIC, PNG, JPG or WEBP photos into PDF.",
            symbolName: "photo.on.rectangle.angled",
            colorHex: .orange,
            category: .pdfConvert,
            destination: .universalConverter(initialCategory: .image, presetTarget: .pdf),
            keywords: ["jpg", "heic", "png", "photo", "image", "pdf"]
        ),
        ToolItem(
            id: "pdf2img",
            title: "PDF to JPG / PNG",
            subtitle: "Export every PDF page as crisp high-resolution images.",
            symbolName: "photo.stack.fill",
            colorHex: .orange,
            category: .pdfConvert,
            destination: .universalConverter(initialCategory: .document, presetTarget: .png),
            keywords: ["pdf to jpg", "pdf to png", "extract images"]
        ),
        ToolItem(
            id: "word",
            title: "Word ↔ PDF",
            subtitle: "Convert DOCX, RTF, HTML, Markdown & TXT to or from PDF.",
            symbolName: "doc.richtext.fill",
            colorHex: .blue,
            category: .pdfConvert,
            destination: .universalConverter(initialCategory: .document, presetTarget: .pdf),
            keywords: ["word", "docx", "doc", "rtf", "markdown", "html", "pdf"]
        ),
        ToolItem(
            id: "excel",
            title: "Excel & CSV ↔ PDF",
            subtitle: "Convert XLSX, CSV spreadsheets to PDF or structured data.",
            symbolName: "tablecells.fill",
            colorHex: .teal,
            category: .pdfConvert,
            destination: .universalConverter(initialCategory: .document, presetTarget: .pdf),
            keywords: ["excel", "xlsx", "csv", "spreadsheet", "pdf"]
        ),
        ToolItem(
            id: "ppt",
            title: "PowerPoint ↔ PDF",
            subtitle: "Turn PPTX & Keynote decks into clean shareable PDFs.",
            symbolName: "play.rectangle.fill",
            colorHex: .coral,
            category: .pdfConvert,
            destination: .universalConverter(initialCategory: .document, presetTarget: .pdf),
            keywords: ["powerpoint", "pptx", "slides", "keynote", "pdf"]
        ),

        // Security
        ToolItem(
            id: "protect",
            title: "Protect PDF",
            subtitle: "Lock PDF with AES-256 open & permission passwords.",
            symbolName: "lock.doc.fill",
            colorHex: .slate,
            category: .security,
            destination: .security(initialMode: .protect),
            keywords: ["password", "encrypt", "lock", "aes", "security"]
        ),
        ToolItem(
            id: "unlock",
            title: "Unlock PDF",
            subtitle: "Remove password restriction from PDFs you have access to.",
            symbolName: "lock.open.fill",
            colorHex: .slate,
            category: .security,
            destination: .security(initialMode: .unlock),
            keywords: ["unlock", "decrypt", "remove password"]
        ),
        ToolItem(
            id: "redact",
            title: "Redact PDF",
            subtitle: "Permanently blackout & flatten sensitive text or numbers.",
            symbolName: "eye.slash.fill",
            colorHex: .slate,
            category: .security,
            destination: .editor(initialMode: .redact),
            keywords: ["redact", "censor", "blackout", "privacy", "sensor"]
        ),
        ToolItem(
            id: "metadata",
            title: "Metadata & Flatten",
            subtitle: "Strip hidden PDF info, flatten annotations, or Face ID vault.",
            symbolName: "shield.lefthalf.filled",
            colorHex: .slate,
            category: .security,
            destination: .security(initialMode: .metadata),
            keywords: ["metadata", "flatten", "exif", "vault", "face id"]
        ),

        // Convert Any File
        ToolItem(
            id: "imgconv",
            title: "Image Converter",
            subtitle: "HEIC, JPG, PNG, WEBP, TIFF, BMP, GIF, ICO & EXIF strip.",
            symbolName: "photo.badge.arrow.down.fill",
            colorHex: .orange,
            category: .anyFile,
            destination: .universalConverter(initialCategory: .image, presetTarget: .jpg),
            keywords: ["heic", "webp", "png", "jpg", "tiff", "bmp", "gif", "image"]
        ),
        ToolItem(
            id: "vidconv",
            title: "Video Converter",
            subtitle: "MOV, MP4, M4V, MKV, WEBM, Video→GIF & extract audio.",
            symbolName: "film.fill",
            colorHex: .blue,
            category: .anyFile,
            destination: .universalConverter(initialCategory: .video, presetTarget: .mp4),
            keywords: ["video", "mov", "mp4", "gif", "mkv", "webm", "compress video"]
        ),
        ToolItem(
            id: "audconv",
            title: "Audio Converter",
            subtitle: "M4A, WAV, MP3, AIFF, CAF, FLAC, OGG & iPhone M4R ringtone.",
            symbolName: "waveform",
            colorHex: .teal,
            category: .anyFile,
            destination: .universalConverter(initialCategory: .audio, presetTarget: .m4a),
            keywords: ["audio", "mp3", "wav", "m4a", "flac", "ringtone", "m4r"]
        ),
        ToolItem(
            id: "archive",
            title: "Archive Converter",
            subtitle: "Create & extract ZIP, TAR, GZIP, LZFSE, LZ4, 7Z & RAR.",
            symbolName: "archivebox.fill",
            colorHex: .indigo,
            category: .anyFile,
            destination: .universalConverter(initialCategory: .archive, presetTarget: .zip),
            keywords: ["zip", "unzip", "tar", "gzip", "7z", "rar", "archive"]
        ),
        ToolItem(
            id: "data",
            title: "Data & Code Converter",
            subtitle: "JSON ↔ YAML ↔ XML ↔ CSV ↔ TOML & Base64 encoding.",
            symbolName: "chevron.left.forwardslash.chevron.right",
            colorHex: .indigo,
            category: .anyFile,
            destination: .universalConverter(initialCategory: .data, presetTarget: .json),
            keywords: ["json", "yaml", "xml", "csv", "toml", "base64", "data"]
        ),
        ToolItem(
            id: "3debook",
            title: "3D & E-Book Converter",
            subtitle: "USDZ ↔ OBJ ↔ STL ↔ PLY (ModelIO) & EPUB ↔ PDF.",
            symbolName: "cube.transparent.fill",
            colorHex: .indigo,
            category: .anyFile,
            destination: .universalConverter(initialCategory: .threeDEbook, presetTarget: .usdz),
            keywords: ["usdz", "obj", "stl", "ply", "3d", "epub", "mobi", "ebook"]
        )
    ]
}
