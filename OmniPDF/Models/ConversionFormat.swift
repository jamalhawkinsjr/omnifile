import Foundation
import UniformTypeIdentifiers

enum FileFormatCategory: String, CaseIterable, Identifiable, Hashable {
    case document = "Document"
    case image = "Image"
    case video = "Video"
    case audio = "Audio"
    case archive = "Archive"
    case data = "Data"
    case threeDEbook = "3D & E-Book"

    var id: String { rawValue }
}

enum ConversionExecutionMode: String, Hashable {
    case onDevice = "On-Device (Offline)"
    case cloudWorker = "Hybrid Cloud Worker"
}

enum FileFormat: String, CaseIterable, Identifiable, Hashable, Codable {
    // Documents
    case pdf, docx, doc, rtf, txt, md, html, odt, xlsx, xls, pptx, ppt
    // Images
    case heic, jpg, png, webp, tiff, bmp, gif, svg
    // Video
    case mp4, mov, m4v, mkv, webm, avi
    // Audio
    case m4a, wav, mp3, aiff, caf, flac, ogg, m4r
    // Archives
    case zip, tar, gz, lzfse, sevenZ = "7z", rar
    // Structured Data
    case json, yaml, xml, csv, toml, base64
    // 3D & E-Books
    case usdz, obj, stl, ply, epub, mobi

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .sevenZ: return "7Z"
        case .m4r: return "M4R (Ringtone)"
        default: return rawValue.uppercased()
        }
    }

    var fileExtension: String {
        switch self {
        case .sevenZ: return "7z"
        case .base64: return "b64.txt"
        default: return rawValue
        }
    }

    var category: FileFormatCategory {
        switch self {
        case .pdf, .docx, .doc, .rtf, .txt, .md, .html, .odt, .xlsx, .xls, .pptx, .ppt:
            return .document
        case .heic, .jpg, .png, .webp, .tiff, .bmp, .gif, .svg:
            return .image
        case .mp4, .mov, .m4v, .mkv, .webm, .avi:
            return .video
        case .m4a, .wav, .mp3, .aiff, .caf, .flac, .ogg, .m4r:
            return .audio
        case .zip, .tar, .gz, .lzfse, .sevenZ, .rar:
            return .archive
        case .json, .yaml, .xml, .csv, .toml, .base64:
            return .data
        case .usdz, .obj, .stl, .ply, .epub, .mobi:
            return .threeDEbook
        }
    }

    static func detect(from url: URL) -> FileFormat {
        let ext = url.pathExtension.lowercased()
        switch ext {
        case "jpeg": return .jpg
        case "heif": return .heic
        case "tif": return .tiff
        case "yml": return .yaml
        case "markdown": return .md
        case "htm": return .html
        case "7z": return .sevenZ
        default:
            return FileFormat(rawValue: ext) ?? .txt
        }
    }

    /// Valid output target formats for a given source format.
    var supportedTargets: [FileFormat] {
        switch category {
        case .document:
            switch self {
            case .pdf:
                return [.jpg, .png, .heic, .tiff, .txt, .html, .docx, .epub]
            case .txt, .md, .html, .rtf:
                return [.pdf, .html, .rtf, .txt, .md, .docx]
            default:
                return [.pdf, .docx, .html, .txt, .png]
            }
        case .image:
            return [.pdf, .jpg, .png, .heic, .tiff, .bmp, .gif, .webp].filter { $0 != self }
        case .video:
            return [.mp4, .mov, .m4v, .gif, .m4a, .wav, .mp3, .webm, .mkv].filter { $0 != self }
        case .audio:
            return [.m4a, .wav, .aiff, .caf, .m4r, .mp3, .flac, .ogg].filter { $0 != self }
        case .archive:
            return [.zip, .tar, .gz, .lzfse, .sevenZ].filter { $0 != self }
        case .data:
            return [.json, .yaml, .xml, .csv, .toml, .base64, .pdf, .txt].filter { $0 != self }
        case .threeDEbook:
            switch self {
            case .usdz, .obj, .stl, .ply:
                return [.usdz, .obj, .stl, .ply].filter { $0 != self }
            case .epub, .mobi:
                return [.pdf, .epub, .txt, .html].filter { $0 != self }
            default:
                return [.pdf]
            }
        }
    }

    /// Determines whether converting `self -> target` runs 100% natively on iOS/iPadOS or uses the optional Cloud Worker.
    func executionMode(to target: FileFormat) -> ConversionExecutionMode {
        // Pure on-device image conversions (ImageIO + PDFKit)
        let nativeImageFormats: Set<FileFormat> = [.heic, .jpg, .png, .tiff, .bmp, .gif]
        if nativeImageFormats.contains(self) && (nativeImageFormats.contains(target) || target == .pdf) {
            return .onDevice
        }
        if self == .pdf && (nativeImageFormats.contains(target) || target == .txt || target == .html) {
            return .onDevice
        }

        // Pure on-device document rendering (WebKit/UIPrintPageRenderer + NSAttributedString)
        let nativeDocSources: Set<FileFormat> = [.txt, .md, .html, .rtf]
        let nativeDocTargets: Set<FileFormat> = [.pdf, .txt, .html, .rtf, .md]
        if nativeDocSources.contains(self) && nativeDocTargets.contains(target) {
            return .onDevice
        }

        // Pure on-device video/audio (AVFoundation + ImageIO GIF)
        let nativeVideoSources: Set<FileFormat> = [.mov, .mp4, .m4v]
        let nativeVideoTargets: Set<FileFormat> = [.mp4, .mov, .m4v, .gif, .m4a, .wav]
        if nativeVideoSources.contains(self) && nativeVideoTargets.contains(target) {
            return .onDevice
        }
        let nativeAudioSources: Set<FileFormat> = [.m4a, .wav, .aiff, .caf, .mp3, .flac]
        let nativeAudioTargets: Set<FileFormat> = [.m4a, .wav, .aiff, .caf, .m4r]
        if nativeAudioSources.contains(self) && nativeAudioTargets.contains(target) {
            return .onDevice
        }

        // Pure on-device archives (Compression + ZIP/TAR)
        let nativeArchives: Set<FileFormat> = [.zip, .tar, .gz, .lzfse]
        if nativeArchives.contains(self) && nativeArchives.contains(target) {
            return .onDevice
        }

        // Pure on-device structured data (JSON/YAML/XML/CSV/TOML/Base64)
        if self.category == .data && (target.category == .data || target == .pdf || target == .txt) {
            return .onDevice
        }

        // Pure on-device 3D (ModelIO)
        let native3D: Set<FileFormat> = [.usdz, .obj, .stl, .ply]
        if native3D.contains(self) && native3D.contains(target) {
            return .onDevice
        }

        // Complex proprietary Office/Calibre/FFmpeg formats use Optional Hybrid Cloud Worker
        return .cloudWorker
    }
}
