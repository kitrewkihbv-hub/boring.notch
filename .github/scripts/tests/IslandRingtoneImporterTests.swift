import Foundation
import AVFoundation

@main
struct IslandRingtoneImporterTests {
    static func main() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("island-ringtone-test-\(UUID().uuidString)")
        let audio = root.appendingPathComponent("audio")
        let sounds = root.appendingPathComponent("sounds")
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
        let wavURL = root.appendingPathComponent("My tone.wav")
        try createAudio(at: wavURL, format: format, seconds: 32, compressed: false)
        let originalSize = try fm.attributesOfItem(atPath: wavURL.path)[.size] as! NSNumber
        let item = try IslandRingtoneImporter.importFile(wavURL, audioDirectory: audio, soundsDirectory: sounds)
        guard item.name == "My tone", item.audioFilename != wavURL.lastPathComponent else { fatalError("Metadata or safe naming failed") }
        let local = audio.appendingPathComponent(item.audioFilename)
        let notification = sounds.appendingPathComponent(item.notificationFilename)
        guard fm.fileExists(atPath: local.path), fm.fileExists(atPath: notification.path) else { fatalError("Missing copied sound") }
        guard try fm.attributesOfItem(atPath: wavURL.path)[.size] as? NSNumber == originalSize else { fatalError("Source file changed") }
        let copied = try AVAudioFile(forReading: local)
        let alert = try AVAudioFile(forReading: notification)
        let copiedDuration = Double(copied.length) / copied.processingFormat.sampleRate
        let alertDuration = Double(alert.length) / alert.processingFormat.sampleRate
        guard copiedDuration > 31, alertDuration > 28, alertDuration < 30 else { fatalError("Unexpected audio durations") }
        guard alert.fileFormat.streamDescription.pointee.mFormatID == kAudioFormatLinearPCM else { fatalError("Notification sound isn't PCM") }
        _ = try AVAudioPlayer(contentsOf: local)

        let m4aURL = root.appendingPathComponent("custom.m4a")
        try createAudio(at: m4aURL, format: format, seconds: 2, compressed: true)
        let compressed = try IslandRingtoneImporter.importFile(m4aURL, audioDirectory: audio, soundsDirectory: sounds)
        _ = try AVAudioPlayer(contentsOf: audio.appendingPathComponent(compressed.audioFilename))
        let compressedAlert = try AVAudioFile(forReading: sounds.appendingPathComponent(compressed.notificationFilename))
        guard compressedAlert.length > 0 else { fatalError("Compressed input produced empty notification sound") }

        let beforeAudio = try fm.contentsOfDirectory(atPath: audio.path).count
        let beforeSounds = try fm.contentsOfDirectory(atPath: sounds.path).count
        let bad = root.appendingPathComponent("not-a-sound.wav")
        try Data("not audio".utf8).write(to: bad)
        do {
            _ = try IslandRingtoneImporter.importFile(bad, audioDirectory: audio, soundsDirectory: sounds)
            fatalError("Corrupt audio was accepted")
        } catch { }
        guard try fm.contentsOfDirectory(atPath: audio.path).count == beforeAudio,
              try fm.contentsOfDirectory(atPath: sounds.path).count == beforeSounds else { fatalError("Failed import left files behind") }
        print("Ringtone import checks passed: WAV, M4A, clipping, original preservation, invalid input.")
    }

    private static func createAudio(at url: URL, format: AVAudioFormat, seconds: Int, compressed: Bool) throws {
        let settings: [String: Any] = compressed ? [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: format.sampleRate,
            AVNumberOfChannelsKey: format.channelCount,
            AVEncoderBitRateKey: 64_000
        ] : [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: format.sampleRate,
            AVNumberOfChannelsKey: format.channelCount,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false
        ]
        let file = try AVAudioFile(forWriting: url, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4096)!
        var remaining = Int(format.sampleRate) * seconds
        while remaining > 0 {
            buffer.frameLength = AVAudioFrameCount(min(remaining, 4096))
            for frame in 0..<Int(buffer.frameLength) {
                buffer.floatChannelData![0][frame] = Float(sin(Double(frame) * 0.1) * 0.1)
            }
            try file.write(from: buffer)
            remaining -= Int(buffer.frameLength)
        }
    }
}
