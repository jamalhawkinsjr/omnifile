import Foundation
import Compression
import ModelIO
import SceneKit

final class Archive3DEngine {
    static let shared = Archive3DEngine()
    private init() {}

    // MARK: - Native Archive Compression & Packaging (ZIP, TAR, GZ, LZFSE)

    func compressOrPackage(
        sourceURLs: [URL],
        to target: FileFormat,
        outputURL: URL
    ) throws -> URL {
        guard let first = sourceURLs.first else {
            throw PDFEngineError.emptyInput
        }
        switch target {
        case .zip:
            return try createStandardZIP(from: sourceURLs, outputURL: outputURL)
        case .tar:
            return try createPOSIXTAR(from: sourceURLs, outputURL: outputURL)
        case .gz:
            let data = try Data(contentsOf: first)
            let compressed = try compressWithAppleAlgorithm(data, algorithm: .zlib)
            try compressed.write(to: outputURL, options: .atomic)
            return outputURL
        case .lzfse:
            let data = try Data(contentsOf: first)
            let compressed = try compressWithAppleAlgorithm(data, algorithm: .lzfse)
            try compressed.write(to: outputURL, options: .atomic)
            return outputURL
        default:
            throw ConverterEngineError.unsupportedConversion(FileFormat.detect(from: first).displayName, target.displayName)
        }
    }

    // MARK: - Native 3D / AR Model Conversion (ModelIO: USDZ <-> OBJ <-> STL <-> PLY)

    func convert3DModel(sourceURL: URL, to target: FileFormat, outputURL: URL) throws -> URL {
        let asset = MDLAsset(url: sourceURL)
        guard asset.count > 0 else {
            throw ConverterEngineError.readFailed("Unable to load 3D geometry from \(sourceURL.lastPathComponent).")
        }
        if target == .usdz {
            let scene = try SCNScene(url: sourceURL, options: nil)
            let ok = scene.write(to: outputURL, options: nil, delegate: nil, progressHandler: nil)
            guard ok else {
                throw ConverterEngineError.writeFailed("SceneKit failed to export USDZ.")
            }
            return outputURL
        }
        guard MDLAsset.canExportFileExtension(target.fileExtension) else {
            throw ConverterEngineError.unsupportedConversion(FileFormat.detect(from: sourceURL).displayName, target.displayName)
        }
        try asset.export(to: outputURL)
        return outputURL
    }

    // MARK: - Pure-Swift Standard ZIP Writer (Uncompressed Store + CRC32, 100% Apple Files compatible)

    func createStandardZIP(from urls: [URL], outputURL: URL) throws -> URL {
        var zipData = Data()
        var centralDirectory = Data()
        var entryCount: UInt16 = 0

        for url in urls {
            guard let fileData = try? Data(contentsOf: url) else { continue }
            let nameData = Data(url.lastPathComponent.utf8)
            let crc = crc32(fileData)
            let localHeaderOffset = UInt32(zipData.count)
            let size = UInt32(fileData.count)

            // Local file header
            zipData.appendUInt32LE(0x04034B50)
            zipData.appendUInt16LE(20) // version needed
            zipData.appendUInt16LE(0)  // flags
            zipData.appendUInt16LE(0)  // compression method: 0 (STORE)
            zipData.appendUInt16LE(0)  // mod time
            zipData.appendUInt16LE(0)  // mod date
            zipData.appendUInt32LE(crc)
            zipData.appendUInt32LE(size)
            zipData.appendUInt32LE(size)
            zipData.appendUInt16LE(UInt16(nameData.count))
            zipData.appendUInt16LE(0)  // extra length
            zipData.append(nameData)
            zipData.append(fileData)

            // Central directory header
            centralDirectory.appendUInt32LE(0x02014B50)
            centralDirectory.appendUInt16LE(20) // version made by
            centralDirectory.appendUInt16LE(20) // version needed
            centralDirectory.appendUInt16LE(0)  // flags
            centralDirectory.appendUInt16LE(0)  // method: STORE
            centralDirectory.appendUInt16LE(0)  // mod time
            centralDirectory.appendUInt16LE(0)  // mod date
            centralDirectory.appendUInt32LE(crc)
            centralDirectory.appendUInt32LE(size)
            centralDirectory.appendUInt32LE(size)
            centralDirectory.appendUInt16LE(UInt16(nameData.count))
            centralDirectory.appendUInt16LE(0)  // extra
            centralDirectory.appendUInt16LE(0)  // comment
            centralDirectory.appendUInt16LE(0)  // disk start
            centralDirectory.appendUInt16LE(0)  // internal attrs
            centralDirectory.appendUInt32LE(0)  // external attrs
            centralDirectory.appendUInt32LE(localHeaderOffset)
            centralDirectory.append(nameData)

            entryCount += 1
        }

        let cdOffset = UInt32(zipData.count)
        let cdSize = UInt32(centralDirectory.count)
        zipData.append(centralDirectory)

        // End of Central Directory Record
        zipData.appendUInt32LE(0x06054B50)
        zipData.appendUInt16LE(0)
        zipData.appendUInt16LE(0)
        zipData.appendUInt16LE(entryCount)
        zipData.appendUInt16LE(entryCount)
        zipData.appendUInt32LE(cdSize)
        zipData.appendUInt32LE(cdOffset)
        zipData.appendUInt16LE(0)

        try zipData.write(to: outputURL, options: .atomic)
        return outputURL
    }

