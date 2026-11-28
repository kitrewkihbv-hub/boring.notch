import Foundation
import AVFoundation

/// Stored filenames are generated locally, never derived from a source path.
struct ImportedIslandRingtone: Codable, Identifiable, Equatable {
    let id: UUID
    let name: String
    let audioFilename: String
    let notificationFilename: String
}

enum IslandRingtoneImportError: LocalizedError {
    case unsupported, tooLarge, empty, invalidFormat

    var errorDescription: String? {
        switch self {
        case .unsupported: return "This file is not a supported audio file."
        case .tooLarge: return "Choose an audio file smaller than 100 MB."
        case .empty: return "This audio file contains no playable sound."
        case .invalidFormat: return "This audio format could not be converted for notifications."
        }
    }
}

/// Makes a private copy and a separate <30-second PCM notification sound.
/// The original file is never modified. Call off the main thread.
enum IslandRingtoneImporter {
    static func importFile(_ source: URL, audioDirectory: URL, soundsDirectory: URL) throws -> ImportedIslandRingtone {
        let fm = FileManager.default
        let accessing = source.startAccessingSecurityScopedResource()
        defer { if accessing { source.stopAccessingSecurityScopedResource() } }

        let size = try source.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size <= 100 * 1024 * 1024 else { throw IslandRingtoneImportError.tooLarge }
        let ext = source.pathExtension.lowercased()
        guard !ext.isEmpty, ext.count <= 8, ext.unicodeScalars.allSatisfy({ CharacterSet.alphanumerics.contains($0) }) else {
            throw IslandRingtoneImportError.unsupported
        }
        let input: AVAudioFile
        do { input = try AVAudioFile(forReading: source) }
        catch { throw IslandRingtoneImportError.unsupported }
        guard input.length > 0 else { throw IslandRingtoneImportError.empty }
        let format = input.processingFormat
        guard format.sampleRate > 0, format.sampleRate <= 192_000, format.channelCount > 0, format.channelCount <= 8 else {
            throw IslandRingtoneImportError.invalidFormat
        }

        let id = UUID()
        let audioFilename = "IslandRingtone-\(id.uuidString).\(ext)"
        let notificationFilename = "IslandRingtone-\(id.uuidString).caf"
        try fm.createDirectory(at: audioDirectory, withIntermediateDirectories: true)
        try fm.createDirectory(at: soundsDirectory, withIntermediateDirectories: true)
        let audioURL = audioDirectory.appendingPathComponent(audioFilename)
        let notificationURL = soundsDirectory.appendingPathComponent(notificationFilename)
        do {
            try fm.copyItem(at: source, to: audioURL)
            // The notification service only supports specific formats and clips
            // shorter than 30 seconds. Keep the full original for in-app playback.
            let settings: [String: Any] = [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: format.sampleRate,
                AVNumberOfChannelsKey: format.channelCount,
                AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false,
                AVLinearPCMIsBigEndianKey: false,
                AVLinearPCMIsNonInterleaved: false
            ]
            do {
                let output = try AVAudioFile(forWriting: notificationURL, settings: settings,
                                             commonFormat: format.commonFormat, interleaved: format.isInterleaved)
                guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4096) else {
                    throw IslandRingtoneImportError.invalidFormat
                }
                var framesLeft = min(input.length, AVAudioFramePosition(format.sampleRate * 29))
                while framesLeft > 0 {
                    let count = AVAudioFrameCount(min(framesLeft, AVAudioFramePosition(buffer.frameCapacity)))
                    try input.read(into: buffer, frameCount: count)
                    guard buffer.frameLength > 0 else { break }
                    try output.write(from: buffer)
                    framesLeft -= AVAudioFramePosition(buffer.frameLength)
                }
            }
            let result = try AVAudioFile(forReading: notificationURL)
            guard result.length > 0 else { throw IslandRingtoneImportError.empty }
            return ImportedIslandRingtone(id: id, name: source.deletingPathExtension().lastPathComponent,
                                          audioFilename: audioFilename, notificationFilename: notificationFilename)
        } catch {
            try? fm.removeItem(at: audioURL)
            try? fm.removeItem(at: notificationURL)
            throw error
        }
    }
}
