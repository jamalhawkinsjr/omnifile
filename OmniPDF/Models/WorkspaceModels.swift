import Foundation

struct WorkspaceFile: Identifiable, Hashable {
    let id: UUID
    let url: URL
    let name: String
    let fileSizeBytes: Int64
    let format: FileFormat
    let createdAt: Date

    init(id: UUID = UUID(), url: URL) {
        self.id = id
        self.url = url
        self.name = url.lastPathComponent
        self.format = FileFormat.detect(from: url)
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        self.fileSizeBytes = (attrs?[.size] as? NSNumber)?.int64Value ?? 0
        self.createdAt = (attrs?[.creationDate] as? Date) ?? Date()
    }

    var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: fileSizeBytes, countStyle: .file)
    }
}

struct MergePageItem: Identifiable, Hashable {
    let id: UUID
    let sourceURL: URL
    let sourceName: String
    let sourceFormat: FileFormat
    let pageIndex: Int // 0-based index within source PDF, or 0 for image/doc
    var rotationDegrees: Int // 0, 90, 180, 270
    var isBlankPage: Bool

    init(
        id: UUID = UUID(),
        sourceURL: URL,
        sourceName: String,
        sourceFormat: FileFormat,
        pageIndex: Int,
        rotationDegrees: Int = 0,
        isBlankPage: Bool = false
    ) {
        self.id = id
        self.sourceURL = sourceURL
        self.sourceName = sourceName
        self.sourceFormat = sourceFormat
        self.pageIndex = pageIndex
        self.rotationDegrees = rotationDegrees
        self.isBlankPage = isBlankPage
    }
}

enum CompressionPreset: String, CaseIterable, Identifiable, Hashable {
    case extreme = "EXTREME COMPRESSION"
    case recommended = "RECOMMENDED COMPRESSION"
    case less = "LESS COMPRESSION"

    var id: String { rawValue }

    var subtitle: String {
        switch self {
        case .extreme: return "Less quality, highest compression (72 DPI)"
        case .recommended: return "Good quality, good compression (150 DPI)"
        case .less: return "High quality, print-ready (300 DPI)"
        }
    }

    var targetDPI: CGFloat {
        switch self {
        case .extreme: return 72
        case .recommended: return 150
        case .less: return 300
        }
    }

    var jpegQuality: CGFloat {
        switch self {
        case .extreme: return 0.35
        case .recommended: return 0.62
        case .less: return 0.85
        }
    }

    var estimatedReductionPercent: Int {
        switch self {
        case .extreme: return 80
        case .recommended: return 62
        case .less: return 30
        }
    }
}

enum OutputQualityPreset: String, CaseIterable, Identifiable, Hashable {
    case small = "Small"
    case high = "High"
    case original = "Original"

    var id: String { rawValue }

    var compressionQuality: CGFloat {
        switch self {
        case .small: return 0.60
        case .high: return 0.85
        case .original: return 0.98
        }
    }
}

struct ConversionTaskItem: Identifiable, Hashable {
    let id: UUID
    let sourceFile: WorkspaceFile
    var targetFormat: FileFormat
    var status: JobStatus
    var outputURL: URL?
    var errorMessage: String?

    enum JobStatus: String, Hashable {
        case pending = "Ready"
        case running = "Converting..."
        case completed = "Done"
        case failed = "Failed"
    }

    init(sourceFile: WorkspaceFile, targetFormat: FileFormat? = nil) {
        self.id = UUID()
        self.sourceFile = sourceFile
        self.targetFormat = targetFormat ?? sourceFile.format.supportedTargets.first ?? .pdf
        self.status = .pending
    }
}

struct CompletedOperationResult: Identifiable, Hashable {
    let id = UUID()
    let title: String
    let subtitle: String
    let outputURLs: [URL]
    let originalSizeBytes: Int64?
    let finalSizeBytes: Int64
}