    // MARK: - POSIX USTAR Writer

    private func createPOSIXTAR(from urls: [URL], outputURL: URL) throws -> URL {
        var tar = Data()
        for url in urls {
            guard let fileData = try? Data(contentsOf: url) else { continue }
            var header = Data(count: 512)
            let nameBytes = Array(url.lastPathComponent.utf8.prefix(100))
            header.replaceSubrange(0..<nameBytes.count, with: nameBytes)

            writeOctal("0000644\0", into: &header, offset: 100)
            writeOctal("0000000\0", into: &header, offset: 108)
            writeOctal("0000000\0", into: &header, offset: 116)
            let sizeOctal = String(format: "%011o\0", fileData.count)
            writeOctal(sizeOctal, into: &header, offset: 124)
            let mtimeOctal = String(format: "%011o\0", Int(Date().timeIntervalSince1970))
            writeOctal(mtimeOctal, into: &header, offset: 136)
            header.replaceSubrange(148..<156, with: Array("        ".utf8))
            header[156] = UInt8(ascii: "0")
            writeOctal("ustar\0", into: &header, offset: 257)
            writeOctal("00", into: &header, offset: 263)

            let checksum = header.reduce(0) { $0 + Int($1) }
            let checksumStr = String(format: "%06o\0 ", checksum)
            writeOctal(checksumStr, into: &header, offset: 148)

            tar.append(header)
            tar.append(fileData)
            let remainder = fileData.count % 512
            if remainder != 0 {
                tar.append(Data(count: 512 - remainder))
            }
        }
        // Two 512-byte zero blocks terminate a TAR stream
        tar.append(Data(count: 1024))
        try tar.write(to: outputURL, options: .atomic)
        return outputURL
    }

    private func writeOctal(_ string: String, into data: inout Data, offset: Int) {
        let bytes = Array(string.utf8)
        data.replaceSubrange(offset..<(offset + bytes.count), with: bytes)
    }

    private func compressWithAppleAlgorithm(_ input: Data, algorithm: NSData.CompressionAlgorithm) throws -> Data {
        try (input as NSData).compressed(using: algorithm) as Data
    }

    private func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFFFFFF
        for byte in data {
            crc ^= UInt32(byte)
            for _ in 0..<8 {
                crc = (crc & 1) != 0 ? (crc >> 1) ^ 0xEDB88320 : (crc >> 1)
            }
        }
        return ~crc
    }
}

private extension Data {
    mutating func appendUInt16LE(_ value: UInt16) {
        var le = value.littleEndian
        Swift.withUnsafeBytes(of: &le) { append(contentsOf: $0) }
    }

    mutating func appendUInt32LE(_ value: UInt32) {
        var le = value.littleEndian
        Swift.withUnsafeBytes(of: &le) { append(contentsOf: $0) }
    }
}
