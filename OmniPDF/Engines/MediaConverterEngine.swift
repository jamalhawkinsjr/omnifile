import Foundation
import AVFoundation
import ImageIO
import UniformTypeIdentifiers
import UIKit

final class MediaConverterEngine {
    static let shared = MediaConverterEngine()
    private init() {}

    // MARK: - Video Conversion (MOV / MP4 / M4V / GIF / Extract Audio)

    func convertVideo(
        sourceURL: URL,
        to target: FileFormat,
        quality: OutputQualityPreset,
        outputURL: URL
    ) async throws -> URL {
        if target == .gif {
            return try await videoToGIF(sourceURL: sourceURL, outputURL: outputURL, fps: 10, maxDurationSeconds: 12)
        }
        if target == .m4a || target == .wav {
            return try await extractAudio(from: sourceURL, to: target, outputURL: outputURL)
        }

        let asset = AVURLAsset(url: sourceURL)
        let presetName: String
        switch quality {
        case .small: presetName = AVAssetExportPresetMediumQuality
        case .high: presetName = AVAssetExportPresetHighestQuality
        case .original: presetName = AVAssetExportPresetPassthrough
        }

        let fileType: AVFileType
        switch target {
        case .mp4: fileType = .mp4
        case .mov: fileType = .mov
        case .m4v: fileType = .m4v
        default:
            throw ConverterEngineError.unsupportedConversion(FileFormat.detect(from: sourceURL).displayName, target.displayName)
        }

        guard let exporter = AVAssetExportSession(asset: asset, presetName: presetName) ??
                AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetHighestQuality) else {
            throw ConverterEngineError.writeFailed("Unable to create AVAssetExportSession.")
        }

        if FileManager.default.fileExists(atPath: outputURL.path) {
            try? FileManager.default.removeItem(at: outputURL)
        }
        exporter.outputURL = outputURL
        exporter.outputFileType = fileType
        exporter.shouldOptimizeForNetworkUse = true

        await exporter.export()
        switch exporter.status {
        case .completed:
            return outputURL
        default:
            throw ConverterEngineError.writeFailed(exporter.error?.localizedDescription ?? "Video export failed.")
        }
    }

    // MARK: - Video to Animated GIF (AVAssetImageGenerator + ImageIO)

    func videoToGIF(
        sourceURL: URL,
        outputURL: URL,
        fps: Int = 10,
        maxDurationSeconds: Double = 12
    ) async throws -> URL {
        let asset = AVURLAsset(url: sourceURL)
        let duration = try await asset.load(.duration)
        let totalSec = min(CMTimeGetSeconds(duration), maxDurationSeconds)
        guard totalSec > 0 else {
            throw ConverterEngineError.readFailed("Video has zero duration.")
        }

        let frameCount = max(Int(totalSec * Double(fps)), 1)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 640, height: 640)
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero

        guard let destination = CGImageDestinationCreateWithURL(outputURL as CFURL, UTType.gif.identifier as CFString, frameCount, nil) else {
            throw ConverterEngineError.writeFailed("Unable to initialize GIF destination.")
        }

        let gifProps: [CFString: Any] = [
            kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]
        ]
        CGImageDestinationSetProperties(destination, gifProps as CFDictionary)

        let frameDelay = 1.0 / Double(fps)
        let frameProps: [CFString: Any] = [
            kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: frameDelay]
        ]

        for i in 0..<frameCount {
            let time = CMTime(seconds: Double(i) * frameDelay, preferredTimescale: 600)
            if let cgImage = try? generator.copyCGImage(at: time, actualTime: nil) {
                CGImageDestinationAddImage(destination, cgImage, frameProps as CFDictionary)
            }
        }

        guard CGImageDestinationFinalize(destination) else {
            throw ConverterEngineError.writeFailed("Failed to finalize animated GIF.")
        }
        return outputURL
    }

    // MARK: - Audio Conversion & Extraction (M4A, WAV, AIFF, CAF, M4R Ringtone)

    func convertAudio(
        sourceURL: URL,
        to target: FileFormat,
        outputURL: URL
    ) async throws -> URL {
        if target == .m4a || target == .m4r {
            return try await exportAudioM4A(sourceURL: sourceURL, trimToRingtone: target == .m4r, outputURL: outputURL)
        }
        return try transcodePCM(sourceURL: sourceURL, to: target, outputURL: outputURL)
    }

    func extractAudio(
        from videoURL: URL,
        to target: FileFormat,
        outputURL: URL
    ) async throws -> URL {
        if target == .m4a || target == .m4r {
            return try await exportAudioM4A(sourceURL: videoURL, trimToRingtone: target == .m4r, outputURL: outputURL)
        }
        // Extract M4A first then transcode to WAV/AIFF/CAF
        let tempM4A = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".m4a")
        _ = try await exportAudioM4A(sourceURL: videoURL, trimToRingtone: false, outputURL: tempM4A)
        defer { try? FileManager.default.removeItem(at: tempM4A) }
        return try transcodePCM(sourceURL: tempM4A, to: target, outputURL: outputURL)
    }

    private func exportAudioM4A(
        sourceURL: URL,
        trimToRingtone: Bool,
        outputURL: URL
    ) async throws -> URL {
        let asset = AVURLAsset(url: sourceURL)
        guard let exporter = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
            throw ConverterEngineError.writeFailed("Unable to initialize M4A audio exporter.")
        }

        let tempTarget = trimToRingtone
            ? FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".m4a")
            : outputURL
        if FileManager.default.fileExists(atPath: tempTarget.path) {
            try? FileManager.default.removeItem(at: tempTarget)
        }

        exporter.outputURL = tempTarget
        exporter.outputFileType = .m4a
        if trimToRingtone {
            let maxRingtone = CMTime(seconds: 30, preferredTimescale: 600)
            exporter.timeRange = CMTimeRange(start: .zero, duration: maxRingtone)
        }

        await exporter.export()
        guard exporter.status == .completed else {
            throw ConverterEngineError.writeFailed(exporter.error?.localizedDescription ?? "Audio export failed.")
        }

        if trimToRingtone {
            if FileManager.default.fileExists(atPath: outputURL.path) {
                try? FileManager.default.removeItem(at: outputURL)
            }
            try FileManager.default.moveItem(at: tempTarget, to: outputURL)
        }
        return outputURL
    }

    private func transcodePCM(sourceURL: URL, to target: FileFormat, outputURL: URL) throws -> URL {
        guard target == .wav || target == .aiff || target == .caf else {
            throw ConverterEngineError.unsupportedConversion(FileFormat.detect(from: sourceURL).displayName, target.displayName)
        }
        let inputFile = try AVAudioFile(forReading: sourceURL)
        let format = inputFile.processingFormat

        var settings = format.settings
        settings[AVFormatIDKey] = kAudioFormatLinearPCM
        settings[AVLinearPCMBitDepthKey] = 16
        settings[AVLinearPCMIsFloatKey] = false
        settings[AVLinearPCMIsBigEndianKey] = (target == .aiff)

        let outputFile = try AVAudioFile(forWriting: outputURL, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
        let bufferCapacity: AVAudioFrameCount = 8192
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: bufferCapacity) else {
            throw ConverterEngineError.writeFailed("Unable to allocate PCM buffer.")
        }

        while inputFile.framePosition < inputFile.length {
            try inputFile.read(into: buffer)
            if buffer.frameLength == 0 { break }
            try outputFile.write(from: buffer)
        }
        return outputURL
    }
}
